[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L014 Dictionaries

| | |
| --- | --- |
| Module | 2 · C# fundamentals |
| Level | Beginner |
| Time | About 35 minutes |
| Framework | General |

**What you will learn**

- Explain what a key and a value are and why keys must be unique
- Add, read, update and remove entries in a Dictionary
- Read a possibly missing key safely with TryGetValue and ContainsKey
- Loop over every entry of a dictionary

**Before you start**

- [L013 Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections)


## In plain English

In [Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections) every value had a position: slot 0, slot 1, slot 2. Positions work well when you care about order, but they are a poor way to find something. If a plugin keeps the server rules, you would rather ask for "the PvP rule" than remember that it happens to be in slot 4.

A **dictionary** is a collection that stores **pairs**. Each pair has a **key**, which is the thing you look up by, and a **value**, which is the thing you get back. A paper dictionary works the same way: the word is the key and the definition is the value. In C# the type is written `Dictionary<TKey, TValue>`, where `TKey` is the type of the keys and `TValue` the type of the values. A `Dictionary<string, int>` maps text to whole numbers. A `Dictionary<string, string>` maps text to text.

Rust servers are full of this shape of data:

- Player ID mapped to how many times they have joined.
- Permission name mapped to a description.
- Item short name mapped to a price.
- Rule topic mapped to the rule text.

Two rules matter more than any others. First, **keys are unique**: a dictionary cannot hold two pairs with the same key, so adding a second value under an existing key either replaces the first or is an error depending on how you do it. Second, **a key that is not there is a mistake you must plan for**. Asking a dictionary for a missing key the wrong way stops your code with an error, and on a server the key often comes from something a player typed.

Behind the scenes a dictionary is a **hash table**. You do not need to know the details. What you need to know is the result: finding a key is fast even when the dictionary holds thousands of entries, whereas searching a list means checking items one by one.

In this lesson you will write a small plugin with a rules book (`/rule pvp`) and a join counter (`/visits`). Dictionaries live only in memory, so everything in them vanishes when the plugin reloads. Saving them to disk is covered later in [Reading and saving settings](Academy-L056-Reading-and-saving-settings).

## Compatibility and framework notes

This lesson targets both Oxide and Carbon. The example is an Oxide-style source plugin (block `namespace Oxide.Plugins`, one-line class declaration inheriting `RustPlugin`, no constructor). Carbon loads Oxide-style source plugins, so the file is expected to load on both. `Dictionary` is plain .NET and is identical on both.

The place you put the file differs: `oxide/plugins` on Oxide, `carbon/plugins` on Carbon. The grant command differs too: `oxide.grant` on Oxide, `c.grant` on Carbon.

> **Note:** Academy guidance, inferred rather than published by Oxide or Carbon: Rust plugins run on the .NET Framework 4.x library, so stick to the classic dictionary features shown here. The dictionary initialiser with square brackets (`["pvp"] = "..."`) is accepted by older C# versions and is used below, while the newest collection syntaxes are avoided.

> **Unverified:** Game members such as `BasePlayer` and `player.UserIDString` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

All code in this lesson is source-reviewed only: not compiled, not executed, not runtime-qualified.

## Step by step

1. Create a file named exactly `RuleBook.cs`. The class inside it is called `RuleBook`, and the file name must match it letter for letter.
2. Paste the complete example from the next section into the file and save it.
3. Copy the file into the plugin folder of your server (`oxide/plugins` for Oxide, `carbon/plugins` for Carbon). The commands for each system are shown below this list.
4. Watch the console for the load message with the name `RuleBook` and the version `1.0.0`.
5. Grant yourself the permission: on Oxide `oxide.grant user YourName rulebook.use`, on Carbon `c.grant user YourName rulebook.use`.
6. In game chat try `/rule`, `/rule pvp`, `/rule PVP`, `/rule nonsense`, and `/visits`.

On Windows (PowerShell):

```powershell
Copy-Item .\RuleBook.cs C:\rustserver\oxide\plugins\RuleBook.cs
```

On Ubuntu (bash):

```bash
cp ./RuleBook.cs /home/rust/server/oxide/plugins/RuleBook.cs
```

The folders `C:\rustserver` and `/home/rust/server` are only placeholders. Use your real server folder in their place. If you do not have a development server yet, [Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer) shows where the installer puts the plugin folder.

## Complete example

Oxide-style plugin, save as `RuleBook.cs`.

**RuleBook.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("RuleBook", "WildCat Studio", "1.0.0")]
    [Description("Teaches dictionaries with a rules lookup and a join counter.")]
    public class RuleBook : RustPlugin
    {
        private const string UsePermission = "rulebook.use";

        // Key: a short topic word. Value: the rule text.
        // OrdinalIgnoreCase means "PvP", "pvp" and "PVP" are the same key.
        private readonly Dictionary<string, string> rules =
            new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
            {
                ["pvp"] = "Fight fairly. No attacking players who are building or farming at spawn.",
                ["base"] = "Do not build on top of another player's roof or block their door.",
                ["chat"] = "Keep chat friendly. No spam and no insults."
            };

        // Key: player ID text. Value: how many times that player has connected.
        private readonly Dictionary<string, int> joinCounts = new Dictionary<string, int>();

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

            string id = player.UserIDString;
            int count;
            if (joinCounts.TryGetValue(id, out count))
            {
                joinCounts[id] = count + 1;
            }
            else
            {
                joinCounts[id] = 1;
            }
        }

        [ChatCommand("rule")]
        private void RuleCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (args.Length == 0)
            {
                // Loop over every pair and show only the keys.
                string topics = string.Join(", ", new List<string>(rules.Keys).ToArray());
                player.ChatMessage($"Rule topics: {topics}. Type /rule <topic>.");
                return;
            }

            string ruleText;
            if (rules.TryGetValue(args[0], out ruleText))
            {
                player.ChatMessage(ruleText);
            }
            else
            {
                player.ChatMessage("There is no rule with that topic. Type /rule to see the list.");
            }
        }

        [ChatCommand("visits")]
        private void VisitsCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            int count;
            if (joinCounts.TryGetValue(player.UserIDString, out count))
            {
                player.ChatMessage($"You have connected {count} time(s) since this plugin loaded.");
            }
            else
            {
                player.ChatMessage("No joins recorded for you yet.");
            }
        }
    }
}
```

## How the code works

**Two `using` lines.** `using System;` brings in `StringComparer`. `using System.Collections.Generic;` brings in `Dictionary<,>` and `List<>`.

**The rules dictionary.** `Dictionary<string, string>` says both the keys and the values are text. The block in braces after `new Dictionary<...>(...)` is a **collection initialiser**: it adds the starting pairs. Each line `["pvp"] = "..."` reads as "under the key pvp, store this text".

**The comparer.** `StringComparer.OrdinalIgnoreCase` inside the parentheses tells the dictionary to treat upper and lower case letters as the same. Without it, `/rule PVP` would not find the key `pvp`, because by default text comparison in a dictionary is case-sensitive. Players do not type exact capitals, so the friendly choice is to ignore them.

**The join counter.** `joinCounts` maps a player's ID text to a number. The ID is `player.UserIDString`, the same text Oxide's permission calls expect. `TryGetValue` is the key tool here. It does two jobs at once: it returns `true` or `false` for "was the key there?", and when the answer is true it fills in the variable after `out` with the value. An `out` parameter is a way for a method to hand a second result back through a variable you supply. When the key exists, the code stores `count + 1` back under the same key (`joinCounts[id] = ...` replaces the old value). When it does not exist, the same line creates the pair with the value 1. So the square-bracket assignment is both "update" and "add".

**`/rule` with no argument.** `rules.Keys` is a collection of just the keys. Copying it into a new `List<string>` lets `string.Join` turn it into "pvp, base, chat". Nothing guarantees the order in which the keys come out, so do not rely on it; a dictionary is for lookup, not for order.

**`/rule pvp`.** `TryGetValue(args[0], out ruleText)` reads the key the player typed. If it is missing the code shows a friendly message instead of crashing. Notice that the message does not repeat the player's text back; it prints a fixed sentence.

**`/visits`.** The same `TryGetValue` pattern looks up the caller's own ID.

Three other things you will meet often are not in the file, but you should know them:

*Fragment, not a complete file:*

```csharp
// Does the key exist? (true or false)
bool hasPvp = rules.ContainsKey("pvp");

// Remove a pair. Returns true if something was removed.
bool removed = rules.Remove("chat");

// Visit every pair. Each item has a Key and a Value.
foreach (KeyValuePair<string, int> pair in joinCounts)
{
    Puts($"{pair.Key} joined {pair.Value} time(s)");
}
```

Do not add or remove pairs inside a `foreach` over the same dictionary. C# stops with an error, just as with lists.

## Expected behavior

If the plugin loads you should see its name and version in the console. A player with the `rulebook.use` permission should see:

- `/rule`: a line listing the topics (pvp, base, chat, in some order).
- `/rule pvp` and `/rule PVP`: the same PvP rule text.
- `/rule nonsense`: the friendly "no rule with that topic" message, with no error in the console.
- `/visits`: "No joins recorded for you yet." if you were already online when the plugin loaded, and a count after you reconnect. The count restarts at zero whenever the plugin reloads because nothing is saved.

A player without the permission should only ever see the permission message.

## Common mistakes

- **Reading a missing key with the square brackets.** `rules["fishing"]` throws a `KeyNotFoundException` when the key is absent. Use `TryGetValue` or check `ContainsKey` first.
- **Adding the same key twice with `Add`.** `rules.Add("pvp", "...")` when `pvp` already exists throws an `ArgumentException`. Use `rules["pvp"] = "..."` to replace, or check `ContainsKey`.
- **A null key.** A dictionary key cannot be null. If a value could be missing, check it before using it as a key.
- **Case differences.** Without the comparer `/rule PVP` fails. Decide about case when you create the dictionary; changing it later is not possible.
- **Expecting order.** Do not assume pairs come out in the order you added them.
- **Forgetting `new`.** A field `Dictionary<string,int> counts;` that was never created throws a `NullReferenceException` on first use.
- **Wrong type in `TryGetValue`.** The variable after `out` must have the type of the value. A `Dictionary<string,int>` needs an `int`.
- **Using the player's display name as a key.** Names change and are not unique. Use the ID text instead.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Compiler cannot find `StringComparer` | `using System;` missing | Add it at the top |
| Compiler cannot find `Dictionary<,>` | `using System.Collections.Generic;` missing | Add it at the top |
| Console shows `KeyNotFoundException` | A square-bracket read of a missing key | Replace it with `TryGetValue` |
| `/rule PVP` says no rule | Dictionary created without `StringComparer.OrdinalIgnoreCase` | Add the comparer to the constructor call |
| Counts reset to zero | The plugin was reloaded, or the file was saved again | Expected: memory is cleared on reload; see the data lessons for saving |
| Class not loaded | File name differs from class name, or the class line was split over two lines | Rename the file to `RuleBook.cs` and keep `public class RuleBook : RustPlugin` on one line |

## Security considerations

The key in `/rule <topic>` is typed by the player, so it is untrusted input. The naive version looks innocent:

*Fragment, not a complete file:*

```csharp
[ChatCommand("rule")]
private void RuleCommand(BasePlayer player, string command, string[] args)
{
    player.ChatMessage(rules[args[0]]);
}
```

This is unsafe in two ways. `/rule` with no argument makes `args[0]` fail, and `/rule fishing` makes the dictionary throw `KeyNotFoundException`. Either one is an unhandled error that any player can trigger as often as they like, and repeated errors can bury real problems in the console. The safe version checks `args.Length`, uses `TryGetValue` and answers with a fixed message.

Two smaller points. First, the safe version does not echo the player's text back into chat. Repeating untrusted text invites very long strings and odd characters in everyone's chat, so prefer fixed messages. Second, a dictionary that gains one entry per player grows with the number of distinct players that ever connect. That is bounded for the in-memory counter here, but if you key by something a player can make up (for example a name they type), a person could create thousands of entries. Only add keys from trusted sources such as the connecting player's real ID, and cap the size if the key is not trusted.

## Performance considerations

- Looking up a key is fast and its cost barely grows with size. Searching a `List<string>` with `Contains` checks items one by one. If you do the same lookup in a hook that runs many times a second, use a dictionary (or another hash-based collection) to keep the main thread free.
- Hooks run on the main thread. Looping over every pair of a large dictionary inside a frequently called hook costs time on every call. Loop only when you must, and keep the work inside small.
- `TryGetValue` does one lookup. Writing `if (dict.ContainsKey(k)) { x = dict[k]; }` does two. For hot paths prefer `TryGetValue`.
- Copying `rules.Keys` into a new list allocates memory each time. That is fine for a command typed now and then; avoid it in code that runs every tick.
- Entries are never removed on their own. If you store per-player data, remove the player's entry when it is no longer needed, so the dictionary does not hold on to information for ever. See [Performance and memory management](Academy-L094-Performance-and-memory-management).

## Practice exercises

1. **Easy.** Add a fourth rule with the topic `raid` and your own text. Confirm that `/rule raid` finds it.
2. **Easy.** Change the "no rule" message so that it also lists the available topics, using the same code as the no-argument branch.
3. **Medium.** Add a `/topjoins` command that finds the largest count in `joinCounts` and reports it. Remember what to do when the dictionary is empty.
4. **Medium.** Create a `Dictionary<string, int>` called `kitPrices` that maps `starter` to 10 and `builder` to 25. Add a `/price <kit>` command that prints the price or a friendly message.
5. **Harder.** Add a `Dictionary<string, DateTime>` named `lastRuleRead` keyed by player ID. Refuse a repeated `/rule` from the same player within five seconds, and explain how this limits spam.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add one line inside the initialiser and mind the commas between lines:

*Fragment, not a complete file:*

```csharp
["chat"] = "Keep chat friendly. No spam and no insults.",
["raid"] = "Raiding is allowed only during the hours the server announces."
```

The last pair has no comma after it. A missing or extra comma is a common compiler error.

</details>


<details>
<summary>Solution 2</summary>

Move the topic listing into a small method and call it from both places:

*Fragment, not a complete file:*

```csharp
private string TopicList()
{
    return string.Join(", ", new List<string>(rules.Keys).ToArray());
}
```

Then the failure message becomes `$"No such topic. Topics: {TopicList()}."`.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
int best = 0;
foreach (KeyValuePair<string, int> pair in joinCounts)
{
    if (pair.Value > best)
    {
        best = pair.Value;
    }
}
player.ChatMessage(joinCounts.Count == 0 ? "No data yet." : $"Highest join count: {best}");
```

Starting `best` at 0 works because a stored count is never below 1. The `Count == 0` check handles the empty case.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
private readonly Dictionary<string, int> kitPrices = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase)
{
    ["starter"] = 10,
    ["builder"] = 25
};
```

In the command: check `args.Length`, call `kitPrices.TryGetValue(args[0], out price)`, and print either `price` or a fixed "unknown kit" message.

</details>


<details>
<summary>Solution 5</summary>

Read `lastRuleRead.TryGetValue(id, out last)`. If it exists and `DateTime.UtcNow - last` is less than five seconds (compare `TotalSeconds < 5`), reply "Please wait" and return. Otherwise set `lastRuleRead[id] = DateTime.UtcNow` and continue. This limits spam because a player cannot make the plugin do repeated work or send repeated chat lines faster than once every five seconds. Remember to remove entries when players leave if you want to avoid keeping old data.

</details>


## Knowledge check

**Question:** Which call reads a value from a dictionary without risking a `KeyNotFoundException`?

- `rules[key]`
- `rules.TryGetValue(key, out value)`
- `rules.Add(key, value)`
- `rules.Keys`

<details>
<summary>Show the answer</summary>

**Answer:** `rules.TryGetValue(key, out value)`

`TryGetValue` returns false for a missing key instead of throwing.

</details>


**Question:** What happens if you call `Add` with a key that already exists?

- The old value is replaced silently
- The new pair is stored beside the old one
- An `ArgumentException` is thrown
- Nothing happens

<details>
<summary>Show the answer</summary>

**Answer:** An `ArgumentException` is thrown

Keys are unique. To replace a value use `dict[key] = value`.

</details>


**Question:** Why was `StringComparer.OrdinalIgnoreCase` used for the rules dictionary?

- So `/rule PVP` and `/rule pvp` find the same entry
- To make the lookup slower on purpose
- To allow duplicate keys
- To sort the keys alphabetically

<details>
<summary>Show the answer</summary>

**Answer:** So `/rule PVP` and `/rule pvp` find the same entry

Dictionary keys of type string are case-sensitive unless you choose a comparer that ignores case.

</details>


**Question:** Which is the better key for per-player data?

- The player's display name
- The player's ID text
- The time they joined
- A random number

<details>
<summary>Show the answer</summary>

**Answer:** The player's ID text

Names can change and can match another player; the ID identifies one account.

</details>


## Further reading

- [Dictionary<TKey,TValue> class (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/api/system.collections.generic.dictionary-2): every member, with notes on null keys and missing keys.
- [Method parameters: ref, out, in, params (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/keywords/method-parameters): how the `out` in `TryGetValue` works.
- [Iteration statements (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/statements/iteration-statements): `foreach` over any collection.
- [Oxide permissions guide](https://docs.oxidemod.com/guides/developers/permissions): the permission calls used in the example.
- [Oxide data storage guide](https://docs.oxidemod.com/guides/developers/data-storage): how to save a dictionary to a data file so it survives a reload.


---

← [L013 Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections) | [L015 Methods, parameters and return values](Academy-L015-Methods-parameters-and-return-values) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
