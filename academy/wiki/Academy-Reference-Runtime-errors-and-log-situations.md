[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Runtime errors and log situations


**Applies to:** Oxide primarily (verified from `develop` branch source, version-sensitive), with Carbon notes where the reviewed sources cover them. General .NET exceptions are standard behaviour. Source-reviewed only; nothing was run. For the teaching version see [Runtime exceptions](Academy-L090-Runtime-exceptions) and [Hook debugging](Academy-L091-Hook-debugging-and-plugin-conflicts).

> **Unverified:** Example log lines marked "illustrative" are not captured from a real server. Only text marked "recorded" is quoted from the reviewed framework source, and even that comes from the `develop` branch, which may differ from the release your server runs.

## Reading an exception

An exception report names the exception type, a message and a stack trace. Read the type first, then the first stack line that points into your plugin. Ignore the framework lines until you know which of your methods started the call. Wrap risky code in `try/catch`, log with `Puts`, `PrintWarning` or `PrintError` according to importance, and do not swallow errors silently ([null values and exceptions](Academy-L017-Null-values-and-exception-handling)).

## Common exceptions in plugins

These are standard .NET exceptions. The "why in a plugin" column is where they typically arise.

| Exception | Why in a plugin | Fix |
| --- | --- | --- |
| `NullReferenceException` | A player, entity or item is `null` (disconnected, destroyed), a config or data object was never created, or a `foreach` ran over a `null` collection (the C# docs say foreach over null throws it) | Null-check before use, use `?.` and `??`, create collections in the constructor of the data class, check `player != null && player.IsConnected` before sending UI or messages |
| `IndexOutOfRangeException` or `ArgumentOutOfRangeException` | Reading `args[0]` when the player typed no argument, or an index past the end of a list | Check `args.Length` first ([argument validation](Academy-L050-Arguments-and-input-validation)) |
| `KeyNotFoundException` | `dict[key]` for a key that is not present (the indexer throws) | Use `TryGetValue` or `ContainsKey` |
| `FormatException` or `OverflowException` | `int.Parse` or `float.Parse` on text a player typed | Use `TryParse` and reply with a usage message |
| `InvalidCastException` | Casting an `object` (for example a hook argument or `Call` result) to the wrong type | Check with `is`, or convert defensively |
| `InvalidOperationException` ("collection was modified") | Adding or removing from a list or dictionary while looping over it | Loop over a copy, or collect changes and apply them after the loop |
| A Newtonsoft.Json exception such as `JsonReaderException` | Malformed JSON in a data file or config (see the next section) | Validate the file, wrap the read in `try/catch`, fall back to a new object |
| Exception in `Init` or `Loaded` | Start-up code failed | The plugin does not load: Oxide's lifecycle page says an exception in `Init` or `Loaded` rolls back the compile and emits an error (verified) |
| Error about Unity API use from another thread | A Unity or game call was made off the main thread. Facepunch's wiki says Unity functions from a separate thread cause an error; Unity says `Random` errors off the main thread | Do Unity and game work on the main thread. Oxide web request callbacks already run on the main thread. |
| Process crash with a stack overflow | Unbounded recursion | Add a base case; stack overflows are not catchable in .NET |

> **Note:** Hooks, timers (inferred) and web request callbacks run on the game's main thread, so a long or blocking call in one of them stalls the whole server. See [Performance considerations](Academy-L094-Performance-and-memory-management).

## Framework log situations

Situations the framework itself reports. Wording in the Oxide column is quoted from source where marked.

| Situation | What the log shows | Meaning and action | Framework, confidence |
| --- | --- | --- | --- |
| Plugin loads | `[Oxide] Loading plugin "PluginName" v1.0.0` (recorded) | Normal. If it never appears, see [Troubleshooting](Academy-Reference-Troubleshooting-triage-guide) | Oxide, verified |
| Permission name without the plugin prefix | A warning containing "Missing plugin name prefix" (recorded) | The permission is still registered. Rename to `lowercasepluginname.action`. | Oxide, verified. Carbon lowercases names and does not warn. |
| Same permission registered twice | A duplicate-registration warning (wording not recorded) | Register once, in `Init()` | Oxide, verified (behaviour) |
| Slow hook | A warning of the form "Calling 'hook' on 'Name vX' took Nms", with averages (pattern recorded) | A hook handler is slow. Move heavy work out, cache, avoid file I/O in hot hooks. Thresholds were not read. | Oxide, verified (pattern) |
| Two plugins disagree on a hook result | `Calling hook {hook} resulted in a conflict between the following plugins: {Plugin - value (TypeName), ...}` (recorded, see below) | Find which plugins handle the hook and which should win | Oxide, verified |
| Config file corrupt | A "failed to load config" style report through Oxide's error path (exact text not recorded) | Fix or delete the file; see malformed JSON below | Oxide, verified (behaviour) |
| Hook never fires | Nothing is logged | A wrong signature, a misspelled or non-existent hook name, or another plugin cancelled it ([hook return values](Academy-L044-Hook-return-values-and-plugin-conflicts)) | Oxide and Carbon |
| `[PluginReference]` field stays `null` | Carbon logs an error if a `PluginReference` field cannot be assigned. Oxide sets the field when the other plugin loads and clears it when it unloads | Check the other plugin is loaded; do dependency checks in `OnServerInitialized` or later, not `Init` | Carbon verified (source); Oxide verified |
| Web request returns code 0 | No exception; the callback receives code 0 with the exception text as the response | Network failure or timeout; see the web request table | Oxide, verified |
| Carbon grant has no effect | `GrantUserPermission` returns `false` unless the permission exists for that owner | Register the permission first, with the same plugin as owner | Carbon, verified (source) |

### Hook conflict warning

When two or more plugins return a non-null value for the same hook call and the values differ, Oxide logs the warning below (recorded from source; the placeholders are filled with the hook name and the plugin names, values and type names). It lists the losing plugins and finally the winning one, which is the last plugin that returned non-null. Two plugins that both return `false` do not conflict.

```text
Calling hook {hook} resulted in a conflict between the following plugins: {Plugin - value (TypeName), ...}
```

Illustrative filled-in line (invented names, not a captured log):

```text
Calling hook CanLootEntity resulted in a conflict between the following plugins: ChestGuard - False (Boolean), LootHelper - True (Boolean)
```

Every subscribed plugin's method still runs; the result is the value of the last plugin that returned non-null. What a value does depends on the hook: some hooks cancel on any non-null value, some honour only a `bool`, some replace a value. Look the hook up in the [hook reference](Academy-Reference-Hooks) and read [Hook return values and conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts). Carbon dispatches hooks differently inside, so whether Carbon prints an identical conflict line was not verified.

## Malformed JSON and data files

JSON allows no comments and no trailing commas, and strings use double quotes. A single mistake makes the whole file unreadable.

| Situation | Behaviour | Fix | Confidence |
| --- | --- | --- | --- |
| `ReadObject<T>` on a data file with malformed JSON | Throws to the caller: `DynamicConfigFile.ReadObject` calls `JsonConvert.DeserializeObject` with no `try/catch` | Wrap in `try/catch`, log, fall back to `new T()` and decide whether to keep a copy of the bad file ([data across restarts](Academy-L060-Data-across-server-restarts)) | Oxide, verified |
| `ReadObject<T>` when the file does not exist, or deserialises to `null` | Creates `T` with its parameterless constructor and writes it to disk | `T` needs a public parameterless constructor | Oxide and Carbon, verified |
| Config file missing | `LoadConfig` calls `LoadDefaultConfig()` then `SaveConfig()` | Override `LoadDefaultConfig` so the defaults are yours ([default configuration](Academy-L055-Default-configuration-generation)) | Oxide, verified |
| Config file present but corrupt | `Config.Load` errors are caught and reported through the plugin error path as a failed config load | Fix the JSON or delete the file to regenerate defaults, then `oxide.reload PluginName` | Oxide, verified |
| Save fails | `SaveConfig` catches and reports errors the same way | Check disk space and file permissions | Oxide, verified |
| Default list grows on every load | Newtonsoft appends loaded items to the default list unless `ObjectCreationHandling.Replace` is set | Set it on the settings, as Oxide's docs recommend for list defaults | Oxide, verified |
| Renamed `[JsonProperty]` key | Old keys in an existing file no longer match, so the setting silently falls back to its default (general Newtonsoft behaviour) | Keep key names stable; migrate old files ([migrations](Academy-L061-Configuration-and-data-migrations)) | inferred |
| Config folder differs on Carbon | Oxide `config` becomes Carbon `configs`; data is under `carbon/data` | Edit the file in the folder your framework uses | Carbon, verified |
| Hand-editing permission data | Permission data is protobuf (`oxide.users`, `oxide.groups`) saved on shutdown; Carbon may use SQLite | Use `oxide.grant` or `c.grant` instead of editing files | verified |

## Web request outcomes (Oxide)

| Outcome | Callback receives | Fix | Confidence |
| --- | --- | --- | --- |
| Normal reply | The HTTP status and the response text, including 4xx and 5xx | Test the code, not only that text arrived | verified |
| Network failure or timeout | Code `0` and the exception text | Retry later, do not spam; log once. Default timeout is 30 seconds | verified |
| Plugin unloaded while waiting | The request is aborted and the callback is never invoked | Do not rely on a callback running after `Unload` | verified |
| Callback thread | Queued onto the main thread with `NextTick` | Safe to touch game objects, but keep it short | verified |
| Certificates | Oxide's library accepts all TLS certificates (`develop` branch) | Never send a secret you would not send over an untrusted link | verified (check released builds) |
| HTTP 429 from Discord | JSON body with `message`, `retry_after` (float seconds) and `global` | Honour `retry_after`; do not hard-code limits; a 404 webhook should not be used again | verified |
| HTTP 204 from a Discord webhook execute | No content (the message is returned only with `wait`) | Treat 204 as success | verified |

See [HTTP requests](Academy-L085-HTTP-requests-and-external-APIs) and [Discord webhooks](Academy-L086-Discord-webhook-integrations). Treat a webhook URL as a password: keep it in the config, never in logs or published examples.

## Carbon-specific notes

- Carbon applies hooks dynamically, so an Oxide hook name may behave differently or be missing, and Carbon can self-update and fetch hook updates at boot. A plugin can change behaviour between boots without a code change ([Carbon compatibility](Academy-L088-Carbon-specific-features-and-compatibility)).
- Whether Carbon destroys a plugin's timers on unload was not located in source. Destroy your own timers in `Unload` on both frameworks (inferred).
- `timer.Once` and `In` can return `null` in Carbon when the plugin or its persistence is invalid; do not assume a non-null timer.
- Carbon's built-in profiler can help find slow plugins; the generated hook list is at the Carbon hook reference page and was not read.

## When reporting a runtime error

Give the exception type, the first stack line in your plugin, the plugin version, the framework and its version (`oxide.version` or `c.version`), the Rust build, and the steps to reproduce. Never paste credentials, webhook URLs or player IP addresses ([credentials and privacy](Academy-L093-Credentials-and-player-privacy)).

See also: [Compiler errors](Academy-Reference-Compiler-errors-quick-reference), [Troubleshooting](Academy-Reference-Troubleshooting-triage-guide), [Developer resources](Academy-Reference-Developer-resources), [Manual test plans and bug reports](Academy-L106-Manual-test-plans-and-bug-reports).


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
