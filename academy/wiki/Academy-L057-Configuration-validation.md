[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L057 Configuration validation

| | |
| --- | --- |
| Module | 7 · Configuration and data storage |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Explain why a file that is valid JSON can still contain unusable settings
- Clamp numbers to a safe range, reject empty or oversized text and clean up lists
- Write a Validate method that returns a list of the corrections it made
- Rewrite the corrected configuration and log what changed without exposing secrets

**Before you start**

- [L056 Reading and saving settings](Academy-L056-Reading-and-saving-settings)
- [L050 Arguments and input validation](Academy-L050-Arguments-and-input-validation)
- [L017 Null values and exception handling](Academy-L017-Null-values-and-exception-handling)


## In plain English

Valid JSON only means the *punctuation* is right. A file can be perfect JSON and still describe a plugin that cannot work:

```json
{
  "Message delay in seconds": -4,
  "Welcome message": "",
  "Webhook address": "not a link"
}
```

Every line there is legal. But a negative delay makes no sense, an empty welcome message sends blank lines, and a "webhook address" that is not a link will fail later in a confusing place. **Validation** is the habit of checking each value after loading and deciding what to do about the ones that are wrong.

Three words you will need:

- **Range**: the set of allowed values, for example "from 0 to 60 seconds".
- **Clamp**: to force a number into its range. A delay of `-4` clamped to the range 0 to 60 becomes `0`; `999` becomes `60`.
- **Sanitise**: to clean a value, for example by trimming spaces or removing blank entries from a list.

The aim of this lesson is a plugin that treats its own configuration with some distrust. Even though an administrator wrote the file, mistakes are normal, and a plugin that cannot cope with them will fail in the middle of a busy evening. The approach is:

1. **Fix what can be fixed safely** (clamp a number, replace an empty message with the default).
2. **Rewrite the file** so the file and the memory agree.
3. **Say what was changed**, in the console, with the old and new value, so the administrator is never surprised.
4. **Never print secrets** while doing so.

Broken JSON (missing brace, bad quote) is a different problem, handled in [Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery).

## Compatibility and framework notes

This lesson targets **Oxide-style plugins**, which Carbon also loads. The validation code is ordinary C# and does not depend on the framework. The loading calls it sits on (`LoadConfig`, `LoadDefaultConfig`, `SaveConfig`, `Config.ReadObject<T>()`, `Config.WriteObject`) are the ones confirmed for Oxide in [Default configuration generation](Academy-L055-Default-configuration-generation). Carbon uses `carbon/configs` for files and the same class names are expected, but plugin-config documentation for Carbon was not found, so test on a Carbon development server.

Carbon has a **Vault** for secrets: encrypted strings stored in a local `carbon.vault` file, referenced from config values as `{factory:id}` and resolved when a property is marked `[JsonConverter(typeof(Vault.Protected))]`, with `#if CARBON` recommended for Oxide compatibility. This is Carbon-only and is mentioned so you know it exists; the example does not use it.

> **Unverified:** Carbon's Vault behaviour comes from a single documentation page and was not exercised; read it before relying on it. No Oxide equivalent is confirmed in the sources used for this course, so on Oxide treat a secret in a config file as plain text in that file.

> **Unverified:** Game members such as `BasePlayer`, `player.displayName` and `player.ChatMessage(...)` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** Whether writing the corrected file from inside `LoadConfig` makes Oxide's file watcher reload the plugin a second time is not covered by the sources used for this course. If you see a double load after a correction, that is the likely cause; the second load finds nothing to fix, so it does not loop.

> **Note:** Every example is source-reviewed only: not compiled, not executed, not runtime-qualified.

## Step by step

1. **List every setting and write its rules** before writing code. A small table is enough:

| Setting | Rule | If the rule is broken |
| --- | --- | --- |
| Message delay in seconds | Number from 0 to 60 | Clamp to the nearest limit; if not a number, use the default |
| Welcome message | Not empty, at most 120 characters | Empty: use default. Too long: cut to 120 |
| Chat prefix | May be empty, at most 20 characters | Cut to 20 |
| Extra lines | At most 5 entries, each non-empty and at most 120 characters | Remove blank entries, cut each, drop extras |
| Webhook address | Empty, or starts with `https://` and at most 300 characters | Clear it and warn |

2. **Write a `Validate` method** that takes the configuration, corrects what it can and returns a list of text lines describing each correction. It must not send messages or touch the game; it is ordinary data processing and easy to reason about.
3. **Call it right after loading**, once, in `LoadConfig()`.
4. **If the list has entries**, print one warning per entry, then call `SaveConfig()` so the file matches memory.
5. **Make small helper methods** for the repeating jobs (clamping a number, shortening text) so every rule is a single readable line.
6. **Decide what must never be logged.** Here: the webhook address. Log only "is set" or "is not set".
7. **Save the plugin** as `ValidatedGreeter.cs` in `oxide/plugins` (Oxide) or `carbon/plugins` (Carbon).
8. **Break the file on purpose.** After the first load, open `ValidatedGreeter.json`, set `"Message delay in seconds"` to `-4`, set the message to `""` and the webhook to `"not a link"`, save, and reload the plugin: `oxide.reload ValidatedGreeter` or `c.reload ValidatedGreeter`. Read the console and then open the file again.

## Complete example

**ValidatedGreeter.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("ValidatedGreeter", "WildCat Studio", "1.0.0")]
    [Description("Greets players and validates its own configuration after loading.")]
    public class ValidatedGreeter : RustPlugin
    {
        private const float MinDelay = 0f;
        private const float MaxDelay = 60f;
        private const int MaxMessageLength = 120;
        private const int MaxPrefixLength = 20;
        private const int MaxExtraLines = 5;
        private const int MaxWebhookLength = 300;
        private const string DefaultMessage = "Welcome to the server, {player}!";

        private Configuration config;

        private class Configuration
        {
            [JsonProperty("Message delay in seconds")]
            public float DelaySeconds = 3f;

            [JsonProperty("Welcome message ({player} is replaced by the name)")]
            public string Message = DefaultMessage;

            [JsonProperty("Chat prefix")]
            public string Prefix = "[Server] ";

            [JsonProperty("Extra lines", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> ExtraLines = new List<string> { "Read the rules with /rules." };

            [JsonProperty("Webhook address (keep private)")]
            public string WebhookUrl = "";
        }

        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();
            config = Config.ReadObject<Configuration>();
            if (config == null)
            {
                LoadDefaultConfig();
            }

            List<string> fixes = Validate(config);
            if (fixes.Count > 0)
            {
                foreach (string fix in fixes)
                {
                    PrintWarning("Configuration corrected: " + fix);
                }
                PrintWarning("The corrected configuration has been saved. Check the file if this surprises you.");
                SaveConfig();
            }

            Puts("Webhook address is " + (string.IsNullOrEmpty(config.WebhookUrl) ? "not set." : "set."));
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config);
        }

        private List<string> Validate(Configuration c)
        {
            List<string> fixes = new List<string>();

            // Number: clamp, and replace a value that is not a real number.
            float delay = c.DelaySeconds;
            if (float.IsNaN(delay) || float.IsInfinity(delay))
            {
                fixes.Add("'Message delay in seconds' was not a usable number; set to 3.");
                c.DelaySeconds = 3f;
            }
            else if (delay < MinDelay || delay > MaxDelay)
            {
                float clamped = Clamp(delay, MinDelay, MaxDelay);
                fixes.Add("'Message delay in seconds' was " + delay + "; changed to " + clamped + ".");
                c.DelaySeconds = clamped;
            }

            // Required text: not empty, not too long.
            if (string.IsNullOrWhiteSpace(c.Message))
            {
                fixes.Add("'Welcome message' was empty; the default text was restored.");
                c.Message = DefaultMessage;
            }
            else if (c.Message.Length > MaxMessageLength)
            {
                fixes.Add("'Welcome message' was longer than " + MaxMessageLength + " characters; it was shortened.");
                c.Message = c.Message.Substring(0, MaxMessageLength);
            }

            // Optional text: may be empty (null becomes empty), not too long.
            if (c.Prefix == null)
            {
                c.Prefix = "";
            }
            if (c.Prefix.Length > MaxPrefixLength)
            {
                fixes.Add("'Chat prefix' was longer than " + MaxPrefixLength + " characters; it was shortened.");
                c.Prefix = c.Prefix.Substring(0, MaxPrefixLength);
            }

            // List: never null, no blank entries, each entry limited, limited number of entries.
            if (c.ExtraLines == null)
            {
                c.ExtraLines = new List<string>();
                fixes.Add("'Extra lines' was missing; an empty list is used.");
            }
            List<string> cleaned = new List<string>();
            bool listChanged = false;
            foreach (string line in c.ExtraLines)
            {
                if (string.IsNullOrWhiteSpace(line))
                {
                    listChanged = true;
                    continue;
                }
                string text = line;
                if (text.Length > MaxMessageLength)
                {
                    text = text.Substring(0, MaxMessageLength);
                    listChanged = true;
                }
                cleaned.Add(text);
                if (cleaned.Count >= MaxExtraLines)
                {
                    break;
                }
            }
            if (cleaned.Count != c.ExtraLines.Count)
            {
                listChanged = true; // surplus entries were dropped
            }
            if (listChanged)
            {
                fixes.Add("'Extra lines' was cleaned: blank, over-long or surplus entries were removed or shortened.");
                c.ExtraLines = cleaned;
            }

            // Secret: validate, but never include its value in a message.
            if (c.WebhookUrl == null)
            {
                c.WebhookUrl = "";
            }
            if (c.WebhookUrl.Length > 0
                && (!c.WebhookUrl.StartsWith("https://", StringComparison.OrdinalIgnoreCase) || c.WebhookUrl.Length > MaxWebhookLength))
            {
                fixes.Add("'Webhook address' was not a valid https address; it was cleared.");
                c.WebhookUrl = "";
            }

            return fixes;
        }

        private static float Clamp(float value, float min, float max)
        {
            if (value < min)
            {
                return min;
            }
            if (value > max)
            {
                return max;
            }
            return value;
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            timer.Once(config.DelaySeconds, () =>
            {
                if (player == null || !player.IsConnected)
                {
                    return;
                }

                player.ChatMessage(config.Prefix + config.Message.Replace("{player}", player.displayName));
                foreach (string line in config.ExtraLines)
                {
                    player.ChatMessage(config.Prefix + line);
                }
            });
        }
    }
}
```

## How the code works

- **Constants** at the top are the rules from the table, kept in one place so the validation and your documentation cannot disagree.
- **The nested `Configuration` class** holds five settings with defaults, as in [Configuration classes](Academy-L054-Configuration-classes).
- **`LoadConfig`** follows the usual pattern, then calls `Validate(config)`. If the returned list is not empty, it prints a warning for every correction plus one summary line, and then calls `SaveConfig()`. The file now agrees with memory. Finally it prints whether the webhook address is set, never what it is.
- **`Validate`** works through each setting in turn and appends a sentence to the list `fixes` whenever it changes something. It does not print, save or talk to players. That keeps it simple and makes it easy to test by reading.
  - *The number*: `float.IsNaN` and `float.IsInfinity` catch values that are not real numbers (the JSON library can read the word `NaN`). Then the range check uses `Clamp` and records both old and new value in the message. Numbers are not secret, so showing them is useful.
  - *Required text*: `string.IsNullOrWhiteSpace` is true for `null`, `""` and `"   "`. The default is restored, and over-long text is cut with `Substring(0, MaxMessageLength)`.
  - *Optional text*: an empty prefix is allowed, but `null` is turned into an empty string so later code does not fail.
  - *The list*: the code builds a new clean list instead of removing items from the one it is looping over (changing a list while looping over it throws an error). It skips blank entries, shortens long ones and stops at the allowed number. If any entry was dropped or shortened, a correction is recorded and the cleaned list replaces the original. (Comparing only the two lengths would miss entries that were shortened but not dropped.)
  - *The secret*: if the address does not start with `https://` or is too long, it is cleared. The message says what was wrong but does not include the value.
- **`Clamp`** is a tiny helper. It is written by hand because it is three lines and avoids relying on a library method that may differ on the runtime.
- **`OnPlayerConnected`** reads validated values only. Because validation ran at load, the hook does not need to re-check the delay.

## Expected behavior

If the plugin loads on a fresh server, you should see no corrections and one console line saying the webhook address is not set. A file `ValidatedGreeter.json` should appear in the config folder.

After you break the file as in step 8 and reload, you should see something like this in the console (wording will match the strings in the code):

- a warning that the delay was -4 and was changed to 0;
- a warning that the welcome message was empty and the default was restored;
- a warning that the webhook address was not a valid https address and was cleared (without printing it);
- a warning that the corrected configuration was saved.

Reopening the file should show `0.0`, the default message and an empty webhook address. A player connecting should be greeted immediately (delay 0), with the prefix and the single extra line.

## Common mistakes

- **Validating in the hook instead of at load.** Checking the same setting again for every player wastes time and scatters rules over the file.
- **Removing items from a list while looping over it.** The runtime throws an exception. Build a new list, as the example does.
- **Clamping an empty string.** Clamping is for numbers. Text needs "not empty" and "not too long" rules.
- **Forgetting `null`.** JSON can contain `null`, so a string or list setting can arrive as `null`. Test it before calling `.Length` or looping.
- **Correcting silently.** If you fix a value and do not log it, the administrator finds a changed file and no explanation.
- **Logging the secret.** `PrintWarning("Bad webhook: " + c.WebhookUrl)` writes the credential into log files.
- **Saving on every load.** Call `SaveConfig()` only when `fixes.Count > 0`. Saving a file that did not need it risks reload loops and overwrites formatting.
- **Using `float.Parse` on text from config.** The class already holds numbers; if a number arrives as text in the file, the loader's own error handling applies (see the next lesson).

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| The same warnings appear on every load | The correction was not saved, or the rule changes the value to something that still breaks the rule | Check that `SaveConfig()` ran and that the default itself satisfies the rule |
| `NullReferenceException` in `Validate` | A string or list was `null` and the code used it | Add a null check before `.Length`, `.Substring` or a loop |
| `ArgumentOutOfRangeException` on `Substring` | The length check is missing or the constant is larger than the text | Test `Length > Max` before calling `Substring(0, Max)` |
| The webhook disappears from the file | It did not start with `https://` | Edit the file to include the full address starting with `https://` |
| The plugin loads twice after a correction | The saved file triggered the file watcher | See the Unverified note; the second load should report no corrections |
| The file has numbers like `3.0` | A `float` is written with a decimal part | Expected |

## Security considerations

The configuration file is the one place where a person outside your code decides what your code does. The naive plugin takes every value at face value, including one that controls commands and one that is a secret:

*Fragment, not a complete file:*

```csharp
// Naive: the file chooses the command, and the log shows everything.
public string RewardCommand = "give {player} wood 100";
// ... later:
Puts("Loaded config: " + JsonConvert.SerializeObject(config));
RunConsoleLine(config.RewardCommand.Replace("{player}", player.UserIDString));
```

This is unsafe for two reasons. First, **a configuration setting that is run as a command gives whoever can edit the file control over the server** (kick, ban, change any setting, give unlimited items). Even if you trust the administrator today, a stolen control-panel account, a pasted file from a forum, or a typo makes it a hole. Second, writing the whole configuration to the log copies secrets (webhook addresses, keys) into log files, which are often shared when asking for help.

The safer design follows these rules:

- **Do not execute text from configuration.** Offer fixed choices that the code understands, for example `"Reward type": "wood"` checked against a list of allowed item names, with an amount clamped to a safe range. If you must support several actions, map names to code paths with `if` statements, not to command strings.
- **Clamp amounts.** An "item amount" setting with no maximum lets a typo hand out 100000 of an item to every new player. Pick a limit that matches your design.
- **Never print secrets.** Log whether a secret is set, as `Puts` does in the example, and the *name* of the setting that was wrong, never the value. This also applies to pasting your own logs into a support request.
- **Reject unsafe forms.** Requiring `https://` for web addresses avoids sending a secret over an unencrypted link. Note that Oxide's web requests accept every certificate, so a valid-looking address is still not proof of a safe destination; see [HTTP requests and external APIs](Academy-L085-HTTP-requests-and-external-APIs).
- **Limit text lengths and list sizes**, so a config cannot make a plugin flood chat or hold memory.
- **Remember that validation is not authorisation.** A valid value says nothing about who may use it. Commands still need permission checks ([Secure commands and permissions](Academy-L092-Secure-commands-and-permissions)).

## Performance considerations

Validation runs once per load, so its cost is negligible, and it removes work from the hot path: later code can assume numbers are in range and strings are not `null`.

- **Run it at load, not in hooks.** The checks do not need to repeat unless the configuration changes.
- **Save only after a correction.** A write costs main-thread time and, if the file watcher reacts, a reload.
- **Cap list sizes.** A list that a hook loops over on every event should have a small maximum. A config with 50000 entries makes every iteration slow.
- **String work.** `Substring` and `Replace` allocate new strings. In the example they run once per player join, which is fine; in a hook that fires many times per second, prepare the final text once at load.
- **Avoid LINQ or heavy allocations in hot paths.** In `Validate`, plain loops are fine because the method runs rarely.

## Practice exercises

1. **Add a rule.** Add an integer setting `Maximum greetings per minute` with range 1 to 120, default 30, and add its validation.
2. **Clamp on both sides.** Predict the corrected values for these delays: `-1`, `0`, `30`, `60`, `61`, `9999`.
3. **Safer secret handling.** Change the code so the console line for the webhook says "set" only if the address is at least 20 characters long, and write why that check does not reveal the secret.
4. **Allow-list.** Add a string setting `Greeting style` that may only be `chat` or `none`. Anything else must fall back to `chat` with a logged correction.
5. **Review a design.** A config holds `"On join command": "say hello"`. Explain the risk and rewrite the setting so that it is safe.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add to `Configuration`: `[JsonProperty("Maximum greetings per minute")] public int MaxPerMinute = 30;`. In `Validate`, add a branch like the delay one, using an integer clamp helper `ClampInt(value, 1, 120)` and a message such as `"'Maximum greetings per minute' was " + old + "; changed to " + clamped + "."`. Add the setting to the rules table so the documentation matches.

</details>


<details>
<summary>Solution 2</summary>

`-1` becomes `0`; `0` stays `0`; `30` stays `30`; `60` stays `60`; `61` becomes `60`; `9999` becomes `60`. Only the first, fifth and sixth cause a logged correction and a save.

</details>


<details>
<summary>Solution 3</summary>

Write `bool looksSet = config.WebhookUrl.Length >= 20;` and print `"set"` or `"not set"` from it. Printing only a yes/no value reveals nothing about the address. Do not print the length itself either, as it still tells an outsider a little about the secret; the yes/no answer is enough.

</details>


<details>
<summary>Solution 4</summary>

Add `[JsonProperty("Greeting style (chat or none)")] public string Style = "chat";`. In `Validate`: if `c.Style` is `null` or its lower-case form is neither `"chat"` nor `"none"`, add a fix such as `"'Greeting style' must be chat or none; set to chat."` and assign `"chat"`. Using the lower-case form lets `Chat` and `NONE` pass, but assign the lower-case value so later comparisons are simple.

</details>


<details>
<summary>Solution 5</summary>

Whoever can edit the file can change `say hello` into any command the server accepts (kick, ban, change settings), so the file becomes a way to take over the server. Replace it with a fixed choice, for example `"Announce on join": true`, and let the plugin itself send the message with `player.ChatMessage`. If you need several behaviours, use an allow-list of names that the plugin maps to its own code.

</details>


## Knowledge check

**Question:** Why can a configuration that is valid JSON still be a problem?

- Valid JSON cannot be loaded by Oxide
- Values can be valid JSON but unusable, such as a negative delay or an empty message
- Valid JSON is always too large
- The server rejects it at startup

<details>
<summary>Show the answer</summary>

**Answer:** Values can be valid JSON but unusable, such as a negative delay or an empty message

JSON validity concerns punctuation; the plugin still must check that values make sense.

</details>


**Question:** What does clamping do to a delay of 999 when the range is 0 to 60?

- Rejects the whole file
- Changes it to 60
- Changes it to 0
- Leaves it unchanged

<details>
<summary>Show the answer</summary>

**Answer:** Changes it to 60

Clamping forces a number to the nearest limit of its range.

</details>


**Question:** When the plugin corrects a setting, what should it do?

- Nothing, so the administrator is not bothered
- Silently rewrite the file
- Log the correction, save the corrected file and mention the old and new value if it is not secret
- Delete the file

<details>
<summary>Show the answer</summary>

**Answer:** Log the correction, save the corrected file and mention the old and new value if it is not secret

A correction the administrator is not told about is a surprise that is hard to trace.

</details>


**Question:** Which of these is safe to print to the console?

- The webhook address
- The whole serialised configuration
- That the webhook address is set or not set
- The first half of the address

<details>
<summary>Show the answer</summary>

**Answer:** That the webhook address is set or not set

Secrets must never reach logs; a yes/no state exposes nothing.

</details>


**Question:** Why avoid a setting such as `"On join command": "say hello"` that is run as a console command?

- Commands are slow
- Anyone who can edit the file could make the server run any command
- JSON cannot store text with spaces
- The server forbids console commands

<details>
<summary>Show the answer</summary>

**Answer:** Anyone who can edit the file could make the server run any command

Executing text from a file gives control of the server to whoever controls the file.

</details>


## Further reading

- [Oxide Plugin.cs source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Plugins/Plugin.cs): the loading sequence that your `LoadConfig` override extends.
- [Oxide data storage guide](https://docs.oxidemod.com/guides/developers/data-storage): documented config patterns and list-default handling.
- [JSON specification overview](https://www.json.org/json-en.html): what the format guarantees (and does not guarantee) about values.
- [Carbon Vault documentation](https://carbonmod.gg/devs/features/vault): Carbon's encrypted storage for secrets referenced from config values.
- [Oxide owner guide: data files](https://docs.oxidemod.com/guides/owners/data-files): where config and data files live and the valid-JSON requirement.


---

← [L056 Reading and saving settings](Academy-L056-Reading-and-saving-settings) | [L058 Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
