[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L090 Runtime exceptions

| | |
| --- | --- |
| Module | 11 · Security and troubleshooting |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide and Carbon |

**What you will learn**

- Explain the difference between a compiler error and a runtime exception
- Recognise NullReferenceException, KeyNotFoundException, InvalidCastException and FormatException and their usual causes
- Read an exception message and its stack trace in the Oxide console or log
- Replace risky code with null checks, TryGetValue, TryParse and targeted try/catch

**Before you start**

- [L017 Null values and exception handling](Academy-L017-Null-values-and-exception-handling)
- [L089 Compiler errors](Academy-L089-Compiler-errors)
- [L103 Reading logs and the console while developing](Academy-L103-Reading-logs-and-the-console-while-developing)


## In plain English

A plugin that compiles has passed only the first test. The compiler checks that your sentences are grammatical C#; it cannot know what will be true when a player types something unexpected or when a file on disk is damaged. When code meets a situation it cannot handle while it is running, it **throws an exception**: it stops what it was doing, creates an object that describes the problem, and passes that object up through the calling methods looking for code that will **catch** it. If nobody catches it, the framework that called your code (for a hook, that is Oxide or Carbon) deals with it, normally by logging it.

An exception is not the end of the world. The usual effect is that the one action that failed does not finish: a command prints nothing, a reward is not given, a menu does not appear. The server keeps running. The exception is still a bug in your plugin, and often a security bug too, because it shows that input you did not expect reached your code.

Key words you will meet:

- **Exception type:** the name of the kind of problem, such as `NullReferenceException`.
- **Message:** a sentence describing it.
- **Stack trace:** the list of methods that were active when the exception was thrown, newest first. It tells you where to look.
- **Null:** the value meaning "nothing here". A variable holding a reference to an object can instead hold null. Using it as if an object were there is the most common mistake in C#.
- **try/catch:** a pair of blocks. Code in `try` runs; if it throws, control jumps to a matching `catch` block instead of crashing the method.
- **Return value:** the result a method hands back to its caller. Several fixes below use methods that return `true` or `false` instead of throwing.

[Null values and exception handling](Academy-L017-Null-values-and-exception-handling) introduced these ideas. This lesson applies them to the way a Rust server behaves.

## Compatibility and framework notes

This lesson targets both Oxide and Carbon. The four exception types are part of the .NET class library and behave the same on both. What differs is the surrounding framework.

- **Oxide:** the plugin lifecycle page says an exception thrown in `Init` or `Loaded` rolls back the load and emits an error, so the plugin does not start. Oxide's config loading catches a failed config load and reports it. Reading a data file with `DataFileSystem.ReadObject<T>` throws when the JSON is malformed, so you must catch it yourself. Oxide's own guidelines recommend `try`/`catch` with `Puts` logging and null-checking API returns.
- **Carbon:** how Carbon logs an exception thrown by a hook was not confirmed. Carbon has a built-in profiler and logging settings (`Logging` and `Debugging` sections in `carbon/config.json`), but their output format was not confirmed.
- **Same:** how to avoid each exception is plain C# and does not depend on the framework.

> **Unverified:** the exact layout of an exception entry in the Oxide console and log, and whether line numbers appear in stack traces, were not confirmed in the sources the Academy reviewed. Oxide's compiler builds in Debug or Release mode depending on whether a debugger is attached, which may affect line information. The examples below show the shape of a .NET exception only and are labelled illustrative.

> **Unverified:** Game members such as `BasePlayer` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

1. **Find where output goes.** The server console (the F1 console in game for an admin, or the terminal running the server) shows messages as they happen. Oxide also writes logs under `oxide/logs`; on Carbon the folder name `carbon/logs` is inferred from Carbon's source. See [Reading logs and the console while developing](Academy-L103-Reading-logs-and-the-console-while-developing).

2. **Save the complete file below** as `ExceptionDrill.cs` in `oxide/plugins` (Oxide) or `carbon/plugins` (Carbon). The file name equals the class name.

3. **Trigger the safe paths first.** In game, as a player allowed to use chat commands, type `/drillgive 3`, then `/drillgive`, then `/drillgive abc`, then `/drillgive 500`. Watch the replies. Each wrong input should produce a polite message, not a silence.

4. **Break it on purpose in a copy.** Copy `ExceptionDrill.cs` to a working folder (not the live one) and edit that copy. Replace the safe lines with the naive fragments shown under "Security considerations", copy the broken file into the plugins folder, and type the same four commands. Note which produce errors in the console.

5. **Read the output** using the method in the next subsection. Write down the exception type, the message and the first stack trace line that names your plugin.

6. **Apply the matching fix** from the table in "Common mistakes", restore the safe file and confirm the four commands behave.

7. **Record what you found** in a short bug report. [Manual test plans and bug reports](Academy-L106-Manual-test-plans-and-bug-reports) shows a format.

### Reading exception output

A .NET exception entry has the same three parts wherever you see it. This is an illustrative example of the kind of message, not a recorded log line from Oxide:

```text
System.FormatException: Input string was not in a correct format.
  at System.Number.ParseInt32 (...)
  at Oxide.Plugins.ExceptionDrill.CmdGive (BasePlayer player, String command, String[] args)
```

1. **First line:** the type (`System.FormatException`) followed by the message. This is the part to search for.
2. **Stack trace lines starting with `at`:** the newest call is at the top. Frames from `System.` or `Oxide.Core.` are framework code. The first frame that names your plugin class (`Oxide.Plugins.ExceptionDrill.CmdGive`) is where your code made the call that failed. That is the method to open.
3. **Hook or command name:** the last frames often reveal which hook or command started it, which tells you which player action to repeat.

The wording of messages is the standard .NET Framework wording and may differ slightly between versions.

## Complete example

This plugin is written for Oxide-style plugins (also loadable by Carbon). It avoids the four exceptions: it checks arguments, uses `TryParse` and `TryGetValue`, null-checks a plugin lookup, and wraps the file read in `try`/`catch`. It is source-reviewed only: not compiled, not executed, not runtime-qualified.

**ExceptionDrill.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Oxide.Core;
using Oxide.Core.Plugins;

namespace Oxide.Plugins
{
    [Info("ExceptionDrill", "WildCat Studio", "1.0.0")]
    [Description("Shows safe handling of common runtime exceptions.")]
    public class ExceptionDrill : RustPlugin
    {
        private const int MaxAmount = 10;
        private const string DataName = "ExceptionDrill";

        private StoredData stored;
        private bool loadFailed;

        private class StoredData
        {
            public Dictionary<string, int> Counts = new Dictionary<string, int>();
        }

        private void OnServerInitialized()
        {
            try
            {
                stored = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            }
            catch (Exception ex)
            {
                loadFailed = true;
                PrintError("Could not read data file " + DataName + ": " + ex.GetType().Name + ". Saving is disabled until it is fixed.");
            }

            if (stored == null)
            {
                stored = new StoredData();
            }

            if (stored.Counts == null)
            {
                stored.Counts = new Dictionary<string, int>();
            }
        }

        private void Unload()
        {
            if (stored != null && !loadFailed)
            {
                Interface.Oxide.DataFileSystem.WriteObject(DataName, stored);
            }
        }

        [ChatCommand("drillgive")]
        private void CmdGive(BasePlayer player, string command, string[] args)
        {
            if (player == null || stored == null)
            {
                return;
            }

            if (args == null || args.Length < 1)
            {
                player.ChatMessage("Usage: /drillgive <amount from 1 to " + MaxAmount + ">");
                return;
            }

            int amount;
            if (!int.TryParse(args[0], out amount))
            {
                player.ChatMessage("That is not a whole number: " + args[0]);
                return;
            }

            if (amount < 1 || amount > MaxAmount)
            {
                player.ChatMessage("Choose a number from 1 to " + MaxAmount + ".");
                return;
            }

            int total;
            if (!stored.Counts.TryGetValue(player.UserIDString, out total))
            {
                total = 0;
            }

            total += amount;
            stored.Counts[player.UserIDString] = total;
            player.ChatMessage("Recorded " + amount + ". Your running total is " + total + ".");
        }

        [ChatCommand("drillpartner")]
        private void CmdPartner(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }

            Plugin partner = plugins.Find("PartnerPlugin");
            if (partner == null)
            {
                player.ChatMessage("PartnerPlugin is not loaded on this server.");
                return;
            }

            player.ChatMessage("PartnerPlugin is loaded.");
        }
    }
}
```

## How the code works

- **`using` lines:** `System` provides `Exception`; `System.Collections.Generic` provides `Dictionary`; `Oxide.Core` provides `Interface`; `Oxide.Core.Plugins` provides the `Plugin` type used for the lookup.
- **`StoredData`:** a small class holding a dictionary from a player's id text to a number. The data file stores this as JSON. A class used with `ReadObject<T>` needs a parameterless constructor, which a class with no declared constructor has automatically. (The "no constructor" rule applies to the *main plugin class*, not to this nested data class.)
- **`OnServerInitialized`:** the hook that runs once the server is up (and on a runtime reload if it is already running). Config and data are safe to read here. The `try` block reads the data file. `ReadObject<T>` calls the JSON library with no `try`/`catch` of its own, so malformed JSON throws to the caller; the `catch` logs it with `PrintError`, sets `loadFailed` and the code carries on with an empty object so the commands still work. The two `if` checks afterwards cover the case where the read returned null or a dictionary that is null.
- **`Unload`:** writes the data back when the plugin unloads, but only when `stored` is not null (it is null if `OnServerInitialized` never ran) and `loadFailed` is false. The second check stops the plugin from overwriting a damaged file with an empty one, so an administrator can still repair the original by hand.
- **`CmdGive`:** the chat command handler. It returns early if `player` or `stored` is null (the guard against `NullReferenceException`). It checks the argument array before reading `args[0]`, so an empty command does not throw an index error. `int.TryParse` returns `false` for text that is not a whole number, instead of throwing `FormatException`. The range check bounds the value. `TryGetValue` reads the dictionary without throwing `KeyNotFoundException`; if the key is absent it sets `total` to zero. The indexer assignment `Counts[key] = total` is safe for a missing key because assigning adds it.
- **`CmdPartner`:** `plugins.Find(...)` returns null when no plugin has that name, so the code tests for null before using the result.

## Expected behavior

If the plugin loads, you should see its loading message. In game:

- `/drillgive 3` should reply that 3 was recorded and show a running total of 3. Repeating it should raise the total.
- `/drillgive` with nothing after it should show the usage line.
- `/drillgive abc` should say that is not a whole number.
- `/drillgive 500` should ask for a number from 1 to 10.
- `/drillpartner` should say PartnerPlugin is not loaded, unless a plugin with that name is installed.

When the plugin unloads (for example with `oxide.reload ExceptionDrill` or `c.reload ExceptionDrill`), a data file named `ExceptionDrill` should be written in `oxide/data` (Carbon: `carbon/data`), and the totals should survive the reload.

## Common mistakes

| Exception | Typical cause in a plugin | Fix |
| --- | --- | --- |
| `NullReferenceException` | Using a value that is null: a player who disconnected, a `[PluginReference]` field when that plugin is not loaded, the result of a lookup that found nothing, a config section missing from the file | Test for null before use (`if (x == null) return;`), or use `x?.Method()` when a missing object is acceptable |
| `KeyNotFoundException` | Reading `dictionary[key]` for a key that was never added | `TryGetValue`, or `ContainsKey` first |
| `InvalidCastException` | Casting an object to the wrong type, for example `(int)value` when the boxed value is a `long` or `double` | Use the real type, convert with `Convert.ToInt32(value)`, or use `is`/`as` and test the result |
| `FormatException` | `int.Parse("abc")` on text a player typed, or a malformed format string | `int.TryParse`; check the placeholders in `string.Format` |
| `IndexOutOfRangeException` (related) | `args[0]` when the player typed no argument | Check `args.Length` first |
| JSON exception from `ReadObject` | A hand-edited data or config file with a missing comma or quote | Wrap in `try`/`catch`, log it and fall back to a default object |

More mistakes that make debugging harder:

- **Empty `catch` blocks.** `catch { }` hides the failure and leaves a plugin that silently does nothing. Always log what failed and `ex.GetType().Name`.
- **Catching `Exception` around everything.** A giant `try` around a whole method makes it look as though nothing is wrong while the plugin misbehaves. Catch around the one risky call (a file read, a network response), and prevent the others with checks.
- **Logging a player's private information in the message.** See the security section.
- **Using `Init()` for work that needs config or other plugins.** An exception in `Init` or `Loaded` rolls back the plugin load. Do risky work in `OnServerInitialized`.
- **Assuming the player still exists in a delayed callback.** A timer that runs ten seconds later may find the `BasePlayer` has disconnected and its reference is no longer valid; test before use. Which properties are safe after disconnect is a game-member detail that you must confirm in your IDE.

## Troubleshooting

- **A command does nothing and there is no reply.** Check the console right after typing it. An unhandled exception in the handler stops it before the reply. Read the exception type first.
- **The plugin loaded but a feature is dead after a data edit.** Suspect malformed JSON. Open the file in an editor that highlights JSON errors, or restore a backup. JSON needs double quotes, commas between entries and no trailing comma.
- **The error only happens with one player.** Their data may contain a value the others do not, such as a name with unusual characters. Reproduce with that player's data in a test copy.
- **The error only happens after a Rust update.** A game member the plugin reads may have changed; see the stack trace for the first frame in your code and verify the member in your IDE.
- **The stack trace shows no line numbers.** Do not rely on them. Add a `Puts` line before the risky call while debugging, then remove it.
- **You cannot reproduce it.** Ask for the exact command text typed, the player's role, and the time; write them in a bug report ([Manual test plans and bug reports](Academy-L106-Manual-test-plans-and-bug-reports)).

## Security considerations

Runtime exceptions are how many attacks start. A player cannot change your code, but they can control what is typed into commands and menus. If an unexpected value reaches code that assumes it is valid, the plugin may throw, skip a check, or do the wrong thing.

**Naive version:**

*Fragment, not a complete file:*

```csharp
[ChatCommand("drillgive")]
private void CmdGive(BasePlayer player, string command, string[] args)
{
    int amount = int.Parse(args[0]);
    stored.Counts[player.UserIDString] += amount;
    player.ChatMessage("Total: " + stored.Counts[player.UserIDString]);
}
```

**Why it is unsafe:** `args[0]` throws if the player types no argument. `int.Parse` throws `FormatException` for `abc` and `OverflowException` for a huge number. The `+=` on a dictionary entry reads first, so it throws `KeyNotFoundException` the first time a player uses the command. A negative or huge `amount` is accepted, which in a real plugin that gives items or currency would let a player grant themselves unlimited amounts or drive a balance negative. Each failed attempt also writes an exception to the log, so a player can spam the command to flood your logs and bury real problems.

**Safer version:** the complete example above checks the argument count, uses `TryParse`, bounds the number between 1 and `MaxAmount`, and uses `TryGetValue`. The general rule is: validate everything that comes from a player before it reaches any logic, and decide what to do for each wrong input.

Other points:

- **Do not put secrets or private data in exception messages or logs.** A webhook URL, an API token or a player's address in a log entry is a leak, because administrators paste logs into support threads.
- **Do not use an exception as a signal that a rule was broken.** An exception is not a permission check. Check permissions explicitly and refuse politely.
- **Do not swallow exceptions in permission or payment code.** If a check throws and you catch it and continue, you may have allowed the action. In such code, deny when anything goes wrong.

## Performance considerations

- **Throwing is expensive; checking is cheap.** In .NET, creating and throwing an exception costs far more than a null check or `TryParse`. A hook that runs many times a second and throws each time will slow the server and flood the log. Prefer checks.
- **Hot hooks magnify mistakes.** A null reference in a hook such as `OnEntityTakeDamage`, which runs on every hit, can repeat hundreds of times a minute. Hot hooks (hooks that fire very often) include `OnPlayerInput`, `OnEntityTakeDamage`, `OnPlayerAttack` and `CanNetworkTo`; the [hooks reference](Academy-Reference-Hooks) marks them. Keep their bodies small and guarded by early returns.
- **Logging is work too.** Writing a stack trace per failure is slower than writing nothing. Log a failure once, set a flag, and stop repeating it.
- **try/catch around a loop.** Put the `try` inside the loop body if one bad item should not stop the rest; put it outside if one failure should end the whole loop.
- **Do not catch to retry forever.** A loop that catches and retries on every failure can run without end and freeze the main thread, which also runs hooks and timers.

## Practice exercises

1. Run `/drillgive 3`, `/drillgive`, `/drillgive abc` and `/drillgive 500`. For each, write which line of the code is responsible for the reply.
2. In a copy of the plugin, replace `int.TryParse` with `int.Parse(args[0])` and run `/drillgive abc`. Write down the exception type, message and first stack trace line naming your plugin.
3. In a copy, change `TryGetValue` to `stored.Counts[player.UserIDString]` (no check). Run `/drillgive 1` for a player who has no total. What exception do you get, and why?
4. Add a command `/drilltotal` that tells a player their total, or says they have none, without ever throwing.
5. Edit the saved data file `ExceptionDrill.json` so it is invalid JSON (remove a closing brace) and reload the plugin. Describe what the plugin does and which line made that possible.

## Exercise solutions

<details>
<summary>Solution 1</summary>

- `/drillgive 3`: the final `player.ChatMessage("Recorded ...")` after the dictionary update.
- `/drillgive`: the `args == null || args.Length < 1` check and the usage message.
- `/drillgive abc`: the `int.TryParse` check that returns false.
- `/drillgive 500`: the range check `amount < 1 || amount > MaxAmount`.

</details>


<details>
<summary>Solution 2</summary>

You should see a `System.FormatException` with the message that the input string was not in a correct format. The first stack frame naming your plugin is the `CmdGive` method. The fix is `int.TryParse`.

</details>


<details>
<summary>Solution 3</summary>

The dictionary indexer throws `KeyNotFoundException` for a missing key (the message is typically that the given key was not present in the dictionary). The player has no entry yet, and reading with the indexer does not create one. `TryGetValue` avoids it.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("drilltotal")]
private void CmdTotal(BasePlayer player, string command, string[] args)
{
    if (player == null || stored == null)
    {
        return;
    }

    int total;
    if (stored.Counts.TryGetValue(player.UserIDString, out total))
    {
        player.ChatMessage("Your total is " + total + ".");
    }
    else
    {
        player.ChatMessage("You have no total yet.");
    }
}
```

</details>


<details>
<summary>Solution 5</summary>

`ReadObject<T>` throws on malformed JSON because it has no `try`/`catch` of its own. The `try`/`catch` in `OnServerInitialized` catches it, `PrintError` logs what failed and the exception type, the block sets `loadFailed`, and `stored` stays null, so the following `if (stored == null)` line creates an empty object and the commands keep working. Because `loadFailed` is true, `Unload` does not write that empty object over the damaged file, so you can repair the original. Without the `loadFailed` flag the plugin would overwrite your file with an empty one on the next unload, which is a common way to lose data. Totals recorded while the file is damaged are not saved.

</details>


## Knowledge check

**Question:** What is a stack trace?

- A list of every plugin on the server
- The list of methods that were running when the exception was thrown, newest first
- A backup of the data file
- The text a player typed

<details>
<summary>Show the answer</summary>

**Answer:** The list of methods that were running when the exception was thrown, newest first

It shows the chain of calls, so the first frame in your own class tells you where to look.

</details>


**Question:** A player types `/drillgive abc`. Which approach avoids a `FormatException`?

- `int.Parse(args[0])`
- `int.TryParse(args[0], out amount)` and checking the result
- `(int)args[0]`
- An empty `catch` block

<details>
<summary>Show the answer</summary>

**Answer:** `int.TryParse(args[0], out amount)` and checking the result

`TryParse` returns false for invalid text instead of throwing.

</details>


**Question:** Why should you not write an empty `catch { }` block?

- It does not compile
- It makes the server restart
- It hides the failure, so the plugin silently misbehaves
- It deletes the data file

<details>
<summary>Show the answer</summary>

**Answer:** It hides the failure, so the plugin silently misbehaves

Without logging the failed operation and the exception type you cannot find or fix the cause.

</details>


**Question:** `plugins.Find("OtherPlugin")` is used and the other plugin is not installed. What does the code get?

- An exception at once
- An empty plugin that does nothing
- null, so the next use without a check would throw NullReferenceException
- A copy of the plugin loaded from the internet

<details>
<summary>Show the answer</summary>

**Answer:** null, so the next use without a check would throw NullReferenceException

The lookup returns null when the plugin does not exist, so test before use.

</details>


**Question:** Why is `catch (Exception)` around a payment or permission check risky if the code then carries on?

- It slows the check
- It changes the exception type
- The failed check may be treated as passed, allowing an action that should be denied
- It is not allowed in C#

<details>
<summary>Show the answer</summary>

**Answer:** The failed check may be treated as passed, allowing an action that should be denied

In security-sensitive code the safe default after any failure is to deny.

</details>


## Further reading

- [C# exceptions overview](https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/exceptions/): Microsoft's concept hub for try, catch and finally.
- [Dictionary reference](https://learn.microsoft.com/en-us/dotnet/api/system.collections.generic.dictionary-2): documents TryGetValue and the exception the indexer throws.
- [Oxide plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle): what an exception in `Init` or `Loaded` does.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): the recommendation to use try/catch with logging, validate input and null-check API returns.
- [Oxide.Core DynamicConfigFile.cs](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Configuration/DynamicConfigFile.cs): the source showing that `ReadObject<T>` does not catch malformed JSON.

Continue with [Manual test plans and bug reports](Academy-L106-Manual-test-plans-and-bug-reports), then [Hook debugging and plugin conflicts](Academy-L091-Hook-debugging-and-plugin-conflicts).


---

← [L089 Compiler errors](Academy-L089-Compiler-errors) | [L106 Manual test plans and bug reports](Academy-L106-Manual-test-plans-and-bug-reports) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
