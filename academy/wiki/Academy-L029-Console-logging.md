[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L029 Console logging

| | |
| --- | --- |
| Module | 4 · Your first plugins |
| Level | Beginner |
| Time | About 25 minutes |
| Framework | Oxide |

**What you will learn**

- Choose between Puts, PrintWarning and PrintError for a message
- Build a log line from text and values with + and with a format string
- Catch an error with try and catch and report it instead of letting it escape
- Decide what must never be written to a log

**Before you start**

- [L026 Creating an empty plugin](Academy-L026-Creating-an-empty-plugin)
- [L028 First chat command](Academy-L028-First-chat-command)
- [L017 Null values and exception handling](Academy-L017-Null-values-and-exception-handling)


## In plain English

When you write a plugin you cannot see inside it while it runs. **Logging** is the answer: your plugin writes short text lines to the server console, and the framework can also keep log lines in files. You read those lines later to learn what happened.

Oxide gives every plugin three ready-made ways to write a line:

- `Puts` for ordinary information ("the plugin started").
- `PrintWarning` for something odd that is not yet a failure ("the configuration value is too large, using the maximum").
- `PrintError` for something that went wrong ("could not read the file").

The Oxide plugin guidelines ask authors to pick the level by how important the message is, and to keep output small. A log that says everything says nothing, because the one useful line is lost among thousands of others.

You already used `Puts` in the first two lessons. This lesson teaches the habits that make logging useful: clear messages, the right level, catching errors so one bad input does not break the plugin, and never writing secrets or private data into a file that many people may read.

## Compatibility and framework notes

This lesson targets **Oxide-style plugins** and the file is expected to run on **Carbon** too, which provides the same helper names on its Oxide-compatible base class.

The sources confirm `Puts` (with a text or with a format string and values) and `PrintWarning` in Oxide's base plugin source. `PrintError` is used in the official Oxide tutorial, but its exact signature was not read separately, so we call it only with a single text, exactly as the tutorial does.

Where the log goes: the Oxide docs say errors are written under `oxide/logs`, and lines also show in the server console. The sources do not confirm that every `Puts` line is also written to a file, so treat the console as the place you can rely on. On Carbon the folder name is `carbon/logs` (inferred from the code, not confirmed by a documentation page).

The uMod framework (a different thing from Oxide) logs with `Logger.Info`. That API is not used here and does not exist on an Oxide Rust plugin.

> **Unverified:** Everything here is source-reviewed only: not compiled, not executed, not runtime-qualified. Game members such as `BasePlayer` and `player.ChatMessage(...)` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** The exact format of console lines (time stamps, brackets, the plugin name prefix) depends on the framework version and is not specified in the sources used for this course. Describe what you see, do not rely on a fixed format.

## Step by step

### 1. Create the file

Create `LogDemo.cs` in your work folder.

### 2. Type the complete example

Copy it from the next section. Notice which level each message uses.

### 3. Copy to the server

Windows (PowerShell):

```powershell
Copy-Item .\LogDemo.cs "C:\RustServer\oxide\plugins\LogDemo.cs"
```

Ubuntu (bash):

```bash
cp ./LogDemo.cs /home/rust/server/oxide/plugins/LogDemo.cs
```

Carbon users copy to `carbon/plugins`.

### 4. Watch the console while the plugin loads

Look for the `Puts` lines from `Init` and `OnServerInitialized`. Many consoles colour warnings and errors differently, which makes them easy to find.

### 5. Run the commands in game

Type `/logdemo` in chat, then `/logdemo 7` and `/logdemo abc`. Each should produce a different console line. The last one triggers the warning path.

### 6. Find the log file

Open the `oxide/logs` folder (Carbon: `carbon/logs`) and look for the newest file. Open it in an editor and look for your lines, in particular the `PrintError` line from step 7. Do not be surprised if ordinary `Puts` lines are not there: the sources used here only confirm errors going to that folder. The console is the reliable place to read your output.

### 7. Trigger the error path on purpose

Type `/logdemo_fail`. The command contains a deliberate mistake that is caught. Read the `PrintError` line, and confirm that the plugin still answers other commands afterwards.

## Complete example

**LogDemo.cs** (complete file)

```csharp
using System;

namespace Oxide.Plugins
{
    [Info("Log Demo", "YourName", "1.0.0")]
    [Description("Shows the three logging levels and safe error handling.")]
    public class LogDemo : RustPlugin
    {
        private int commandCount;

        private void Init()
        {
            // Information: normal start-up.
            Puts("Log Demo is starting.");
        }

        private void OnServerInitialized()
        {
            // Puts with a format string: {0} is replaced by the first value.
            Puts("The server is ready. Commands used so far: {0}", commandCount);
        }

        [ChatCommand("logdemo")]
        private void LogDemoCommand(BasePlayer player, string command, string[] args)
        {
            commandCount++;

            if (args.Length == 0)
            {
                Puts("logdemo used by " + player.displayName + " with no argument.");
                player.ChatMessage("Logged. Try /logdemo 7 or /logdemo abc.");
                return;
            }

            int number;
            if (!int.TryParse(args[0], out number))
            {
                // Something odd, but the plugin can carry on.
                PrintWarning("logdemo: the argument was not a whole number.");
                player.ChatMessage("Please type a whole number, for example /logdemo 7.");
                return;
            }

            Puts("logdemo: number {0} was typed.", number);
            player.ChatMessage("Thank you. The number is " + number + ".");
        }

        [ChatCommand("logdemo_fail")]
        private void LogDemoFailCommand(BasePlayer player, string command, string[] args)
        {
            try
            {
                // A deliberate mistake: 10 divided by zero throws an error.
                int zero = 0;
                int result = 10 / zero;
                player.ChatMessage("Result: " + result);
            }
            catch (Exception ex)
            {
                // Report the problem and keep the plugin running.
                PrintError("logdemo_fail failed: " + ex.GetType().Name);
                player.ChatMessage("Something went wrong. An administrator has been told in the console.");
            }
        }

        private void Unload()
        {
            Puts("Log Demo is stopping after {0} command uses.", commandCount);
        }
    }
}
```

## How the code works

`using System;` brings in the `Exception` type that `catch` uses. Everything else is as in earlier lessons.

`private int commandCount;` is a **field**: a variable that belongs to the class and keeps its value as long as the plugin is loaded. `int` is a whole number. A new plugin starts at 0. When the plugin reloads, the field starts again from 0, because a reload creates the plugin anew.

`Puts("Log Demo is starting.");` writes an information line.

`Puts("... {0}", commandCount)` uses a **format string**. The `{0}` is a placeholder that is replaced by the first value after the text. A second value would use `{1}`. This is useful when the text has several values. The `+` form (`"text " + value`) does the same job; use whichever reads better.

`commandCount++` adds 1. `++` is shorthand for "plus one".

`if (args.Length == 0)` handles the no-argument case first, logs it, replies and leaves with `return`.

`int.TryParse(args[0], out number)` tries to turn text into a whole number. It returns `true` if it worked, and puts the number into the variable `number` (the `out` keyword means the method fills the variable for us). We use `!` (not) so that the code inside runs only when it did **not** work. We chose `PrintWarning` here because the player made an input mistake; the plugin is fine.

`Puts("logdemo: number {0} was typed.", number);` logs the successful case with a value.

The `try { ... } catch (Exception ex) { ... }` block runs the risky code inside `try`. If it throws an error, execution jumps to `catch`, which receives the error in `ex`. `ex.GetType().Name` is the kind of error, here `DivideByZeroException`. We log what failed and that type with `PrintError`, tell the player in plain words, and carry on. Without the `try`, the error would escape the handler; the framework would report it, but the player would see nothing.

`Unload` logs the last line when the plugin stops.

## Expected behavior

If the plugin loads you should see `Log Demo is starting.` and `The server is ready. Commands used so far: 0` in the console.

In game: `/logdemo` should log a line naming you and reply `Logged. Try /logdemo 7 or /logdemo abc.` `/logdemo 7` should log `logdemo: number 7 was typed.` and reply that the number is 7. `/logdemo abc` should log a warning line (often shown in a different colour) and reply asking for a whole number. `/logdemo_fail` should log an error line containing "divide by zero" and reply with the safe message, and the next command should still work.

After `oxide.reload LogDemo` the stop line should show the count so far, and the start line should show 0 again.

## Common mistakes

- **Using `Puts` for everything.** Warnings and errors then look like ordinary news. Use the three levels.
- **Logging inside very frequent code.** A line for every player movement or every tick makes the log grow by thousands of lines a minute.
- **Catching an error and doing nothing.** An empty `catch { }` hides real problems. Always log what failed and `ex.GetType().Name`.
- **Wrong placeholder numbers.** `{1}` with only one value fails at runtime. Count from 0.
- **Forgetting `using System;`.** Without it `Exception` is unknown and the file will not compile.
- **Putting a `+` in the wrong place.** `"count: " + 1 + 2` gives `count: 12`, not `count: 3`. Use parentheses for sums or a format string.
- **Expecting field values to survive a reload.** `commandCount` resets; use saved data (a later module) for anything that must persist.

## Troubleshooting

**No lines in the console.** Check the plugin loaded and that you watched the right console. Some hosting panels show a trimmed console; look at the log file instead.

**The warning and error look like normal lines.** Not every console colours them. Search the log text for the words you wrote.

**"Exception" is not found.** Add `using System;` at the top of the file.

**Lines appear twice.** Two copies of the plugin are loaded (for example `LogDemo.cs` and `LogDemo copy.cs`). Remove the copy.

**The log file is huge.** Something logs too often. Search the file for the most repeated line and reduce it.

## Security considerations

Logs are files. Many people may read them: other administrators, a hosting provider's support staff, or anyone you paste them to when you ask for help. That makes logging a security topic.

**Naive version.** Logging everything a player sends and everything a plugin knows:

*Fragment, not a complete file:*

```csharp
Puts("Player typed: " + string.Join(" ", args));
Puts("Webhook is " + webhookUrl);
Puts("Player network address is " + playerAddress);
```

**Why it is unsafe.** The first line copies untrusted text into the log; a player can send very long text, or text with line breaks that fakes extra log lines (called *log injection*), or text that hides real entries. The second line writes a secret, a web hook address that lets anyone post to your channel, into a file that is often shared when asking for help. The third writes private player data that you may have no reason, and sometimes no right, to keep.

**Safer version.** Log the *event*, not the raw data: `Puts("logdemo used by " + player.displayName)`. Display names are chosen by players too, so on a real server keep them short and strip line breaks before logging them. Cut any player text to a short length first and remove line breaks. Never log passwords, tokens or web hook addresses; if you must show that a secret exists, log only that it is set, for example `Webhook configured: yes`. Do not log players' network addresses unless the server owner has a clear reason and a privacy policy.

> **Security:** Treat every log file as public. Anything you would not paste into a public forum thread should not be written to a log.

Also remember that the text of an exception (`ex.Message` or `ex.ToString()`) can contain file paths, addresses or values from your files, and administrators often paste logs into support threads. Log the operation that failed, `ex.GetType().Name` and what to check next. Send players a plain sentence with no technical detail.

## Performance considerations

`Puts` writes to the console (and the framework may also write to a file). That is input and output work (called *I/O*), which is slow compared with ordinary calculations. One line per command is fine. One line per tick, per hit or per item movement is not.

Rules of thumb: never log inside hooks that run constantly (the hook list marks the hot ones); avoid building long text in a loop for a log nobody reads; and remove debug lines when you are finished. If you need detailed logging while developing, put it behind a configuration switch (the next lessons show configuration) and turn it off by default.

Building text with `+` creates a new text object each time. For a handful of lines that is harmless; in a loop that runs hundreds of times, prefer a `StringBuilder` or log once after the loop.

## Practice exercises

1. Add `Puts` lines to `OnServerInitialized` that print the plugin version text you chose in `Info`.
2. Change the `/logdemo` handler so that numbers larger than 100 log a `PrintWarning` and reply that the maximum is 100.
3. Write a command `/logdemo_list` that logs, one line at a time, the display names of all connected players. Read the output.
4. Turn the deliberate division error into a different one: read an item of an empty array. Catch it and log it as an error.
5. Add a private field `debug` that is `false` by default and a helper method `DebugLog(string text)` that logs only when `debug` is `true`. Use it in two places.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Type the version into the text yourself, since reading it back from the attribute needs features this lesson has not covered: `Puts("Log Demo version 1.0.0 is ready.");`. Remember to change this line when you change the version, which is why a later lesson reads it from one place.

</details>


<details>
<summary>Solution 2</summary>

After a successful `TryParse`, add:

*Fragment, not a complete file:*

```csharp
if (number > 100)
{
    PrintWarning("logdemo: " + number + " is above the maximum of 100.");
    player.ChatMessage("The maximum is 100.");
    return;
}
```

Place it before the success `Puts`, so only valid numbers reach the success path.

</details>


<details>
<summary>Solution 3</summary>

Loop over `BasePlayer.activePlayerList` with `foreach (BasePlayer other in BasePlayer.activePlayerList)` and call `Puts(other.displayName);` inside. The list holds the players currently connected. Do not change who is connected while looping.

</details>


<details>
<summary>Solution 4</summary>

Inside `try`, write `string[] empty = new string[0]; string first = empty[0];`. `ex.GetType().Name` is `IndexOutOfRangeException`, which tells you an index was outside the bounds of the array. Log it with `PrintError("Reading the first entry failed (" + ex.GetType().Name + "). Check that the array is not empty.");`.

</details>


<details>
<summary>Solution 5</summary>

Add `private bool debug = false;` and:

*Fragment, not a complete file:*

```csharp
private void DebugLog(string text)
{
    if (debug)
    {
        Puts("[debug] " + text);
    }
}
```

Call `DebugLog("number parsed");` where you want a trace. Changing `debug` to `true` turns the lines on, and `false` silences them without deleting the calls.

</details>


## Knowledge check

**Question:** A player typed text that is not a valid number. Which level fits best?

- PrintError
- PrintWarning
- Puts only, never log it
- Throw an exception

<details>
<summary>Show the answer</summary>

**Answer:** PrintWarning

It is odd but not a failure of the plugin, which is what a warning is for. Errors are for things that went wrong inside the plugin.

</details>


**Question:** What does {0} do in Puts("Ready: {0}", count)?

- Prints the characters {0}
- Is replaced by the first value after the text
- Starts a new line
- Is a comment

<details>
<summary>Show the answer</summary>

**Answer:** Is replaced by the first value after the text

Placeholders are numbered from zero and replaced by the values that follow.

</details>


**Question:** Which of these must never be written to a log?

- The plugin name
- A player's display name in a command audit line
- A web hook address or password
- The version number

<details>
<summary>Show the answer</summary>

**Answer:** A web hook address or password

Logs are often shared when asking for help, so secrets in them leak.

</details>


**Question:** What does an empty catch block do?

- Logs the error automatically
- Stops the server
- Hides the error, so you never learn what went wrong
- Retries the code

<details>
<summary>Show the answer</summary>

**Answer:** Hides the error, so you never learn what went wrong

Always log in catch, or handle the problem in a meaningful way.

</details>


## Further reading

- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines) - says to choose Puts, PrintWarning or PrintError by importance and to limit output.
- [Oxide: your first plugin](https://docs.oxidemod.com/guides/developers/my-first-plugin) - uses PrintError and Puts in a real example.
- [Oxide.CSharp base plugin source](https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/CSharpPlugin.cs) - where Puts and PrintWarning are declared.
- [Oxide data files and logs](https://docs.oxidemod.com/guides/owners/data-files) - the folders for data, config and log files.
- [Oxide best practices](https://docs.oxidemod.com/guides/developers/best-practices) - includes protecting secrets and validating input.


---

← [L028 First chat command](Academy-L028-First-chat-command) | [L030 Individual player messages](Academy-L030-Individual-player-messages) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
