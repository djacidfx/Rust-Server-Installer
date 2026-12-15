[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L017 Null values and exception handling

| | |
| --- | --- |
| Module | 2 · C# fundamentals |
| Level | Beginner |
| Time | About 40 minutes |
| Framework | General |

**What you will learn**

- Explain what null means and why using it causes a NullReferenceException
- Guard against null with if checks, the ?. operator and the ?? operator
- Wrap risky work in try, catch and finally and log what went wrong
- Explain that hooks run on the main thread and what is and is not documented about unhandled exceptions

**Before you start**

- [L013 Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections)
- [L014 Dictionaries](Academy-L014-Dictionaries)
- [L015 Methods, parameters and return values](Academy-L015-Methods-parameters-and-return-values)


## In plain English

Two ideas share this lesson because they cause the same kind of trouble: things that are missing, and things that go wrong.

### Null: a variable that holds nothing

A variable that refers to an object (a player, a list, a piece of text) can also hold **`null`**. `null` means "there is nothing here". It is not zero and it is not an empty text; it is the absence of an object. Consider a Rust server. A player disconnects while your code is still holding the variable that pointed to them. A search for "the player named Alex" finds nobody and gives you `null`. A text variable that was never given a value is `null`.

The trouble starts when your code treats nothing as something. If a variable is `null` and you write `player.displayName`, C# has no player to ask for a name. It stops and throws a **`NullReferenceException`**, the most common error in all of C# programming.

Three tools help:

- An **`if` check**: `if (player == null) { return; }`.
- The **null-conditional operator `?.`**. `player?.displayName` means "if `player` is not null, get the name; otherwise the answer is null, and carry on without an error".
- The **null-coalescing operator `??`**, which supplies a fallback: `player?.displayName ?? "unknown"` means "the name, or the text unknown when there is no name".

Also remember that an empty array or list is not null. `names.Count == 0` means "created, but empty". `names == null` means "never created".

### Exceptions: when something goes wrong

An **exception** is C#'s way of reporting that something went wrong and the current code cannot continue: a missing key, a bad number, a null variable, a damaged file. When one is **thrown**, the method stops where it is and C# looks upward through the callers for code prepared to handle it. If nothing handles it, the exception travels to the very top, which in a plugin is Oxide or the game.

You prepare to handle one with **`try`**, **`catch`** and **`finally`**:

*Fragment, not a complete file:*

```csharp
try
{
    // Code that might throw.
}
catch (Exception ex)
{
    // Runs only if something above threw. 'ex' describes what happened.
}
finally
{
    // Runs afterwards in every case, thrown or not.
}
```

Think of `try` as "attempt this", `catch` as "if it fails, do this instead", and `finally` as "whatever happened, tidy up". `ex.GetType().Name` is the kind of problem, such as `FormatException`, and is safe to write in a log. `ex.Message` is a longer description, but it can contain file paths, addresses or values from your files, so this course does not log it.

### Hooks run on the main thread

A **thread** is a line of execution through the program. A Rust server runs the game logic on one main thread, and Oxide hooks and chat commands also run there. Oxide's source and guides state that hooks run on the main thread and that long work in a hook stalls the server; the same is inferred, not documented, for timer callbacks. That has two consequences you must hold in your head:

1. **While your hook runs, nothing else in the game runs.** A slow hook makes everyone's game stutter. Oxide notices: it logs a warning when a plugin hook takes noticeable time, in the form "Calling 'hook' on 'Name vX' took Nms".
2. **An error in your hook happens in the middle of the game's work.** Whether the error is neatly contained depends on who catches it. This is the part where you must be honest about what is known.

### What is documented about unhandled exceptions

Here is exactly what Oxide's guides and source support, and no more:

- An exception thrown from **`Init()`** or **`Loaded()`** aborts the plugin's load: the lifecycle guide says the load is rolled back and an error is emitted.
- Oxide **catches and reports** failures when loading or saving a plugin's configuration file (the failure is raised as an error that the config file may be corrupt).
- **`DataFileSystem.ReadObject<T>` throws** when the JSON file is damaged. It does not catch the error for you; your code must.
- The official Oxide plugin guidelines tell developers to **use try/catch and log with `Puts`**.

What the documentation does **not** say is what Oxide does with an exception that escapes some other hook, a chat command or a timer callback. It may be reported in the console and the server may carry on, but this lesson cannot confirm that for every case or version.

> **Unverified:** Oxide's and Carbon's documentation does not say how they handle an unhandled exception thrown from an ordinary hook, chat command or timer callback. Do not rely on Oxide to contain it. Treat an escaped exception as a bug in your plugin and handle the exceptions you can predict.

## Compatibility and framework notes

This lesson targets both Oxide and Carbon. `null`, `?.`, `??`, `try`, `catch` and `finally` are plain C#, identical on both and safe on any compiler a Rust server uses. The plugin example is Oxide-style (block namespace, `RustPlugin`, one-line class, no constructor). Carbon is expected to load it because it accepts Oxide-style source plugins.

Folder differences: Oxide data files live under `oxide/data/`, Carbon's under `carbon/data/`. The example uses `Interface.Oxide.DataFileSystem` with `ExistsDatafile`, `ReadObject<T>` and `WriteObject`, which Oxide's source and guides confirm; whether Carbon provides the same API surface is covered by the Academy's data lessons rather than verified here.

> **Unverified:** Game members such as `BasePlayer`, `player.displayName` and `player.UserIDString` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Note:** Academy guidance, inferred: the null-conditional `?.` and `??` operators are safe on every compiler. The newer `??=` assignment and nullable reference annotations such as `string?` are avoided because they need a newer C# version and a project setting that plugin builds may not have.

All code is source-reviewed only: not compiled, not executed, not runtime-qualified.

## Step by step

1. Create a file named exactly `NoteKeeper.cs`, matching the class name `NoteKeeper`.
2. Paste the complete example below and save.
3. Copy the file into `oxide/plugins` (Oxide) or `carbon/plugins` (Carbon); the commands follow this list.
4. Watch the console for `NoteKeeper` version `1.0.0`. If a saved data file exists from an earlier run and is intact you will see no warning; if it is damaged you should see a warning line instead, and the plugin should still load.
5. Grant yourself the permission: Oxide `oxide.grant user YourName notekeeper.use`, Carbon `c.grant user YourName notekeeper.use`.
6. In game: `/mynote`, then `/note Raid at dawn`, then `/mynote`, then `/note` with nothing after it.
7. To practise recovery, unload the plugin (on Oxide type `oxide.unload NoteKeeper`; on Carbon move the file out of `carbon/plugins` for a moment), open the data file `NoteKeeper.json` in the server's data folder, damage it by deleting a closing brace, load the plugin again, and look for the warning. The plugin then starts with no notes, and the next unload writes an empty file over the damaged one, so keep a copy of the file first if the contents matter.

On Windows (PowerShell):

```powershell
Copy-Item .\NoteKeeper.cs C:\rustserver\oxide\plugins\NoteKeeper.cs
```

On Ubuntu (bash):

```bash
cp ./NoteKeeper.cs /home/rust/server/oxide/plugins/NoteKeeper.cs
```

`C:\rustserver` and `/home/rust/server` are placeholders: use your own server folder. If you do not have a development server yet, [Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer) shows where the installer puts the plugin folder.

## Complete example

Oxide-style plugin, save as `NoteKeeper.cs`.

**NoteKeeper.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("NoteKeeper", "WildCat Studio", "1.0.0")]
    [Description("Teaches null checks and try/catch with a tiny per-player note.")]
    public class NoteKeeper : RustPlugin
    {
        private const string UsePermission = "notekeeper.use";
        private const string DataName = "NoteKeeper";
        private const int MaxNoteLength = 100;

        // Key: player ID text. Value: the note.
        private Dictionary<string, string> notes;

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        private void Loaded()
        {
            LoadNotes();
        }

        private void Unload()
        {
            SaveNotes();
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            // '?.' and '??' keep a missing player from causing an error.
            string who = player?.displayName ?? "unknown player";
            Puts($"{who} connected; notes stored: {notes.Count}");
        }

        [ChatCommand("note")]
        private void NoteCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (args.Length == 0)
            {
                player.ChatMessage("Usage: /note <text>");
                return;
            }

            string text = string.Join(" ", args).Trim();
            if (text.Length == 0)
            {
                player.ChatMessage("Usage: /note <text>");
                return;
            }

            if (text.Length > MaxNoteLength)
            {
                text = text.Substring(0, MaxNoteLength);
            }

            notes[player.UserIDString] = text;
            player.ChatMessage("Note saved.");
        }

        [ChatCommand("mynote")]
        private void MyNoteCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            string text;
            if (notes.TryGetValue(player.UserIDString, out text))
            {
                player.ChatMessage($"Your note: {text}");
            }
            else
            {
                player.ChatMessage("You have no note yet. Use /note <text>.");
            }
        }

        private void LoadNotes()
        {
            try
            {
                if (Interface.Oxide.DataFileSystem.ExistsDatafile(DataName))
                {
                    // ReadObject throws if the JSON file is damaged.
                    notes = Interface.Oxide.DataFileSystem.ReadObject<Dictionary<string, string>>(DataName);
                }
            }
            catch (Exception ex)
            {
                // Log the real reason for the administrator, then carry on with an empty set.
                PrintWarning($"Could not read the data file {DataName}: {ex.GetType().Name}");
            }
            finally
            {
                // Runs whether the read worked or not: never leave 'notes' as null.
                if (notes == null)
                {
                    notes = new Dictionary<string, string>();
                }
            }
        }

        private void SaveNotes()
        {
            if (notes == null)
            {
                return;
            }

            try
            {
                Interface.Oxide.DataFileSystem.WriteObject(DataName, notes);
            }
            catch (Exception ex)
            {
                PrintWarning($"Could not save the data file {DataName}: {ex.GetType().Name}");
            }
        }
    }
}
```

## How the code works

**`using Oxide.Core;`** gives access to `Interface`, the doorway to Oxide's core services. `using System;` gives access to `Exception`.

**The `notes` field** is deliberately not created on its declaration line. It starts as `null`, and the plugin guarantees that it becomes a real dictionary before any command can use it. That guarantee lives in the `finally` block.

**Hooks.** `Init()` registers the permission. `Loaded()` is a hook that runs after `Init`; Oxide's lifecycle guide recommends it for work that depends on loaded files. `Unload()` runs when the plugin is unloaded, so it saves the notes. `OnPlayerConnected` runs when a player connects.

**`LoadNotes`** is the heart of the lesson. Inside `try` it checks that the data file exists and then calls `ReadObject`. That call can throw if the file is damaged, so the `catch` block catches any `Exception`, writes a warning for the administrator with the real reason, and lets the plugin continue. The `finally` block runs afterwards in all cases and replaces a missing dictionary with an empty one. If the file did not exist, the `try` simply did nothing and `finally` still created the empty dictionary. Also note that `ReadObject` could return `null` for a file whose content is the word `null`; the `finally` covers that too.

**`OnPlayerConnected`.** `player?.displayName ?? "unknown player"` does two jobs: `?.` stops the null error, and `??` supplies readable text for the log line.

**`/note`.** It checks the permission, then checks that something was typed, joins the words with `string.Join(" ", args)`, trims spaces and caps the length with `Substring`. Only then does it store the note under the player's ID. `string.Join` and `Trim` never return `null` here, so no extra null check is needed.

**`/mynote`.** It reads with `TryGetValue` (see [Dictionaries](Academy-L014-Dictionaries)), which avoids both a missing-key error and a null.

**`SaveNotes`.** Writing a file can fail (a full disk, a locked file), so the write is also wrapped in `try/catch`. Because `Unload` is part of shutting down, you do not want a failed save to throw out of it.

**Why catch `Exception`?** It catches everything, which is right at a boundary where you only want to log and recover. Inside your own logic, catch the specific problem you expect, or better still prevent it with a check as `/note` does. Catching everything everywhere hides real bugs.

## Expected behavior

If the plugin loads you should see its name and version `1.0.0` in the console, and a "connected" line with the note count each time a player joins. In game:

- `/mynote` before saving anything: "You have no note yet."
- `/note Raid at dawn`: "Note saved." and then `/mynote` shows "Your note: Raid at dawn".
- `/note` alone: the usage line and no console error.
- Notes should survive a plugin reload, because they are written to a data file named `NoteKeeper` in the data folder when the plugin unloads.

If you damaged the file as in step 7, you should see a warning that the data file could not be read, the plugin should still load, and notes should start empty. A player without the permission sees only the refusal message.

## Common mistakes

- **Using a variable that is null.** The classic `NullReferenceException`. Check before use, or use `?.`.
- **An empty `catch`.** `catch (Exception) { }` swallows the error and tells nobody. Always log what failed and `ex.GetType().Name`, plus what the administrator should check.
- **Catching and ignoring in loops that run for every player.** A repeated failure then repeats the warning for each player and floods the console.
- **Confusing null with empty.** `names.Count == 0` and `names == null` are different questions.
- **Expecting `finally` to be skipped on `return`.** It still runs, which is the point.
- **Putting `ex.Message` in chat or in a log.** It can contain paths, addresses or configuration values. See the security section.
- **Doing the risky work outside the `try`.** Only code inside the braces is protected.
- **Forgetting `using System;`.** The compiler cannot find the type `Exception`.
- **Reading config or data in `Init()` and assuming it exists.** Oxide's lifecycle guide says config and language files load asynchronously, so use `Loaded()` or `OnServerInitialized()` for work that depends on them.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Console shows `NullReferenceException` pointing at your plugin | A variable was null when used | Read the line number in the message, then add a check or `?.` before the failing member access |
| Warning "Could not read the data file" | The JSON in `oxide/data/NoteKeeper.json` is damaged | Repair the file or delete it; the plugin starts with an empty set |
| Notes are gone after a reload | The plugin could not save, or the unload happened through a crash | Look for the "Could not save" warning; check disk space and file permissions |
| `/note` accepts empty text | The `Trim` and length check were removed | Restore both checks |
| Plugin does not compile | `using Oxide.Core;` missing, so `Interface` is unknown | Add the line at the top |
| Plugin does not appear | File name differs from class name, or the class line was split | Name the file `NoteKeeper.cs`; keep the class declaration on one line |

## Security considerations

Exceptions are a security topic because a player can often cause one. Start with the naive plugin:

*Fragment, not a complete file:*

```csharp
[ChatCommand("note")]
private void NoteCommand(BasePlayer player, string command, string[] args)
{
    try
    {
        notes[player.UserIDString] = args[0];
        player.ChatMessage("Note saved.");
    }
    catch (Exception ex)
    {
        player.ChatMessage("Error: " + ex.ToString());
    }
}
```

This is unsafe for two reasons. First, using a `try/catch` to cover for a missing argument is sloppy: the exception is a symptom of unchecked input, and a simple `args.Length` check is cheaper and clearer. Second, `ex.ToString()` produces the full technical description of the failure, including the stack trace with method names and sometimes file paths. Sending it to the player gives a stranger a map of your plugin's insides. It also exposes details that help someone craft a more targeted attack.

The safer version, as in the complete file, validates the input first, tells the player a short fixed sentence, and sends the technical details only to the server console with `PrintWarning` or `Puts`, where administrators read them. A third rule: never put secrets (tokens, passwords, webhook addresses) into exception messages you log, because logs are copied around when people ask for help.

Finally, a swallowed exception can hide an attack. If a failure is silently ignored you will never notice that someone is triggering it repeatedly. Log it.

## Performance considerations

- **Hooks run on the main thread.** Anything slow in a hook, including a `try` block that reads a big file, freezes the game for the time it takes. Reading and writing files in `Loaded` and `Unload` is acceptable; doing it on every chat message is not.
- **Throwing an exception is expensive.** It is far slower than an `if` check. Prefer `TryParse`, `TryGetValue` and null checks for expected situations, and keep `try/catch` for the truly unexpected, such as file problems.
- **A `try` block that never throws costs almost nothing.** Do not avoid it from fear of speed.
- **Do not catch inside tight loops without need.** Put the `try` around the loop when the whole loop should stop on failure.
- **Log sparingly.** A warning on every tick of a repeating timer fills the log fast. Log once, or count and log a summary.
- **Oxide times your hooks.** The warning "Calling hook took N ms" is a hint that a hook is doing too much. See [Performance and memory management](Academy-L094-Performance-and-memory-management) and [Hook debugging and plugin conflicts](Academy-L091-Hook-debugging-and-plugin-conflicts).

## Practice exercises

1. **Easy.** In `OnPlayerConnected`, change the log line so it also prints `player?.UserIDString ?? "no id"`.
2. **Easy.** Add a `/clearnote` command that removes the caller's note with `notes.Remove(...)` and replies with a fixed message either way.
3. **Medium.** Write a method `private bool TryReadAmount(string text, out int amount)` that returns false for null, empty or non-numeric text, using `string.IsNullOrEmpty` first. Explain why checking for null first matters.
4. **Medium.** Add a `/notecount` command that tells an administrator (use a second permission, `notekeeper.admin`) how many notes are stored. Remember to register the new permission in `Init`.
5. **Harder.** Add a `try/catch/finally` around a loop that parses a list of strings with `int.Parse`, counting how many failed in the `finally`. Then rewrite it using `int.TryParse` with no `try` at all, and write a sentence about which is better and why.

## Exercise solutions

<details>
<summary>Solution 1</summary>

*Fragment, not a complete file:*

```csharp
string who = player?.displayName ?? "unknown player";
string id = player?.UserIDString ?? "no id";
Puts($"{who} ({id}) connected; notes stored: {notes.Count}");
```

Both `?.` expressions return `null` when `player` is `null`, and `??` replaces the null with text.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("clearnote")]
private void ClearNoteCommand(BasePlayer player, string command, string[] args)
{
    if (!permission.UserHasPermission(player.UserIDString, UsePermission))
    {
        player.ChatMessage("You do not have permission to use this command.");
        return;
    }

    notes.Remove(player.UserIDString);
    player.ChatMessage("Your note, if you had one, has been removed.");
}
```

`Remove` returns false when the key is missing and does not throw, so no extra check is needed.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
private bool TryReadAmount(string text, out int amount)
{
    amount = 0;
    if (string.IsNullOrEmpty(text))
    {
        return false;
    }

    return int.TryParse(text, out amount) && amount > 0;
}
```

Checking for null first matters because calling a member such as `text.Length` on a null variable would throw. `int.TryParse` handles null itself, but the habit protects code that does more with the text.

</details>


<details>
<summary>Solution 4</summary>

Register `notekeeper.admin` in `Init()`, then in the new command check `permission.UserHasPermission(player.UserIDString, "notekeeper.admin")` and reply with `notes.Count`. Grant it with `oxide.grant user YourName notekeeper.admin` (Carbon `c.grant`). Keep the permission name prefixed with the plugin name in lower case.

</details>


<details>
<summary>Solution 5</summary>

With `try/catch/finally`: loop inside `try` calling `int.Parse`, increment a `failed` counter in `catch`, and print the counter in `finally`. Be aware that after the first exception inside the `try`, the loop stops unless the `try` is inside the loop. Better is `int.TryParse` in a plain loop: it never throws, the loop continues, and it is much faster for bad input. Use exceptions for the unexpected, and checks for the expected.

</details>


## Knowledge check

**Question:** What does `player?.displayName` return when `player` is `null`?

- An exception is thrown
- `null`, and no exception
- An empty string
- The text "null"

<details>
<summary>Show the answer</summary>

**Answer:** `null`, and no exception

The `?.` operator only accesses the member when the left side is not null; otherwise the whole expression is null.

</details>


**Question:** When does a `finally` block run?

- Only when an exception was thrown
- Only when no exception was thrown
- In every case, after the `try` and any `catch`
- Never, if the method returns early

<details>
<summary>Show the answer</summary>

**Answer:** In every case, after the `try` and any `catch`

`finally` is for tidy-up that must happen regardless of what happened.

</details>


**Question:** What does Oxide's lifecycle guide say happens after an unhandled exception in `Init()` or `Loaded()`?

- The plugin load is rolled back and an error is emitted
- Oxide ignores it completely
- The server shuts down
- Oxide restarts the hook in a loop

<details>
<summary>Show the answer</summary>

**Answer:** The plugin load is rolled back and an error is emitted

The lifecycle guide states that an exception in `Init` or `Loaded` rolls back the compile and emits an error. What happens in other hooks is not documented.

</details>


**Question:** Why should you avoid sending `ex.ToString()` to a player?

- It is too short to be useful
- It can reveal internal details such as method names and file paths
- It always contains a password
- Chat cannot show text

<details>
<summary>Show the answer</summary>

**Answer:** It can reveal internal details such as method names and file paths

Technical failure details help the administrator, but they should stay in the server log, not in player chat.

</details>


## Further reading

- [Exceptions (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/exceptions/): the official concept hub for try, catch, finally and throwing.
- [Member access operators including `?.` (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/operators/member-access-operators): the null-conditional operator in detail.
- [Oxide plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle): what happens when `Init` or `Loaded` fails.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): the recommendation to use try/catch and log with `Puts`, and to avoid blocking the main thread.
- [Oxide data storage guide](https://docs.oxidemod.com/guides/developers/data-storage): how data files are read and written.


---

← [L016 Classes, objects and inheritance](Academy-L016-Classes-objects-and-inheritance) | [L018 Attributes, namespaces and access modifiers](Academy-L018-Attributes-namespaces-and-access-modifiers) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
