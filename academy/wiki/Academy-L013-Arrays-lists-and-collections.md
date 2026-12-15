[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L013 Arrays, lists and collections

| | |
| --- | --- |
| Module | 2 · C# fundamentals |
| Level | Beginner |
| Time | About 40 minutes |
| Framework | General |

**What you will learn**

- Explain the difference between an array and a List<T>
- Create, fill, read and remove items from a list
- Loop over a collection with foreach
- Check an index before using it so a player cannot crash a command

**Before you start**

- [L008 Variables and data types](Academy-L008-Variables-and-data-types)
- [L011 Boolean logic and conditionals](Academy-L011-Boolean-logic-and-conditionals)
- [L012 Loops](Academy-L012-Loops)


## In plain English

So far you have kept one value in each variable: one player name, one health number, one yes-or-no answer. A Rust server almost never deals with only one of anything. It has many players online, many items in a backpack, many permissions in a group and many lines in a rules message. A **collection** is a single variable that holds several values of the same kind, in order.

C# gives you two collections that beginners meet first.

An **array** is a collection with a fixed size. You decide at the start how many slots it has, and that number never changes. Think of a hotbar in Rust: six slots, always six, whether or not anything is in them.

A **List<T>** (said "list of T") is a collection that can grow and shrink. Think of a chat log: new lines are added at the bottom and old ones fall off the top. The `T` is a placeholder for the kind of thing the list holds, so `List<string>` is a list of text values and `List<int>` is a list of whole numbers. A type that takes a placeholder like this is called a **generic** type. You write the real type inside the angle brackets.

Both collections number their slots starting at **zero**. The first slot has **index** 0, the second has index 1, and so on. A hotbar with six slots has indexes 0 to 5. Asking for index 6 is a mistake, and C# stops your code with an error rather than guessing what you meant. Much of this lesson is about avoiding that error, because on a server the number often comes from a player typing a command.

By the end you will have a small plugin that keeps a checklist of welcome steps in an array, keeps the last few players who joined in a list, prints the list of online players, and lets a player ask for step number N without being able to crash anything by typing a silly number.

You need a beginner's grasp of variables ([Variables and data types](Academy-L008-Variables-and-data-types)), conditions ([Boolean logic and conditionals](Academy-L011-Boolean-logic-and-conditionals)) and loops ([Loops](Academy-L012-Loops)). The next lesson, [Dictionaries](Academy-L014-Dictionaries), covers the collection you reach for when you want to look something up by name instead of by position.

## Compatibility and framework notes

This lesson targets both Oxide and Carbon. The example is an Oxide-style source plugin: a block-scoped `namespace Oxide.Plugins`, an `[Info]` attribute, and a class that inherits `RustPlugin` declared on a single line. Carbon loads Oxide-style source plugins, so the same file is expected to load there too. Carbon's own native dialect (`namespace Carbon.Plugins` and `CarbonPlugin`) is not used here.

What is the same on both: `List<T>`, arrays and `foreach` are plain C# and belong to the .NET class library that Rust plugins run on, not to Oxide or Carbon. What differs is only where you put the file (`oxide/plugins` on Oxide, `carbon/plugins` on Carbon) and the console commands you use to reload and grant permissions.

> **Note:** Academy guidance, inferred rather than published by Oxide or Carbon: Rust plugins run on the .NET Framework 4.x class library (the `net48` target). Use the older, plain forms of collections. Write `new List<string>()` and `new[] { "a", "b" }`, and avoid the newer square-bracket collection syntax such as `string[] a = ["x", "y"];`, which depends on a recent C# version your server's compiler may or may not accept.

> **Unverified:** Game members such as `BasePlayer`, `BasePlayer.activePlayerList` and `player.displayName` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

Everything in this lesson is source-reviewed only: not compiled, not executed, not runtime-qualified.

## Step by step

1. Create a new text file named exactly `PlayerLists.cs`. The file name must match the class name inside it, letter for letter, including capitals. If they differ, Oxide refuses to load the plugin.
2. Open it in your code editor and paste the complete file from the next section.
3. Copy the file into your server's plugin folder. On Oxide that is `oxide/plugins`; on Carbon it is `carbon/plugins`. The paths in the commands below, `C:\rustserver` and `/home/rust/server`, are only placeholders: replace them with the real location of your server. If you do not have a development server yet, read this lesson now and come back to the copy step after [Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer), which shows where the installer puts the plugin folder. The command for your system is shown just below this list.

On Windows (PowerShell):

```powershell
Copy-Item .\PlayerLists.cs C:\rustserver\oxide\plugins\PlayerLists.cs
```

On Ubuntu (bash):

```bash
cp ./PlayerLists.cs /home/rust/server/oxide/plugins/PlayerLists.cs
```

Then continue:

4. Watch the server console. Oxide and Carbon watch the folder and compile a new file automatically. You should see a line saying the plugin was loaded, with the version `1.0.0`. If you see an error instead, read the Troubleshooting section below.
5. Give yourself the permission the commands need. In the server console on Oxide type `oxide.grant user YourName playerlists.use`. On Carbon type `c.grant user YourName playerlists.use`. Replace `YourName` with your in-game name.
6. In the game chat, try `/steps`, then `/step 2`, then `/step 99`, then `/step banana`, then `/online`.

## Complete example

This is an Oxide-style plugin. Save it as `PlayerLists.cs`.

**PlayerLists.cs** (complete file)

```csharp
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("PlayerLists", "WildCat Studio", "1.0.0")]
    [Description("Teaches arrays and lists with a welcome checklist and an online player list.")]
    public class PlayerLists : RustPlugin
    {
        private const string UsePermission = "playerlists.use";
        private const int MaxRecentJoiners = 5;
        private const int MaxNamesShown = 20;

        // An array: fixed size, three slots, indexes 0 to 2.
        private readonly string[] welcomeSteps = { "Read the rules", "Set your home", "Join a team" };

        // A list: starts empty and grows as players connect.
        private readonly List<string> recentJoiners = new List<string>();

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null)
            {
                return;
            }

            recentJoiners.Add(player.displayName);

            // Keep the list short: remove the oldest name while we are over the limit.
            while (recentJoiners.Count > MaxRecentJoiners)
            {
                recentJoiners.RemoveAt(0);
            }
        }

        [ChatCommand("steps")]
        private void StepsCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            for (int i = 0; i < welcomeSteps.Length; i++)
            {
                // Humans count from 1, arrays count from 0.
                player.ChatMessage($"Step {i + 1}: {welcomeSteps[i]}");
            }
        }

        [ChatCommand("step")]
        private void StepCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            // Safe version: check that an argument exists, that it is a number,
            // and that the number points at a real slot before using it.
            if (args.Length == 0)
            {
                player.ChatMessage("Usage: /step <number>");
                return;
            }

            int stepNumber;
            if (!int.TryParse(args[0], out stepNumber))
            {
                player.ChatMessage("Please type a whole number, for example /step 2");
                return;
            }

            int index = stepNumber - 1;
            if (index < 0 || index >= welcomeSteps.Length)
            {
                player.ChatMessage($"There are only {welcomeSteps.Length} steps.");
                return;
            }

            player.ChatMessage($"Step {stepNumber}: {welcomeSteps[index]}");
        }

        [ChatCommand("online")]
        private void OnlineCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            List<string> names = new List<string>();
            foreach (BasePlayer other in BasePlayer.activePlayerList)
            {
                if (names.Count >= MaxNamesShown)
                {
                    break;
                }

                names.Add(other.displayName);
            }

            player.ChatMessage($"Online ({names.Count} shown): {string.Join(", ", names.ToArray())}");
            player.ChatMessage($"Recent joiners: {string.Join(", ", recentJoiners.ToArray())}");
        }
    }
}
```

## How the code works

**`using System.Collections.Generic;`** at the top tells C# where to find `List<T>`. A `using` line imports a **namespace**, a named folder of ready-made types. Arrays need no `using` line because they are built into the language. If you forget this line the compiler says it cannot find the type `List<>`.

**`private const string UsePermission`** names the permission once. `const` means the value never changes. Writing the permission text once avoids typos in the three places that use it.

**The array.** `private readonly string[] welcomeSteps = { ... };` creates an array of text values. The `[]` after `string` is what marks it as an array. The braces list the starting contents, so the compiler counts three slots. `readonly` means the variable cannot be pointed at a different array later, though the contents of the slots could still be changed. `welcomeSteps.Length` is the number of slots (arrays say `Length`, lists say `Count`).

**The list.** `new List<string>()` creates an empty list. `Add` puts a value on the end. `RemoveAt(0)` removes whatever is at index 0 and slides everything after it down by one place. In `OnPlayerConnected` the `while` loop removes the oldest name until the list is back to five names. This is a simple way to keep "the last five" without letting the list grow for ever.

**`Init()`** is a **hook**: a method with a special name that Oxide calls for you at a particular moment. `Init` is called when the plugin starts, and here it registers the permission. The permission name starts with the plugin name in lower case followed by a dot, which is the Oxide convention.

**`OnPlayerConnected(BasePlayer player)`** is another hook. Oxide calls it each time a player connects and hands you the player. The first thing the method does is check `player == null`, because working with a missing player would cause an error (the next lessons cover `null` in detail).

**`/steps`** uses a `for` loop with a counter `i` that starts at 0 and stops before `Length`. It prints `i + 1` so players see "Step 1" for index 0.

**`/step`** is the careful version. It checks, in order, that an argument exists (`args.Length == 0`), that it is a number (`int.TryParse`, which returns true or false instead of crashing), and that the number maps to a real slot (`index < 0 || index >= welcomeSteps.Length`). Only then does it read `welcomeSteps[index]`.

**`/online`** uses `foreach` to visit every connected player. `foreach (BasePlayer other in BasePlayer.activePlayerList)` reads as "for each player in the list of active players, call that player `other`". Collecting names in a second list lets the code stop after 20, and `string.Join(", ", ...)` glues the names into one line separated by commas.

## Expected behavior

If the plugin loads, the console should show the plugin name and version `1.0.0`. In game, a player who has the `playerlists.use` permission should see:

- `/steps`: three lines, "Step 1: Read the rules" through "Step 3: Join a team".
- `/step 2`: one line, "Step 2: Set your home".
- `/step 99`: the message "There are only 3 steps." and no error in the console.
- `/step banana`: the message asking for a whole number.
- `/online`: a line with the names of connected players and a line with the last few players who joined since the plugin loaded.

A player without the permission should see the permission refusal message for every command. The recent-joiners list starts empty when the plugin loads and is not saved, so it is emptied on every reload.

## Common mistakes

- **Counting from 1.** The first slot is 0. `welcomeSteps[3]` on a three-slot array is one past the end. Symptom: an `IndexOutOfRangeException` (arrays) or `ArgumentOutOfRangeException` (lists). Fix: use indexes 0 to `Length - 1`, and check before you read.
- **`Length` versus `Count`.** Arrays have `Length`; `List<T>` has `Count`. The compiler error says the type does not contain a definition for the other word.
- **Forgetting `new`.** `List<string> names;` creates a variable that holds nothing yet. Using it later throws a `NullReferenceException`. Write `= new List<string>();`.
- **Changing a list while looping over it.** Calling `Add` or `Remove` on a list inside a `foreach` over that same list throws an `InvalidOperationException`. Collect what you want to change in a second list, then apply it after the loop.
- **File name and class name differ.** `playerlists.cs` with `class PlayerLists` fails to load. Rename the file to `PlayerLists.cs`.
- **Splitting the class line.** `public class PlayerLists` on one line and `: RustPlugin` on the next breaks the loader's one-line rule.
- **Missing `using System.Collections.Generic;`.** The compiler cannot find `List<>`.
- **Missing semicolon.** Every statement ends with `;`. The compiler points at the line after the one that is missing it.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Plugin does not appear in the loaded list | File name does not equal class name, or the file is in the wrong folder | Check `PlayerLists.cs` is in `oxide/plugins` (or `carbon/plugins`) and spelled the same as the class |
| Compiler error about `List<>` | `using System.Collections.Generic;` missing | Add the line at the very top of the file |
| "Missing plugin name prefix" warning | Permission name does not start with the lower-case plugin name and a dot | Use `playerlists.use` |
| Commands answer "You do not have permission" | Permission not granted | Run the grant command from step 5, then try again |
| Changes seem ignored | Old version still loaded | Save the file again, or run `oxide.reload PlayerLists` (Carbon: `c.reload PlayerLists`) |
| `/online` shows nothing or an error | Game member names may differ on your server version | Check `BasePlayer.activePlayerList` in your IDE against your server's assemblies |

## Security considerations

Anything a player types into a command is **untrusted input**: the player, not you, chooses it. The most common beginner bug with collections is using that input as an index.

Here is the naive version of `/step`:

*Fragment, not a complete file:*

```csharp
[ChatCommand("step")]
private void StepCommand(BasePlayer player, string command, string[] args)
{
    int stepNumber = int.Parse(args[0]);
    player.ChatMessage(welcomeSteps[stepNumber - 1]);
}
```

It is unsafe for three separate reasons. If the player types `/step` with nothing after it, `args[0]` does not exist and C# throws an index error. If they type `/step banana`, `int.Parse` throws a format error. If they type `/step 500`, the array lookup throws again. Every one of those is an unhandled exception caused by a message anyone can send. At best it fills the console with errors; at worst a stack of repeated errors hides a real problem. The safe version in the complete example checks all three conditions and answers politely.

A second risk is **unbounded growth**. If `OnPlayerConnected` added every name to the list and never removed any, the list would grow with every connection until the server restarted. A hostile person who reconnects hundreds of times would grow it faster. The cap with `RemoveAt(0)` and the `MaxNamesShown` limit in `/online` are small defences: they bound memory use and keep chat messages short.

Finally, the commands check the `playerlists.use` permission before doing anything. Hiding a command is not protection; the check is.

## Performance considerations

- **Hooks run on the main thread**, the same thread that runs the whole game. A hook that loops over thousands of items delays everyone's frame. Looping over 5 names is nothing; looping over every entity on the map every second is not.
- **`RemoveAt(0)` shifts every remaining item.** For a list of 5 this is irrelevant. For a list of 100,000 it is slow. Remove from the end, or use another structure, when lists get large.
- **`Contains` and `IndexOf` scan the list from the start.** The cost grows with the list. When you search often, a dictionary ([Dictionaries](Academy-L014-Dictionaries)) is faster.
- **Creating a new `List<string>` on every command allocates memory** that the garbage collector must later clean up. It is fine for a command a player types occasionally. Do not do it inside a hook that fires many times per second, such as one that runs for every hit or every movement tick; keep a reused list in a field instead and call `Clear()` on it. Later lessons on [performance and memory](Academy-L094-Performance-and-memory-management) go further.
- **Pre-size when you know the size.** `new List<string>(20)` reserves room for 20 items so the list does not need to resize while filling.

## Practice exercises

1. **Easy.** Add a fourth welcome step, "Find a base location", to `welcomeSteps`. Reload the plugin and confirm `/steps` shows four lines and `/step 4` works.
2. **Easy.** Change `MaxRecentJoiners` to 3 and explain, in a comment, why the list now holds fewer names.
3. **Medium.** Add a `/lastjoined` command that prints only the most recently joined name, or the text "Nobody has joined since the plugin loaded" when the list is empty. Remember that the last item has index `Count - 1`.
4. **Medium.** Add a `/stepsrev` command that prints the steps in reverse order using a `for` loop that counts down.
5. **Harder.** Create a `List<string>` called `announcements` in the plugin with three messages. Add a command that prints the next message each time it is typed, wrapping back to the first after the last. Keep a counter field for the position.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add the text to the array initialiser:

*Fragment, not a complete file:*

```csharp
private readonly string[] welcomeSteps = { "Read the rules", "Set your home", "Join a team", "Find a base location" };
```

Because the loops use `welcomeSteps.Length`, nothing else needs to change. This is why you use `Length` instead of writing the number 3 anywhere.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
// Only the newest three names are kept, so older names are removed sooner.
private const int MaxRecentJoiners = 3;
```

The `while` loop removes the oldest name whenever `Count` is greater than the limit, so a smaller limit leaves fewer names behind.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("lastjoined")]
private void LastJoinedCommand(BasePlayer player, string command, string[] args)
{
    if (!permission.UserHasPermission(player.UserIDString, UsePermission))
    {
        player.ChatMessage("You do not have permission to use this command.");
        return;
    }

    if (recentJoiners.Count == 0)
    {
        player.ChatMessage("Nobody has joined since the plugin loaded.");
        return;
    }

    player.ChatMessage(recentJoiners[recentJoiners.Count - 1]);
}
```

The empty check comes first. Without it, `Count - 1` would be -1 and reading that index would throw.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
for (int i = welcomeSteps.Length - 1; i >= 0; i--)
{
    player.ChatMessage($"Step {i + 1}: {welcomeSteps[i]}");
}
```

Start at the last index, repeat while `i` is zero or more, and subtract one each time.

</details>


<details>
<summary>Solution 5</summary>

Use a field `private int nextAnnouncement;` and a list field. In the command, read `announcements[nextAnnouncement]`, then `nextAnnouncement++`, and if `nextAnnouncement >= announcements.Count` set it back to 0. The wrap-around check is the same kind of bounds check as in `/step`. Check that the list is not empty first, so you never read from a list that has no items.

</details>


## Knowledge check

**Question:** A `List<string>` holds four names. Which index reads the last name?

- 4
- 3
- 1
- 0

<details>
<summary>Show the answer</summary>

**Answer:** 3

Indexes start at 0, so four items use indexes 0, 1, 2 and 3.

</details>


**Question:** What is the main difference between an array and a `List<T>`?

- An array has a fixed size; a list can grow and shrink
- An array can only hold numbers
- A list cannot be used in a `foreach` loop
- An array is slower to create than any list

<details>
<summary>Show the answer</summary>

**Answer:** An array has a fixed size; a list can grow and shrink

An array's size is set when it is created. A list resizes as you add and remove items.

</details>


**Question:** Which call is safest when a player types a number that you will use as an index?

- `int.Parse(args[0])`
- Check `args.Length`, use `int.TryParse`, then compare the index with the size
- Catch the error and ignore it every time
- Assume players only type valid numbers

<details>
<summary>Show the answer</summary>

**Answer:** Check `args.Length`, use `int.TryParse`, then compare the index with the size

Player input is untrusted. Checking before use avoids errors a player could trigger on purpose.

</details>


**Question:** What happens if you call `recentJoiners.Add(...)` inside a `foreach` over `recentJoiners`?

- The new item is visited later in the same loop
- Nothing, it is allowed
- An `InvalidOperationException` is thrown
- The list is cleared

<details>
<summary>Show the answer</summary>

**Answer:** An `InvalidOperationException` is thrown

C# does not allow a list to change size while it is being enumerated by `foreach`.

</details>


## Further reading

- [Arrays (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/builtin-types/arrays): the official description of arrays, indexes and default values.
- [List<T> class (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/api/system.collections.generic.list-1): every method on a list, including `Add`, `Remove` and `Contains`.
- [Iteration statements (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/statements/iteration-statements): `for`, `foreach`, `while` and `do`.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): input validation, null checks and keeping hooks light.
- [Oxide plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle): when `Init` and the other lifecycle hooks are called.


---

← [L012 Loops](Academy-L012-Loops) | [L014 Dictionaries](Academy-L014-Dictionaries) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
