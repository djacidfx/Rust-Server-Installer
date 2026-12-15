[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L058 Malformed configuration recovery

| | |
| --- | --- |
| Module | 7 · Configuration and data storage |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Explain what happens when a configuration file contains malformed JSON
- Wrap ReadObject in try/catch and treat a null result as a failure too
- Back up the bad file with System.IO.File before any new file is written
- Tell the administrator what happened without leaking file contents

**Before you start**

- [L057 Configuration validation](Academy-L057-Configuration-validation)
- [L017 Null values and exception handling](Academy-L017-Null-values-and-exception-handling)
- [L103 Reading logs and the console while developing](Academy-L103-Reading-logs-and-the-console-while-developing)


## In plain English

Settings files get broken. An administrator deletes a closing brace while editing, pastes text from a web page that swapped the quotes for "smart quotes", saves half a file when the disk is full, or a hosting panel cuts the file short. The result is **malformed JSON**: text that does not follow the rules from [JSON fundamentals](Academy-L053-JSON-fundamentals), so the library cannot turn it into settings.

A plugin has to decide what to do at that moment. There are three common behaviours, and only one is good:

1. **Crash.** The plugin does not load and the server runs without it, perhaps without anyone noticing. Players lose a feature; the administrator learns nothing useful.
2. **Quietly replace.** The plugin sees the error, writes fresh defaults over the broken file and carries on. It looks tidy, but the administrator's hours of careful settings, which were only slightly broken, are destroyed with no trace.
3. **Recover openly.** The plugin catches the error, keeps a **backup copy** of the broken file, starts with defaults so the server is usable, and tells the administrator exactly what happened and where the backup is. Nothing is lost and nothing is hidden.

This lesson teaches the third behaviour. The rule to remember: **never overwrite silently**. If the plugin cannot make a backup, it must leave the broken file alone.

Two terms: an **exception** is the error object that C# raises when something goes wrong (see [Null values and exception handling](Academy-L017-Null-values-and-exception-handling)); to **catch** it with `try` / `catch` means your code decides what happens instead of the program stopping.

## Compatibility and framework notes

This lesson targets **Oxide-style plugins**, which Carbon also loads.

Confirmed from Oxide's source:

- `DynamicConfigFile.ReadObject<T>` calls `JsonConvert.DeserializeObject` with **no** try/catch, so malformed JSON throws to the caller. Oxide's own documentation example wraps `ReadObject` in try/catch and falls back to a new object.
- `LoadConfig()` calls `Config.Load()`, and an exception during load is caught and reported through Oxide's error mechanism as a failed config load ("is the file corrupt"). `SaveConfig()` also catches and reports its own errors.
- `ReadObject<T>` of a **data file** (not the plugin config) creates and writes a default object when the file does not exist or deserialises to null; it requires `T` to have a parameterless constructor.
- Config files are in `oxide/config/<PluginName>.json`; on Carbon in `carbon/configs`. Carbon defines the compile symbol `CARBON`, which the example uses with `#if CARBON`.

The backup uses `System.IO.File` (part of ordinary .NET), because Oxide's sources show no config-backup method.

> **Unverified:** What Oxide does with the plugin after it reports a failed config load from `base.LoadConfig()` (continue loading, or mark the plugin failed) is not confirmed by the sources used for this course. The example is written so it works either way, but test it by corrupting a file on a development server.

> **Unverified:** Whether Oxide or Carbon restrict plugins from using `System.IO` is an open question. If your server blocks it, the compile step will tell you, and the plugin will have to leave the broken file untouched.

> **Unverified:** The example builds the backup path from the relative folder `oxide/config` (or `carbon/configs`), which assumes the server's working directory is the server root. Confirm on your install, or the backup will report that it could not be made, and the file will be left alone.

> **Unverified:** `JsonReaderException.LineNumber` and `LinePosition` are standard Newtonsoft.Json members but are not covered by the sources used for this course. Check them in your IDE.

> **Unverified:** Game members such as `BasePlayer`, `player.displayName`, `player.UserIDString`, `player.IsConnected` and `player.ChatMessage(...)` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Note:** Every example is source-reviewed only: not compiled, not executed, not runtime-qualified.

## Step by step

1. **Decide the recovery policy** before writing code:
   - Load defaults so the server keeps working.
   - Copy the bad file to a clearly named backup in the same folder.
   - Replace the bad file with defaults only if the backup succeeded.
   - Tell the administrator in the console, and in chat when an authorised administrator joins.
2. **Wrap `Config.ReadObject<Configuration>()` in `try`**, and treat a `null` result as an error too, by raising an exception yourself.
3. **In `catch`, call a recovery method**, not a long block of code. The method makes the backup, creates defaults, saves them and records a notice.
4. **Build the backup name from fixed pieces only**: the folder constant, the plugin's `Name`, a time stamp and `.bad`. Never use text from the file.
5. **Use `File.Copy(source, target, false)`**. The `false` means "do not overwrite an existing file", so an old backup is never destroyed.
6. **Report the exception's type and location** (line and position) but not its message text, and never the file contents.
7. **Register an admin permission** `safeconfigloader.admin` in `Init()` and show the notice to players who have it when they connect.
8. **Save the plugin** as `SafeConfigLoader.cs` in `oxide/plugins` (Oxide) or `carbon/plugins` (Carbon), and let it load once so the normal config file exists.
9. **Break the file on purpose.** On Windows (PowerShell), from the server folder:

```powershell
Set-Content -Path .\oxide\config\SafeConfigLoader.json -Value "{ broken"
```

On Ubuntu (bash), from the server folder:

```bash
echo '{ broken' > oxide/config/SafeConfigLoader.json
```

On Carbon use `carbon/configs` in place of `oxide/config`.

10. **Reload and look.** Run `oxide.reload SafeConfigLoader` (Carbon: `c.reload SafeConfigLoader`). Read the console, then list the folder. On Windows:

```powershell
Get-ChildItem .\oxide\config\SafeConfigLoader*
```

On Ubuntu:

```bash
ls -l oxide/config/SafeConfigLoader*
```

You should see the new `SafeConfigLoader.json` and one backup ending in `.bad`.

11. **Practise the repair.** Open the `.bad` file, fix the JSON, and copy it over `SafeConfigLoader.json`, then reload.

## Complete example

**SafeConfigLoader.cs** (complete file)

```csharp
using System;
using System.IO;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("SafeConfigLoader", "WildCat Studio", "1.0.0")]
    [Description("Recovers from a malformed configuration file without losing the original.")]
    public class SafeConfigLoader : RustPlugin
    {
#if CARBON
        private const string ConfigFolder = "carbon/configs";
#else
        private const string ConfigFolder = "oxide/config";
#endif
        private const string AdminPermission = "safeconfigloader.admin";
        private const float MaxDelay = 60f;
        private const string DefaultMessage = "Welcome to the server, {player}!";

        private Configuration config;
        private string recoveryNotice;

        private class Configuration
        {
            [JsonProperty("Message delay in seconds")]
            public float DelaySeconds = 3f;

            [JsonProperty("Welcome message ({player} is replaced by the name)")]
            public string Message = DefaultMessage;
        }

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
        }

        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();

            try
            {
                config = Config.ReadObject<Configuration>();
                if (config == null)
                {
                    throw new InvalidDataException("The configuration file is empty or contains only null.");
                }
            }
            catch (Exception ex)
            {
                RecoverFromBadConfig(ex);
            }

            FixValues();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config);
        }

        private void RecoverFromBadConfig(Exception ex)
        {
            string where = Describe(ex);
            string backup = BackupBadFile();

            // Start with defaults in every case so the plugin can run.
            config = new Configuration();

            if (backup != null)
            {
                SaveConfig();
                recoveryNotice = "SafeConfigLoader: the configuration file was unreadable (" + where
                    + "). A copy was kept as " + backup + " and defaults were loaded.";
                PrintError(recoveryNotice);
            }
            else
            {
                recoveryNotice = "SafeConfigLoader: the configuration file was unreadable (" + where
                    + "). No backup could be made, so the file was left untouched. Defaults are used until it is fixed.";
                PrintError(recoveryNotice);
            }
        }

        private string BackupBadFile()
        {
            try
            {
                string source = Path.Combine(ConfigFolder, Name + ".json");
                if (!File.Exists(source))
                {
                    return null;
                }

                string stamp = DateTime.UtcNow.ToString("yyyyMMdd-HHmmssfff");
                string target = Path.Combine(ConfigFolder, Name + ".json." + stamp + ".bad");
                File.Copy(source, target, false);
                return target;
            }
            catch (Exception ex)
            {
                PrintWarning("Backup of the bad configuration failed (" + ex.GetType().Name + ").");
                return null;
            }
        }

        private static string Describe(Exception ex)
        {
            JsonReaderException reader = ex as JsonReaderException;
            if (reader != null)
            {
                return ex.GetType().Name + ", line " + reader.LineNumber + ", position " + reader.LinePosition;
            }
            return ex.GetType().Name;
        }

        private void FixValues()
        {
            bool changed = false;

            if (float.IsNaN(config.DelaySeconds) || config.DelaySeconds < 0f || config.DelaySeconds > MaxDelay)
            {
                PrintWarning("'Message delay in seconds' was outside 0 to " + MaxDelay + "; set to 3.");
                config.DelaySeconds = 3f;
                changed = true;
            }

            if (string.IsNullOrWhiteSpace(config.Message))
            {
                PrintWarning("'Welcome message' was empty; the default text was restored.");
                config.Message = DefaultMessage;
                changed = true;
            }

            if (changed)
            {
                SaveConfig();
            }
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (recoveryNotice != null && permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage(recoveryNotice);
            }

            timer.Once(config.DelaySeconds, () =>
            {
                if (player != null && player.IsConnected)
                {
                    player.ChatMessage(config.Message.Replace("{player}", player.displayName));
                }
            });
        }
    }
}
```

## How the code works

- **Imports.** `System` gives `Exception` and `DateTime`; `System.IO` gives `File`, `Path` and `InvalidDataException`; `Newtonsoft.Json` gives the attributes and `JsonReaderException`.
- **`#if CARBON ... #else ... #endif`** chooses the config folder at compile time. The server defines `CARBON` when it compiles for Carbon, so the same file works in both.
- **Fields.** `config` is the live settings. `recoveryNotice` is `null` normally and holds the message to show administrators when recovery happened.
- **`LoadConfig()`** calls `base.LoadConfig()` first. If the file is malformed, Oxide reports its own load error at that point (as Oxide's source shows). Then the `try` block asks for the typed object. A `null` result (an empty file, or the text `null`) is converted into an exception on purpose, so one `catch` handles every kind of failure.
- **`RecoverFromBadConfig(ex)`** builds a short description of the error, tries the backup, starts defaults and decides what to do next.
  - *Backup succeeded*: `SaveConfig()` writes defaults over the bad file. This is safe because the original is kept in the `.bad` copy.
  - *No backup*: the file is **not** written. The plugin runs on in-memory defaults and says so loudly.
  - In both cases `PrintError` writes the notice to the console and the log.
- **`BackupBadFile()`** builds the source and target paths with `Path.Combine` from constants and the plugin's `Name`, nothing from the file. `File.Exists` makes sure there is something to copy. `File.Copy(source, target, false)` copies without overwriting. If anything fails (permissions, wrong folder, full disk), the inner `catch` logs only the exception type name and returns `null`, which makes the caller leave the file untouched.
- **`Describe(ex)`** reports the exception type, and for a `JsonReaderException` the line and position, which is what an administrator needs to find the mistake. It deliberately does not return `ex.Message`, because some messages repeat part of the offending text.
- **`FixValues()`** is a small version of the validation from [Configuration validation](Academy-L057-Configuration-validation), run after both normal loads and recoveries. It saves only if it changed something.
- **`OnPlayerConnected`** shows the notice to anyone with `safeconfigloader.admin`, and greets everyone after the configured delay, re-checking that the player is still connected.

## Expected behavior

On a normal first load you should see `SafeConfigLoader.json` appear with two settings and no error lines.

After you replace the file with `{ broken` and reload, you should see in the console:

- an error from Oxide about the failed config load (wording from Oxide, not from this plugin);
- a line from the plugin starting `SafeConfigLoader: the configuration file was unreadable` with the exception type and, for a syntax error, a line and position;
- the path of the backup, which should be a file named like `SafeConfigLoader.json.20261215-101530123.bad` in the config folder.

The folder should then contain a fresh `SafeConfigLoader.json` with defaults and one `.bad` file holding `{ broken`. Players should be greeted as normal. An administrator holding `safeconfigloader.admin` who connects after the recovery should receive the notice in chat.

If you make the backup impossible (for example, run the server from a different working folder so the relative path is wrong), you should see the "No backup could be made" version, and the broken file should still be in place.

## Common mistakes

- **An empty `catch { }`.** It hides the failure, so the server runs with a half-initialised plugin. Always record or report what happened.
- **Writing defaults before backing up.** If the order is reversed, the original is gone. Backup first, write second.
- **Overwriting the backup.** `File.Copy(source, target, true)` replaces an earlier backup and loses the oldest evidence. Use `false` and a time stamp.
- **Forgetting the null case.** A file containing `null`, or an empty file, may not throw but still gives no object. Without the check you get a `NullReferenceException` later in a hook.
- **Catching too early or too late.** `try` must surround `ReadObject`, not only the code that uses the object.
- **Leaving `config` unassigned.** Whatever path you take, `config` must hold an object when `LoadConfig` returns.
- **Building the backup name from a setting.** Never use text from the file in a file name.
- **Notifying everyone.** Chat notices about file paths belong to administrators only.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| "No backup could be made" | Relative folder wrong, folder not writable, `System.IO` blocked, or a name clash within the same millisecond | Check the working directory and permissions; fix the folder constant |
| No `.bad` file appears but defaults load | The recovery branch did not run: the file was valid JSON | Break the file more clearly, for example `{ broken` |
| Plugin does not load at all after corruption | Oxide treats the failed config load as a load failure (not confirmed) | Fix the file, or delete it, then reload; report the behaviour on your version |
| The notice does not appear in chat | The admin does not hold `safeconfigloader.admin`, or connected before the recovery | Grant the permission and reconnect, or read the console |
| Same error after repairing the file | The repaired file is still invalid | Open it in an editor with JSON mode; the squiggles show the first remaining mistake |
| Many `.bad` files | The file is being corrupted repeatedly | Find what writes to it (a panel, a sync tool, another plugin) |

## Security considerations

Recovery code touches the file system and logs, so it can do harm in two directions: by destroying data, and by exposing it.

The naive recovery is two lines long:

*Fragment, not a complete file:*

```csharp
// Naive: swallow the error, overwrite the evidence.
try { config = Config.ReadObject<Configuration>(); }
catch { LoadDefaultConfig(); SaveConfig(); }
```

This is unsafe because it **destroys the administrator's only copy** of a file that was probably almost right, tells nobody, and leaves no trace. It also hides tampering: if the file was altered deliberately (by someone with panel access, or by a malicious sync), nothing records that it happened. The safer recovery, as in the example, keeps the original, says what happened, and refuses to overwrite when it cannot keep a copy.

More rules:

- **Treat the configuration as untrusted input**, even though administrators write it. The recovery path is what runs when the input is wrong, so it must be the most careful code in the plugin.
- **Never log file contents.** The example logs only the exception type and the position. Exception messages from a parser can include a piece of the offending text, and if a secret was typed into the wrong place (a webhook address in a number field), that message would copy it into the log. Do not print `ex.Message` for files that may contain secrets.
- **Back up to the same folder with the same protections.** The backup holds the same secrets as the original, so keep it where the original is, and do not post it in public support threads without removing secrets. Treat `.bad` files like the config file.
- **Never build paths from the file's own text.** A setting such as `"Backup folder": "../../x"` would let the file steer where the plugin writes. The example uses only constants and the plugin name.
- **Do not give the config control over commands.** Recovery to defaults is only safe if the defaults are safe; see [Configuration validation](Academy-L057-Configuration-validation).
- **Limit who is told.** The chat notice goes only to holders of an admin permission. Ordinary players should not learn file paths.
- **Do not widen permissions in recovery.** If the file decides who is allowed to do something, the defaults must be the most restrictive option, not the most open.

## Performance considerations

Recovery happens at load and is rare, so its cost is almost nothing, but a few points matter:

- **One copy, one write.** The recovery makes one `File.Copy` and one `SaveConfig()`. Do not loop or retry in a tight cycle; if the copy fails, give up and say so.
- **Avoid retry storms.** If a hosting panel rewrites a broken file every few seconds and your plugin recovers on every reload, you can fill the folder with backups. The `false` overwrite flag and the time stamp prevent data loss, but you may want to cap how many backups you keep in a later version.
- **Do work on the main thread only briefly.** Plugin code runs on the server's main thread; a file copy of a few kilobytes is instant, but do not copy large data folders in a hook.
- **Do not re-read the file in hooks.** After recovery, `config` is in memory; reading it again each time would repeat the parse and, with a broken file, repeat the failure.
- **Notice storage.** The `recoveryNotice` string is created once at load; sending it to a few administrators is cheap.

## Practice exercises

1. **Run the drill.** Follow the steps: load, break the file, reload, find the backup, repair the backup and restore it. Write down each console line you saw.
2. **Wrong type.** Edit the file so `"Message delay in seconds"` is `"soon"` (valid JSON, wrong type) and reload. Does the recovery branch run? What does `Describe` print?
3. **No backup possible.** Change the backup folder constant to a folder that does not exist, reload with a bad file, and confirm that the original stays in place and the console says so.
4. **Admin notice.** Grant yourself `safeconfigloader.admin`, trigger a recovery and reconnect. Confirm that you see the notice and that a player without the permission does not.
5. **Cap the backups.** Describe, in words and with a code sketch, how you would stop the folder from filling with `.bad` files if the file were broken every minute.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Expected sequence: Oxide's failed-load error; the plugin's `unreadable` error with the exception type and position; the path of a new `.bad` file; then normal operation with defaults. Opening the `.bad` file shows `{ broken`; replace it with valid JSON, copy it over `SafeConfigLoader.json`, then reload.

</details>


<details>
<summary>Solution 2</summary>

The text is valid JSON but a string cannot become a `float`, so reading is expected to throw an exception. Which type it is (`JsonReaderException` or `JsonSerializationException`) depends on the Newtonsoft version, so note what you see. The `catch` still runs and the backup is made. `Describe` prints the type name, plus the line and position only when the exception is a `JsonReaderException`.

</details>


<details>
<summary>Solution 3</summary>

With a missing folder `File.Exists(source)` is false, so `BackupBadFile` returns `null` and the recovery uses the "No backup could be made" branch. `SaveConfig()` is not called by the recovery, so the broken file stays. `FixValues` finds nothing to correct in the defaults, so it does not save either.

</details>


<details>
<summary>Solution 4</summary>

Run `oxide.grant user <your id> safeconfigloader.admin` (Carbon: `c.grant user <your id> safeconfigloader.admin`), corrupt the file, reload the plugin, then disconnect and reconnect. You should receive the chat notice. A player without the permission should only see the greeting.

</details>


<details>
<summary>Solution 5</summary>

Keep a counter of existing backups before copying. With only `System.IO.File` available you can test names from a fixed series, for example check whether `Name.json.1.bad` to `Name.json.20.bad` exist and use the first free number; if all twenty exist, return `null` (no backup, so the file is left untouched) and log that the limit was reached. This bounds the folder to twenty files without needing to list directories, and never deletes anything on its own.

</details>


## Knowledge check

**Question:** What does `DynamicConfigFile.ReadObject<T>` do when the file contains malformed JSON?

- Returns defaults automatically
- Throws an exception to the caller
- Repairs the file
- Deletes the file

<details>
<summary>Show the answer</summary>

**Answer:** Throws an exception to the caller

Oxide's source shows that it calls the JSON deserialiser with no try/catch, so the caller must handle the exception.

</details>


**Question:** What is the correct order in the recovery?

- Write defaults, then back up
- Back up the bad file, then write defaults
- Delete the file, then back up
- Reload every plugin, then back up

<details>
<summary>Show the answer</summary>

**Answer:** Back up the bad file, then write defaults

Writing first would destroy the only copy; backing up first keeps the original.

</details>


**Question:** If the backup cannot be made, what should the plugin do with the broken file?

- Overwrite it with defaults anyway
- Delete it
- Leave it untouched, run on in-memory defaults and report the problem
- Hide the error

<details>
<summary>Show the answer</summary>

**Answer:** Leave it untouched, run on in-memory defaults and report the problem

Overwriting without a backup is exactly the silent data loss the recovery is meant to prevent.

</details>


**Question:** Why does the example avoid logging `ex.Message`?

- It is always empty
- A parser message can echo part of the bad text, which may include a secret
- It makes the server slower
- Oxide forbids it

<details>
<summary>Show the answer</summary>

**Answer:** A parser message can echo part of the bad text, which may include a secret

Logs are often shared; the exception type and position are enough to find the mistake.

</details>


**Question:** Why use `File.Copy(source, target, false)` with a time stamp in the name?

- To make the copy faster
- So an earlier backup is never overwritten
- To compress the file
- To hide the file from the administrator

<details>
<summary>Show the answer</summary>

**Answer:** So an earlier backup is never overwritten

The `false` flag means "do not overwrite", and the time stamp makes each name unique.

</details>


## Further reading

- [Oxide DynamicConfigFile source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Configuration/DynamicConfigFile.cs): shows that `ReadObject` does not catch parser exceptions.
- [Oxide Plugin.cs source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Plugins/Plugin.cs): how `LoadConfig` reports a failed config load.
- [Oxide DataFileSystem source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/DataFileSystem.cs): `ReadObject` for data files, which writes a default when missing.
- [Oxide data storage guide](https://docs.oxidemod.com/guides/developers/data-storage): the documentation example that wraps `ReadObject` in try/catch.
- [JSON specification overview](https://www.json.org/json-en.html): the rules a file must follow to be read at all.


---

← [L057 Configuration validation](Academy-L057-Configuration-validation) | [L059 Persistent player data](Academy-L059-Persistent-player-data) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
