[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L103 Reading logs and the console while developing

| | |
| --- | --- |
| Module | 3 · Development environment |
| Level | Beginner |
| Time | About 30 minutes |
| Framework | Oxide and Carbon |

**What you will learn**

- Locate the server console, the installer's log views and the framework's log folders
- Tell Puts, PrintWarning and PrintError output apart and know when to use each
- Recognise the loader's common error messages and what they mean
- Write log lines that help you without leaking secrets or flooding the console

**Before you start**

- [L017 Null values and exception handling](Academy-L017-Null-values-and-exception-handling)
- [L019 Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer)
- [L025 Plugin directories and deployment](Academy-L025-Plugin-directories-and-deployment)


## In plain English

When a plugin loads, fails to load or misbehaves, the server tells you, but only in text, and only in a few places. Learning to read that text is the most useful debugging skill you will gain. A **log** is a running record of what the server and its plugins reported, in time order. The **console** is a window (or a panel) where you watch the log live and type commands.

There are three **levels** of message that matter for plugins:

- **Information**: something happened that you may want to know. In a plugin you write it with `Puts`.
- **Warning**: something is odd but the server carried on. In a plugin you write it with `PrintWarning`.
- **Error**: something failed. In a plugin you write it with `PrintError`.

Oxide's plugin guidelines ask authors to choose the call that fits the message's importance and to keep console and chat output limited. Frameworks write their own lines at those levels as well: a plugin that does not compile produces an error from the framework, not from your plugin, because your plugin never started.

You read logs by looking for **your plugin's name** and for words such as `error`, `warning`, `exception` and `failed`. An **exception** is the program's way of saying "something went wrong that I did not expect"; it usually prints a **stack trace**, a list of the places in the code the program was passing through when the problem occurred, newest first.

## Compatibility and framework notes

Both frameworks print to the server console and keep log files. The messages differ in wording and the folders differ in name.

- **Oxide.** Oxide's owner documentation says errors are logged under `oxide/logs`. Oxide's compiler writes its own file named like `oxide.compiler_<date>.log` in the log directory. The loader prints the reasons a plugin was rejected. Core hook-timing warnings look like "Calling 'hook' on 'Name vX' took Nms".
- **Carbon.** Carbon's source defines a logs folder (`carbon/logs`, name inferred from the source), a profiler and a `Logging` section in its `config.json`. It has a community hook `OnCompilationFail`, and the `Compiler` config section has an `UnloadOnFailure` option. `c.plugins` lists loaded plugins and `c.plugininfo` shows information about one. Carbon does not recognise `o.` commands.
- **Different words, same job.** Where Oxide says "plugin filename must match the main class", Carbon's compiler thread reports its own text for the same mistake. The exact text depends on the version; this lesson shows the Oxide wording from Oxide's documentation and source and tells you what to look for in Carbon.
- **Installer log views.** The Windows manager's `logs` shows the last 100 lines of the game's log, optionally filtered by a word, and `./Manage-RustServer.ps1 logs` follows the log until <kbd>Ctrl+C</kbd>. The last five earlier logs are kept as `server-DATE-TIME.log`. On Ubuntu the menu's logs entry shows the last 100 lines of the server's systemd journal, and `sudo rustctl logs` follows filtered output; lines the installer considers private are left out.
- **Honest status.** The installer's guides call parts of this unqualified: its console helpers (`console COMMAND`) report "sent, not confirmed" and the guide says it has not confirmed whether a real Rust server writes the replies to the log it reads. The framework features were limitedly tested in the superseded 2.0.0-rc.1. For 2.0.0 they were tried on real servers, but not with real players (`docs/EXTENSIONS.md`).

> **Unverified:** Whether your plugin's `Puts` lines appear in the installer's `logs` view was not confirmed by the Academy. If they do not, read the server console window (Windows), the Rust client's <kbd>F1</kbd> console as an owner, or the framework's own log files.

> **Unverified:** Exact wording and the format of prefixes (for instance whether `Puts` prints the plugin name in brackets) differ by version. Examples below say "something like". Trust what your own console prints.

> **Unverified:** Game members such as `player.displayName` and `player.UserIDString`, if you use them, come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

1. **Open the live view.** On Windows the server runs in its own console window. Keep it visible beside your editor. On Ubuntu, open a second terminal and run the installer's follow command:

   ```bash
   sudo rustctl logs
   ```

   On Windows you can follow the log from PowerShell instead:

   ```powershell
   ./Manage-RustServer.ps1 logs
   ```

   Press <kbd>Ctrl+C</kbd> to stop following. Run it from the installer's server folder (the installer's guide adds `-InstallRoot "..."` when you use a non-default folder).

2. **Open the in-game console.** In the Rust client, press <kbd>F1</kbd>. If your Steam account is an owner on the server, you can type framework commands there. Output appears in the same panel.

3. **Check the framework is alive.** Type `oxide.version` (Oxide) or `c.version` (Carbon). Both print a version. No answer means the framework did not load: read the log near start-up before touching your plugin.

4. **Deploy a plugin** (lesson [Plugin directories and deployment](Academy-L025-Plugin-directories-and-deployment)). Use the `LogDemo` plugin from the next section.

5. **Find your plugin's lines.** Filter by its name. On Windows, the manager menu's logs entry asks for a filter word; type `LogDemo`. On Ubuntu the menu's logs entry asks "Show only lines containing". On Ubuntu you can also pipe the follow output into an ordinary filter. Stop with <kbd>Ctrl+C</kbd>.

   ```bash
   sudo rustctl logs | grep --line-buffered LogDemo
   ```

   On Windows, use the menu filter, or read the server's own console window, because the Academy did not confirm that the manager's log output can be piped.

6. **Read errors from the top.** If a plugin fails, the first error is usually the cause and later lines are results. Scroll up to the first line that mentions your file name.

7. **Read the compiler messages.** A compiler error has a **file name**, a **line and column in brackets**, an **error code** and a **message**, for example a code such as `CS1002` (a semicolon was expected) or `CS0246` (a type or namespace was not found). Go to that line, but also look one line above: a missing semicolon is reported on the *next* line.

8. **Look in the log files** if the console scrolled past. Oxide: `oxide/logs`. Carbon: `carbon/logs`. On Ubuntu these are under `/opt/rustserver/game/...` and need `sudo` to read.

9. **Change one thing, reload, read again.** Reload with `oxide.reload LogDemo` or `c.reload LogDemo`, then compare the new lines with the old.

10. **Save an error report.** When you ask for help, copy only the plugin's own lines and the error, after you have removed Steam IDs, addresses and secrets (see Security).

## Complete example

`LogDemo` writes one line at each level, catches a problem on purpose and logs it, and shows a timer being cleaned up. Save it as `LogDemo.cs`, copy it to the plugin folder and watch the console.

**LogDemo.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("LogDemo", "YourName", "1.0.0")]
    [Description("Writes information, warning and error lines and logs a problem it catches on purpose.")]
    public class LogDemo : RustPlugin
    {
        private Timer reminder;

        private void Init()
        {
            Puts("LogDemo: Init, the earliest stage.");
        }

        private void Loaded()
        {
            Puts("LogDemo: Loaded.");
        }

        private void OnServerInitialized()
        {
            Puts("LogDemo: the server has finished starting. This is an information line.");
            PrintWarning("LogDemo: this is a warning line. Something is odd, but nothing is broken.");

            try
            {
                int zero = 0;
                int result = 10 / zero;
                Puts("LogDemo: result is " + result);
            }
            catch (System.DivideByZeroException ex)
            {
                PrintError("LogDemo: caught a problem on purpose: " + ex.GetType().Name);
            }

            reminder = timer.Once(5f, () => Puts("LogDemo: five seconds after start."));
        }

        private void Unload()
        {
            if (reminder != null)
            {
                reminder.Destroy();
            }

            Puts("LogDemo: Unload.");
        }
    }
}
```

This is source-reviewed only: not compiled, not executed, not runtime-qualified. It uses the Oxide-style namespace; Carbon loads Oxide-style source plugins, but that is unverified for this file.

## How the code works

- `private Timer reminder;` is a **field**: a variable that belongs to the plugin and lives as long as the plugin does. It stores a timer so `Unload` can stop it.
- `Init`, `Loaded`, `OnServerInitialized` and `Unload` are the lifecycle methods described in Oxide's plugin lifecycle documentation: the plugin passes through them in that order, and `Unload` runs when the plugin is removed or reloaded. Each prints one `Puts` line so you can see the order.
- `PrintWarning` and `PrintError` write at the warning and error levels, so the framework can show them differently. Use them for what they mean, not to get attention.
- `try { ... } catch (...) { ... }` runs code that might fail. Dividing by zero makes C# throw a `DivideByZeroException`; the `catch` block receives it as `ex` and logs what failed and `ex.GetType().Name`, the kind of error. It does not log `ex.Message`, which can contain paths or values. This is the safe way to turn a crash into a useful log line. Oxide's guidelines recommend try/catch with `Puts` logging.
- `timer.Once(5f, ...)` runs the lambda (an inline mini-method written `() => ...`) once, five seconds later. The timer is kept in `reminder`, and `Unload` calls `reminder.Destroy()` so a reload does not leave a timer calling into the old copy.

## Expected behavior

If the plugin loads you should see lines like these, in about this order (prefixes and colours will differ):

```text
LogDemo: Init, the earliest stage.
LogDemo: Loaded.
LogDemo: the server has finished starting. This is an information line.
LogDemo: this is a warning line. Something is odd, but nothing is broken.
LogDemo: caught a problem on purpose: DivideByZeroException
LogDemo: five seconds after start.
```

The warning and error lines should be shown in a different colour or with a level marker in a normal console. Reloading the plugin should print `LogDemo: Unload.` and then the start-up lines again. The framework's own line for loading the plugin (something like `Loading plugin LogDemo v1.0.0` in Oxide) appears near the first line.

Common loader messages and what they mean (taken from Oxide's documentation and source; wording varies by version):

| Message (Oxide wording, approximate) | Meaning |
| --- | --- |
| Plugin filename X.cs must match the main class | The file name and class name differ. |
| Main plugin class should not have a constructor defined | Remove the constructor. |
| ... is a uMod plugin, not an Oxide plugin | Namespace `uMod.Plugins` was used. Use `Oxide.Plugins`. |
| Info attribute missing | No `[Info(...)]` line. |
| Version warning | The version is not `major.minor.patch`. |
| Missing plugin name prefix | A permission name does not start with the lower-case plugin name and a dot. Only a warning. |
| Calling hook X resulted in a conflict between the following plugins | Two plugins returned different non-null values for one hook. |
| Calling 'hook' on 'Name vX' took Nms | Your hook is slow and blocks the main thread. |

## Common mistakes

- **Not looking at the first error.** Later lines are often consequences.
- **Reading an old log.** Check the time on the line, or reload and compare.
- **Searching for the wrong name.** The log uses the plugin's name, not the file's path.
- **Confusing a compile error with a runtime error.** A compile error means the plugin never started. A runtime error appears after it loaded, often when a hook or command runs.
- **Typing Oxide commands on Carbon** (`oxide.reload`, `o.reload`) and reading "unknown command" as a plugin fault.
- **Printing in the wrong level.** An error logged with `Puts` is easy to miss, and a flood of warnings hides real ones.
- **Leaving debug lines in a finished plugin.** They fill logs and, in busy hooks, slow the server.
- **Posting whole logs publicly.** They can contain player addresses and Steam IDs.
- **Forgetting the log is a copy of the past.** Changing the plugin does not change old lines.

## Troubleshooting

| Symptom | Likely cause and fix |
| --- | --- |
| No line from your plugin at all | The file is in the wrong folder, the framework is not loaded, or the watcher is off. Check `oxide.version` / `c.version`, folder names and reload by hand. |
| Only errors from the framework, nothing from the plugin | It did not compile. Read the first error with your file name in it. |
| The error line number is one too high or low | The compiler reports where it noticed the problem. Look at the line above as well. |
| The same warning repeats | A hook or timer calls your logging in a loop. Log less, or log once. |
| `sudo rustctl logs` shows nothing for your plugin | Your `Puts` lines may not reach the journal. Use the in-game console or the framework's log files. |
| A command prints "sent, not confirmed" | The installer could not read a reply. Read the server console or the log for the result. |
| Carbon prints compilation failures only in a file | Look in `carbon/logs`, and check the `Logging` settings in `carbon/config.json`. |

## Security considerations

**Naive version.** To debug a Discord notification, you log the webhook address, the player's name and ID and every chat line:

*Fragment, not a complete file:*

```csharp
Puts("Posting to " + webhookUrl + " for " + player.displayName + " (" + player.UserIDString + "): " + message);
```

**Why that is unsafe.** A webhook address is a secret: anyone who reads it can post as your bot. Logs are copied into support threads, screenshots, backups and the installer's reports, and the installer's qualification notes say its Windows log view can show player addresses. A Steam ID and a name tie activity to a real person. Logging every chat line records private conversation. Player-controlled text (a name or message) can also contain line breaks or fake log markers that make a forged line look like a real one.

**Safer version.**

*Fragment, not a complete file:*

```csharp
private static string Mask(string id)
{
    if (string.IsNullOrEmpty(id) || id.Length < 6)
    {
        return "***";
    }

    return "***" + id.Substring(id.Length - 4);
}

// later, in a method:
Puts("Sending a Discord notification for player " + Mask(player.UserIDString) + ".");
```

- Never log secrets: not webhook addresses, passwords, tokens or keys. Log that an action happened.
- Mask or leave out identifiers when you can, and keep what you log to what you need.
- Do not log chat content unless the feature requires it and your players know.
- Cut line breaks out of any player-controlled text before logging it.
- Before you share a log, read it and remove IDs, addresses and secrets. Keep raw logs private.
- Remember that an error message can contain a path or a URL. Read before pasting.

## Performance considerations

Logging is not free. Every `Puts` builds a string and writes to the console and often to a file. In a hook that runs many times a second (damage, movement, entity creation) a log line per call produces thousands of lines a minute, fills the disk and slows the main thread, because hooks run on it. Log in rare events (load, unload, errors), or add a debug setting that is off by default. Build messages only when needed. Prefer logging a summary every minute over a line per event. Oxide warns when a hook takes noticeable time and shows averages, so let that warning guide you, and remove debug logging before you ship. Destroy timers in `Unload`; a timer left running after a reload keeps calling into old code and keeps logging.

## Practice exercises

1. Deploy `LogDemo` and find all six lines in the log. Which of them are information, warning and error?
2. Remove a semicolon from `LogDemo.cs` and deploy. What does the framework print, and on which line?
3. Rename the file to `logdemo.cs` and deploy. What does the loader say?
4. Add a setting `private bool debug = false;` and log a debug line only when it is true.
5. Write the log line you would use to record that a player used a reward command, without any secret and with the Steam ID masked.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Information: Init, Loaded, the start-up line, the five-second line. Warning: the warning line. Error: the caught-problem line. Plugin and framework lines may also appear from the framework itself.

</details>


<details>
<summary>Solution 2</summary>

The compiler prints an error with your file name, the line and column, and a code such as CS1002 saying a semicolon was expected. The line number can be the line after the one you edited, because the compiler notices the problem when it reaches the next token. The plugin does not load.

</details>


<details>
<summary>Solution 3</summary>

Oxide should log that the plugin filename must match the main class (the exact wording varies by version). Fix the file name to `LogDemo.cs`, with the same capital letters as the class name, because that is the rule to follow whatever your file system does with case.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
private bool debug = false;

private void LogDebug(string message)
{
    if (debug)
    {
        Puts("LogDemo debug: " + message);
    }
}
```

Call `LogDebug("...")` instead of `Puts`. The name `LogDebug` avoids a clash with Unity's own `Debug` class.

</details>


<details>
<summary>Solution 5</summary>

`Puts("Reward claimed by player " + Mask(player.UserIDString) + ".");` The line states the event and a masked identifier, includes no secret and no player-controlled text.

</details>


## Knowledge check

**Question:** Which call writes a warning from a plugin?

- Puts
- PrintWarning
- timer.Once

<details>
<summary>Show the answer</summary>

**Answer:** PrintWarning

Oxide's guidelines name Puts, PrintWarning and PrintError for the three levels.

</details>


**Question:** A plugin does not appear in the log at all after copying the file. What do you check first?

- That the framework is loaded and the file is in the right folder
- That the world seed is correct
- That the player has a skin

<details>
<summary>Show the answer</summary>

**Answer:** That the framework is loaded and the file is in the right folder

A wrong folder or an unloaded framework produces no plugin lines.

</details>


**Question:** Why log with a masked Steam ID instead of the full ID?

- Masked IDs run faster
- Logs are shared and copied, so identifiers should be limited
- The server cannot read full IDs

<details>
<summary>Show the answer</summary>

**Answer:** Logs are shared and copied, so identifiers should be limited

Logs reach support threads, backups and screenshots.

</details>


**Question:** Where does Oxide log errors?

- carbon/logs
- oxide/logs
- oxide/plugins

<details>
<summary>Show the answer</summary>

**Answer:** oxide/logs

Oxide's owner documentation says errors are logged under `oxide/logs`.

</details>


## Further reading

- [Oxide docs: plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines) for the advice to choose Puts, PrintWarning or PrintError and to limit output.
- [Oxide docs: plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle) for the order in which `Init`, `Loaded`, `OnServerInitialized` and `Unload` run, and what happens when `Init` throws.
- [Oxide docs: data files for owners](https://docs.oxidemod.com/guides/owners/data-files) for `oxide/data`, `oxide/config` and the `oxide/logs` folder.
- [Carbon: configuring Carbon](https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/owners/configuring-carbon.md) for the `Logging`, `Compiler` and `Watchers` settings.
- [Carbon: local server hosting](https://carbonmod.gg/devs/local-server-hosting) for attaching a debugger, which is the next step beyond log reading.


---

← [L025 Plugin directories and deployment](Academy-L025-Plugin-directories-and-deployment) | [L026 Creating an empty plugin](Academy-L026-Creating-an-empty-plugin) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
