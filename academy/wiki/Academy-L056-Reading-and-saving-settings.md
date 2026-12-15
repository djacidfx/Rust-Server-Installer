[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L056 Reading and saving settings

| | |
| --- | --- |
| Module | 7 · Configuration and data storage |
| Level | Intermediate |
| Time | About 35 minutes |
| Framework | Oxide |

**What you will learn**

- Explain the difference between settings in memory and settings in the file
- Load settings with LoadConfig and read them from a field inside hooks and commands
- Change a setting at runtime through a permission-protected command and save it with SaveConfig
- Describe how a manual file edit is applied and why saving over a hand edit loses it

**Before you start**

- [L055 Default configuration generation](Academy-L055-Default-configuration-generation)
- [L048 Administrative commands](Academy-L048-Administrative-commands)
- [L050 Arguments and input validation](Academy-L050-Arguments-and-input-validation)


## In plain English

A plugin's settings exist in **two places at once**, and understanding that is the key to this lesson.

1. **The file** on disk, for example `oxide/config/GreetingSettingsEditor.json`. It survives restarts. An administrator edits it with a text editor.
2. **The object in memory**, the `config` field of the running plugin. It is what your code actually reads whenever a player does something. It disappears when the plugin unloads.

**Loading** copies the file into memory. **Saving** copies memory back into the file. Nothing happens automatically in either direction while the plugin runs, unless you or the server make it happen. This explains almost every confusing behaviour:

- You edit the file but the plugin still behaves the old way: memory was not reloaded.
- A command changes a setting but the change vanishes after a reload: it was changed in memory and never saved.
- You edit the file, and then something saves: the old memory overwrites your edit.

Oxide helps with the first problem. Its file watcher (a feature that notices changed files) reloads plugins when files change, and the `oxide.reload PluginName` console command does the same by hand. This lesson shows the whole cycle, with a command that lets an administrator change settings from inside the game and save them safely.

## Compatibility and framework notes

This lesson targets **Oxide-style plugins**, which Carbon also loads.

Confirmed for Oxide: `Config` is a `DynamicConfigFile` with `ReadObject<T>(string filename = null)` and `WriteObject<T>(T config, bool sync = false, string filename = null)`. `SaveConfig()` is a `protected virtual` method; Oxide catches and reports errors raised while saving. The lifecycle page states that a file watcher monitors the plugins and config directories and reloads automatically when files change, and mentions a hook called `OnConfigChanged` that a plugin may handle to take over that handling (that hook is not listed in Oxide's hook index; see the Unverified note below). `oxide.reload PluginName` unloads and loads a plugin, and is the documented way to apply config changes. Carbon uses `c.reload PluginName`, and its `Watchers` setting `ScriptWatchers` (default true) recompiles edited scripts; with it off you must use `c.reload`.

Command attribute and permission calls used here (`[ChatCommand]`, `permission.RegisterPermission`, `permission.UserHasPermission`) are the same on Carbon, whose docs show the `permission` object mirroring Oxide's.

> **Unverified:** Whether editing a plugin's *config file* (as opposed to the plugin source file) reloads the plugin on Carbon was not confirmed. Carbon's documentation describes script watchers for plugin source files. After editing a config file on Carbon, run `c.reload PluginName` rather than relying on automatic reload.

> **Unverified:** The signature and behaviour of `OnConfigChanged` appear only in one sentence of Oxide's lifecycle guide, and the hook is missing from Oxide's hook index. This lesson does not use it.

> **Unverified:** What the `sync` argument of `WriteObject` changes (blocking versus background writing) is not described in the sources used for this course. The example uses the default.

> **Unverified:** Game members such as `BasePlayer`, `player.displayName`, `player.UserIDString` and `player.ChatMessage(...)` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Note:** Every example is source-reviewed only: not compiled, not executed, not runtime-qualified.

## Step by step

1. Keep one field for the settings object, `private Configuration config;`, and read it everywhere. Never keep copies of individual values in other fields that could drift out of date.
2. Load once, in `LoadConfig()`, by calling `base.LoadConfig()` and then `Config.ReadObject<Configuration>()`, with a fallback to defaults if it returns nothing (see [Default configuration generation](Academy-L055-Default-configuration-generation)).
3. Provide a `SaveConfig()` override that writes the object with `Config.WriteObject(config)`.
4. Decide which settings an administrator may change in game. Not all need to be changeable; the file remains the main way. Choose a small set with simple types.
5. Write one chat command, `/greetset`, with sub-settings: `enabled`, `delay` and `message`. The command must check a permission first, check the number of words typed, validate each value, change the field and call `SaveConfig()`.
6. Register the permission in `Init()`: `permission.RegisterPermission("greetingsettingseditor.edit", this)`.
7. Save the plugin as `GreetingSettingsEditor.cs` in `oxide/plugins` (Oxide) or `carbon/plugins` (Carbon).
8. Grant yourself the permission. Oxide: `oxide.grant user <name or id> greetingsettingseditor.edit`. Carbon: `c.grant user <name or id> greetingsettingseditor.edit`.
9. Test the in-game route: type `/greetset delay 5`, then open the file and look at the new value.
10. Test the file route: change `"Message delay in seconds"` to `8` in the file, save the file, and reload the plugin: `oxide.reload GreetingSettingsEditor` or `c.reload GreetingSettingsEditor`. Then type `/greetset show` to confirm the value in memory.

## Complete example

A greeting plugin with an in-game settings command. The greeting runs when a player connects; the command lets a permitted administrator view or change three settings.

**GreetingSettingsEditor.cs** (complete file)

```csharp
using System;
using System.Globalization;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("GreetingSettingsEditor", "WildCat Studio", "1.0.0")]
    [Description("Greets players and lets permitted admins change settings in game.")]
    public class GreetingSettingsEditor : RustPlugin
    {
        private const string EditPermission = "greetingsettingseditor.edit";
        private const int MaxMessageLength = 120;
        private const float MaxDelaySeconds = 60f;

        private Configuration config;

        private class Configuration
        {
            [JsonProperty("Greeting enabled")]
            public bool Enabled = true;

            [JsonProperty("Message delay in seconds")]
            public float DelaySeconds = 3f;

            [JsonProperty("Welcome message ({player} is replaced by the name)")]
            public string Message = "Welcome, {player}!";
        }

        private void Init()
        {
            permission.RegisterPermission(EditPermission, this);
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
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config);
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (!config.Enabled)
            {
                return;
            }

            timer.Once(config.DelaySeconds, () =>
            {
                if (player != null && player.IsConnected)
                {
                    player.ChatMessage(config.Message.Replace("{player}", player.displayName));
                }
            });
        }

        [ChatCommand("greetset")]
        private void GreetSetCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, EditPermission))
            {
                player.ChatMessage("You do not have permission to do that.");
                return;
            }

            if (args.Length == 0 || args[0].ToLower() == "show")
            {
                player.ChatMessage("enabled=" + config.Enabled
                    + ", delay=" + config.DelaySeconds
                    + ", message=" + config.Message);
                player.ChatMessage("Usage: /greetset enabled true|false, /greetset delay 0-60, /greetset message <text>");
                return;
            }

            if (args.Length < 2)
            {
                player.ChatMessage("Usage: /greetset enabled true|false, /greetset delay 0-60, /greetset message <text>");
                return;
            }

            string error;
            if (!TryApply(args[0].ToLower(), args, out error))
            {
                player.ChatMessage("Not changed: " + error);
                return;
            }

            SaveConfig();
            Puts(player.displayName + " (" + player.UserIDString + ") changed setting '" + args[0].ToLower() + "'.");
            player.ChatMessage("Saved.");
        }

        private bool TryApply(string setting, string[] args, out string error)
        {
            error = null;

            if (setting == "enabled")
            {
                bool value;
                if (!bool.TryParse(args[1], out value))
                {
                    error = "enabled must be true or false.";
                    return false;
                }
                config.Enabled = value;
                return true;
            }

            if (setting == "delay")
            {
                float seconds;
                if (!float.TryParse(args[1], NumberStyles.Float, CultureInfo.InvariantCulture, out seconds)
                    || float.IsNaN(seconds) || float.IsInfinity(seconds)
                    || seconds < 0f || seconds > MaxDelaySeconds)
                {
                    error = "delay must be a number from 0 to " + MaxDelaySeconds + ".";
                    return false;
                }
                config.DelaySeconds = seconds;
                return true;
            }

            if (setting == "message")
            {
                string text = string.Join(" ", args, 1, args.Length - 1).Trim();
                if (text.Length == 0 || text.Length > MaxMessageLength)
                {
                    error = "message must be 1 to " + MaxMessageLength + " characters.";
                    return false;
                }
                config.Message = text;
                return true;
            }

            error = "unknown setting '" + setting + "'.";
            return false;
        }
    }
}
```

## How the code works

- **`using System.Globalization;`** gives access to `CultureInfo.InvariantCulture`. A *culture* is a set of language-specific rules, such as writing `0,5` instead of `0.5`. Using the invariant culture makes `5.5` mean five and a half on every server, whatever the computer's language.
- **Constants** `MaxMessageLength` and `MaxDelaySeconds` hold the limits in one place.
- **`LoadConfig` / `SaveConfig`** are the loading and saving pair. Loading happens when the plugin loads or reloads; saving happens only in the command.
- **`OnPlayerConnected`** reads `config.Enabled`, `config.DelaySeconds` and `config.Message` at the moment it is needed. Because it reads the field and does not copy the values, a change made by `/greetset` applies to the next join immediately. The timer callback re-checks that the player is still connected.
- **`GreetSetCommand`** is the entry point. First check: permission. Then `show` (or no arguments) prints the current values. Then a check that there are at least two words, because every change needs a value.
- **`TryApply`** does the work and reports a problem through the `out string error` parameter. An `out` parameter is a way for a method to give back a second result in addition to its return value; here the return value says "did it work" and `error` says why not.
- **Each branch validates before it changes anything.** `bool.TryParse` and `float.TryParse` try to convert the text and return `false` instead of throwing an exception when it is not a valid value. The delay branch also rejects "not a number", infinity, negatives and anything above the maximum. The message branch joins the remaining words and rejects empty or over-long text.
- **After success**, the command calls `SaveConfig()` once, writes a log line naming who changed which setting, and confirms to the player. If validation failed, nothing was changed and nothing was saved.

## Expected behavior

If the plugin loads you should see `GreetingSettingsEditor.json` created in the config folder with the three settings.

- A player connecting should receive the welcome message about three seconds later, with `{player}` replaced by their name.
- `/greetset show` by a permitted player should list the three current values and a usage line. By anyone else it should answer "You do not have permission to do that."
- `/greetset delay 5` should say "Saved.", the console should log who changed `delay`, and the file should show `5.0`.
- `/greetset delay abc`, `/greetset delay -2` and `/greetset delay 9999` should each answer "Not changed" with the reason, and the file should stay as it was.
- After editing the file by hand and reloading, `/greetset show` should show your edited values.

## Common mistakes

- **Reading the file in every hook.** Read once into the field and use the field.
- **Editing the file but not reloading.** The plugin keeps the old values. Reload, or rely on the file watcher where it works.
- **Changing a value but forgetting `SaveConfig()`.** The change disappears at the next reload. Save after a successful change.
- **Saving after every failed attempt.** Only save when something actually changed.
- **Overwriting a hand edit.** If an administrator edits the file and then somebody uses `/greetset` before the plugin is reloaded, the plugin saves its older in-memory copy over the edit. After editing the file, reload before using any command that saves.
- **`float.Parse(args[1])` without checking.** It throws on bad text, and on servers using a comma as decimal separator `5.5` fails altogether. Use `TryParse` with the invariant culture.
- **Forgetting `args.Length` checks.** `args[1]` throws an exception if the player typed only one word.
- **Using a different permission name in `RegisterPermission` and `UserHasPermission`.** The constant at the top prevents this.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| File edit has no effect | Plugin not reloaded, or reload did not happen for a config file change | Run `oxide.reload GreetingSettingsEditor` or `c.reload GreetingSettingsEditor` |
| `/greetset` always refuses | Permission missing | `oxide.grant user <id> greetingsettingseditor.edit` (Carbon: `c.grant`) |
| Value saved but looks different (`5` becomes `5.0`) | A `float` is written with a decimal part | Expected; it still means five |
| Plugin reloads itself after `/greetset` | The file watcher noticed the save | See the Unverified note; it should still end up with the saved values |
| `IndexOutOfRangeException` in console | A code path reads `args[1]` without checking the count | Keep the `args.Length < 2` check before `TryApply` |
| Changes lost after restart | `SaveConfig()` was not called, or saving failed | Look for a "failed to save" style error in the console and `oxide/logs` |

## Security considerations

Changing settings from chat is convenient and risky. The naive version trusts both who is typing and what they typed:

*Fragment, not a complete file:*

```csharp
// Naive: no permission check, no validation, no limits.
[ChatCommand("greetset")]
private void GreetSetCommand(BasePlayer player, string command, string[] args)
{
    config.DelaySeconds = float.Parse(args[1]);
    config.Message = args[2];
    SaveConfig();
}
```

This is unsafe for several reasons. Any player can run it, so any player can rewrite the settings. `args[1]` and `args[2]` may not exist, so an empty command throws an exception. `float.Parse` throws on text, and accepts `-1` or `1e30`, so a nonsense delay is stored and saved. The message is not limited, so someone could store a huge text that floods every joining player's chat and bloats the file. And no log line records who did it.

The safer version, as in the complete example, applies five rules that carry over to every command that edits settings:

- **Permission first**, before looking at any argument.
- **Validate type, range and length** before changing memory. Reject, do not guess.
- **Change and save only on success**, so a bad request leaves nothing behind.
- **Log the change** with the actor's name and ID, but not secret values. If a setting holds a webhook address or a key, log only the setting name.
- **Do not echo secret values back** in chat in `show`; show "set" or "not set" instead.

The same argument-checking habits are in [Arguments and input validation](Academy-L050-Arguments-and-input-validation), and the permission design in [Secure commands and permissions](Academy-L092-Secure-commands-and-permissions).

## Performance considerations

- **Saving writes a file**, and plugin code runs on the server's main thread, so a save costs real time. A small file is fine for a rare admin command. Do not save inside hooks that fire often, and do not save inside loops.
- **Batch changes.** If you build a command that changes many settings at once, apply them all and call `SaveConfig()` once at the end.
- **Do not reload to apply an in-game change.** The command already updated memory; reloading would recompile and drop timers. Reload is for file edits.
- **Read fields, not files.** `config.Message` is a memory read. `Config.ReadObject` in a hook would parse a file on the main thread for every player action.
- **Timers.** Every join in the example creates a timer that lives for a few seconds. That is cheap; if you extend the plugin with repeating timers, destroy them on unload.

## Practice exercises

1. **Trace it.** Write down what is in the file and what is in memory after each step: start, `/greetset delay 5`, edit file to `8`, `/greetset show`, `oxide.reload`, `/greetset show`.
2. **Add a setting.** Add a `bool` setting called `ShowName`, wired into `TryApply` and into the `show` output.
3. **Better feedback.** Make a successful change report the old and the new value, for example `delay 3 -> 5`.
4. **Guard the file.** Explain how you would warn an administrator who edited the file by hand that `/greetset` will overwrite their edit. Describe it in words, then sketch the code.
5. **Review.** A plugin saves its config inside `OnPlayerConnected`. List two problems with that, and propose a fix.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Start: file 3, memory 3. After `/greetset delay 5`: file 5, memory 5. After hand-editing the file to 8: file 8, memory 5. `/greetset show` prints 5, because memory was not reloaded. After the reload: file 8, memory 8. `/greetset show` prints 8.

</details>


<details>
<summary>Solution 2</summary>

Add `[JsonProperty("Show name")] public bool ShowName = true;` to `Configuration`, add a branch `if (setting == "showname")` in `TryApply` that uses `bool.TryParse(args[1], out value)` and sets `config.ShowName`, and add `showname=` to the `show` output. Use the field in the greeting if you want it to have an effect.

</details>


<details>
<summary>Solution 3</summary>

Store the old value in a local variable before the change, for example `float before = config.DelaySeconds;`, and build the confirmation after `TryApply` succeeds. Since `TryApply` does the change, the simplest way is for each branch to set an `out` string `summary` such as `"delay 3 -> 5"` which the command sends to the player and puts in the log.

</details>


<details>
<summary>Solution 4</summary>

When the command runs, compare the file's last write time with the time the plugin loaded it, and refuse if the file is newer. That needs file access (`System.IO.File.GetLastWriteTimeUtc(path)`), the path of the config file, and a stored load time. A simpler alternative is a rule written in the plugin's description: "after editing the file, always reload before using /greetset". Whether `System.IO` calls are permitted in plugins on your server is not confirmed by the sources used for this course, so test it.

</details>


<details>
<summary>Solution 5</summary>

Problems: the file is written on every join, which costs main-thread time and creates disk wear, and it overwrites any hand edit made since the last reload. Fix: save only when a setting changed through a validated command, or in a rare event such as a scheduled save; do not save in frequent hooks.

</details>


## Knowledge check

**Question:** Where does your plugin code read settings from while handling a player action?

- From the file on disk each time
- From the in-memory object loaded earlier
- From the player's chat message
- From the server console

<details>
<summary>Show the answer</summary>

**Answer:** From the in-memory object loaded earlier

The file is read at load; reading it inside hooks would stall the main thread.

</details>


**Question:** You edit the config file by hand while the plugin is running. What must happen for the plugin to use the new values?

- Nothing, memory updates itself instantly in every case
- The plugin must be reloaded (by the watcher or by `oxide.reload` / `c.reload`)
- The server must be wiped
- The player must reconnect

<details>
<summary>Show the answer</summary>

**Answer:** The plugin must be reloaded (by the watcher or by `oxide.reload` / `c.reload`)

Loading copies the file into memory only at load time.

</details>


**Question:** Why does the example use `float.TryParse` with `CultureInfo.InvariantCulture`?

- It is faster than `Parse`
- It never throws on bad text and reads `5.5` the same way on every server
- It allows negative numbers
- It hides the value from the log

<details>
<summary>Show the answer</summary>

**Answer:** It never throws on bad text and reads `5.5` the same way on every server

`TryParse` reports failure without an exception, and the invariant culture removes language-dependent decimal separators.

</details>


**Question:** When should `SaveConfig()` be called by the settings command?

- Before checking permission
- After every attempt, even rejected ones
- After a validated change succeeded
- Never, the server saves automatically

<details>
<summary>Show the answer</summary>

**Answer:** After a validated change succeeded

Saving a rejected request is useless and saving too often costs main-thread time.

</details>


**Question:** What is the risk of saving the in-memory config after an administrator has edited the file but not reloaded?

- The plugin will crash immediately
- The older in-memory values overwrite the hand edit
- The server restarts
- The permission is revoked

<details>
<summary>Show the answer</summary>

**Answer:** The older in-memory values overwrite the hand edit

Saving writes memory to the file, so unreloaded edits are replaced.

</details>


## Further reading

- [Oxide DynamicConfigFile source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Configuration/DynamicConfigFile.cs): the `ReadObject` and `WriteObject` methods used here.
- [Oxide Plugin.cs source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Plugins/Plugin.cs): how `LoadConfig` and `SaveConfig` behave and report errors.
- [Oxide plugin lifecycle guide](https://docs.oxidemod.com/guides/developers/plugin-lifecycle): config loading in the lifecycle, and the file watcher.
- [Oxide data storage guide](https://docs.oxidemod.com/guides/developers/data-storage): documented patterns for reading and writing JSON files.
- [Carbon owner guide: configuring Carbon](https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/owners/configuring-carbon.md): Carbon's `Watchers` options and the `c.reload` alternative.


---

← [L055 Default configuration generation](Academy-L055-Default-configuration-generation) | [L057 Configuration validation](Academy-L057-Configuration-validation) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
