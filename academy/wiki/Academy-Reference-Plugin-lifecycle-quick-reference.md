[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Plugin lifecycle quick reference


**Applies to:** Oxide (confidence: verified from Oxide's guide and Oxide.Core source; exact order of config loading is inferred). Carbon differences are listed separately and are mostly unverified.

Teaching version: [Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle). Hook details: [finding hook documentation](Academy-L036-Finding-and-interpreting-hook-documentation) and [return values](Academy-L044-Hook-return-values-and-plugin-conflicts).

## Order of calls (Oxide)

| Step | Call | What happens | Safe to do | Avoid |
|---|---|---|---|---|
| 1 | Resolve | The file is compiled and validated. Config and lang files load asynchronously. | Nothing in plugin code runs yet. | Relying on config values in a field initializer. |
| 2 | `void Init()` | Earliest hook. Dependencies are not available yet. An exception rolls the load back. | Register permissions (`permission.RegisterPermission`), register commands, set up plain fields. | Calling other plugins, reading players, using `[PluginReference]` fields. |
| 3 | `void Loaded()` | Runs after `Init`, just before the plugin is registered. No arguments. An exception rolls the load back. | Read config and lang data (the guide recommends this place), read data files, validate settings. | Touching players or entities (the server may not be up). |
| 4 | `void OnServerInitialized(bool serverInitialized)` | Server finished starting. If the plugin loads while the server is already running, it is called on load with `false`. The parameterless form is also accepted (inferred). | Find players and entities, start timers, build UI for connected players, use other plugins. | Assuming no players are connected on a runtime reload. |
| 5 | Running | Hooks and timers fire on the main thread. | Normal plugin work. | Slow work, per-tick allocations. |
| 6 | `Shutdown()` (guide only) | The guide says it exists only if the game provider supports it. It is not in the 762-hook index, so treat it as unreliable. | Do not rely on it. | Putting required cleanup here. |
| 7 | `void Unload()` | Called when the plugin is unloaded, after hook routing is disabled. | Destroy timers, destroy UI, save data. | Starting new timers or opening files you keep open. |

Other plugin-level hooks: `OnPluginLoaded(Plugin plugin)` and `OnPluginUnloaded(Plugin plugin)` fire for any plugin; they are not the same as `Loaded`. `LoadDefaultConfig()` and `LoadDefaultMessages()` are overridden to supply defaults (their hook rows are marked unverified in B). Source shows `Plugin.Load()` calling `LoadConfig()` when the plugin declares `LoadDefaultConfig`, and `LoadDefaultMessages()` when defined, before the `Loaded` hook.

> **Unverified:** Oxide's guide says config is read in `Loaded()`, but Oxide.Core source calls `LoadConfig()` during plugin load. The exact order relative to `Init()` has not been confirmed on a real server. Read config in `Loaded()` or later, as the guide recommends.

## Reload behaviour

| Event | Result |
|---|---|
| File saved in `oxide/plugins` | A file watcher reloads the plugin automatically (`PluginWatchers`, default true). |
| `oxide.reload <Plugin>` | Unloads then loads; use it to apply config edits. |
| Reload while the server runs | `Unload`, then `Init`, `Loaded`, then `OnServerInitialized(false)` (inferred from the table above). |
| Exception in `Init` or `Loaded` | The load rolls back and an error is logged. |
| `OnConfigChanged` | Mentioned in the lifecycle guide but absent from the hook index; do not rely on it. |

## Safe-to-do summary

| Task | Where |
|---|---|
| Register permissions | `Init()` |
| Read and validate config | `Loaded()` or later |
| Read or create data files | `Loaded()` or `OnServerInitialized()` (see [persistent data](Academy-L060-Data-across-server-restarts)) |
| Start timers | `OnServerInitialized()` |
| Create UI for players | `OnServerInitialized()` for connected players, `OnPlayerConnected` for new ones |
| Talk to other plugins | `OnServerInitialized()` or after `OnPluginLoaded` |
| Destroy timers and UI, save data | `Unload()` (see [cleanup](Academy-L078-Interface-updates-and-cleanup), [timers](Academy-L083-Timers-and-scheduled-tasks)) |

> **Performance:** Treat every call in this table as running on the main server thread. A long loop in `Init` or `Loaded` stalls the server.

## Carbon differences

| Topic | Oxide | Carbon | Confidence |
|---|---|---|---|
| Plugin skeleton | `Oxide.Plugins`, `RustPlugin` | Also loads `Oxide.Plugins` plugins; Carbon-only uses `Carbon.Plugins` and `CarbonPlugin` | verified |
| `Loaded()`, `OnServerInitialized()` | As above | Used in Carbon's own tutorial plugins | verified (names); unverified (identical ordering) |
| `Init()`, `Unload()`, `OnServerSave` | As above | Not read in the Carbon notes. `OnServerSave` in Carbon is explicitly unverified | unverified |
| Hook dispatch | `Interface.CallHook("Name", ...)` | Harmony patches applied only when a loaded plugin implements the hook; plugin authors still just declare the method | verified |
| `OnPluginLoaded`, `OnPluginUnloaded`, `LoadDefaultConfig` | Oxide hooks | Present in Carbon's community hooks folder (file names only; signatures not read) | verified (names) |
| Extra hooks | None | `OnCompilationFail`, `OnConstructorFail` exist in Carbon's community hooks; signatures not read | unverified |
| Reload | `oxide.reload` and file watcher | `c.reload <plugin>`; `ScriptWatchers` (default true) recompiles on edit | verified |
| Timers on unload | Destroy your own timers in `Unload()` | Whether Carbon destroys timers for you is unverified; destroy them yourself | unverified |
| Hook changes | Fixed per Oxide release | Carbon can self-update and fetch hook updates at boot, so hook behaviour may change without a plugin change | verified (claim) |

Sources: https://docs.oxidemod.com/guides/developers/plugin-lifecycle, https://carbonmod.gg/devs/creating-your-first-plugin, https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/devs/creating-hooks.md. Carbon behaviour here comes from documentation notes, not from running Carbon.


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
