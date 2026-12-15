[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L101 Enums, constants and static members

| | |
| --- | --- |
| Module | 2 · C# fundamentals |
| Level | Beginner |
| Time | About 30 minutes |
| Framework | General |

**What you will learn**

- Declare an enum and convert between an enum, its number and its text name
- Choose between const, static readonly and readonly for fixed values
- Explain what static means and when a static method is the right tool
- Parse text into an enum with Enum.TryParse and reject undefined values
- Clear static data in Unload so a reloaded plugin starts clean

**Before you start**

- [L008 Variables and data types](Academy-L008-Variables-and-data-types)
- [L011 Boolean logic and conditionals](Academy-L011-Boolean-logic-and-conditionals)
- [L012 Loops](Academy-L012-Loops)
- [L013 Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections)


## In plain English

Plugins are full of **fixed choices** and **fixed numbers**. A player's rank is one of a few options. A kit has a maximum stack. A command has a cooldown. If you write the options as loose text or loose numbers scattered through the code, two things go wrong: you will mistype one (`"vetran"`), and nobody can tell what a bare `3` means a month later. Programmers call an unexplained number in code a **magic number**. C# gives you tools to name them.

**Enum (short for enumeration).** An enum is a type with a short list of named values. Where a `string` can hold any text and an `int` can hold any number, a `Rank` enum can hold only the ranks you listed.

*Fragment, not a complete file:*

```csharp
private enum Rank
{
    Guest,
    Member,
    Veteran,
    Moderator
}
```

Behind the scenes each name is a whole number, counted from 0 unless you say otherwise: `Guest` is 0, `Member` is 1, `Veteran` is 2 and `Moderator` is 3. You use them as `Rank.Veteran`. The compiler now catches `Rank.Vetran` as a typing mistake, and your editor offers the list as you type.

**Constant (`const`).** A constant is a named value that never changes and is fixed when the code is compiled: `private const int MaxStack = 1000;`. A constant must be given its value on the same line and can only be a simple value such as a number, text or `true`/`false`.

**Static.** Normally, each object made from a class has its own copy of the class's fields. A **static** member belongs to the class itself, not to any one object, so there is only one copy shared by everybody. A **static method** is a method you can call without an object, and it cannot use the plugin's ordinary (instance) fields. Utility calculations such as "turn a rank into a description" are natural static methods.

**Readonly.** The `readonly` word marks a field that can be set once, when the object is created (or in a field's declaration), and never changed afterwards. Unlike `const`, a `readonly` field can hold something worked out when the plugin starts, such as an array or an object. `static readonly` combines both words: one shared, set-once value, which is the usual way to store a fixed list.

You will use all four in almost every serious plugin: an enum for states and ranks, constants for limits, `static readonly` for fixed lists and lookup text, and a static helper or two.

## Compatibility and framework notes

These are plain C# features, so they are the same on Oxide and Carbon. The example is an Oxide-style plugin (`namespace Oxide.Plugins`, `RustPlugin`, folder `oxide/plugins`, or `carbon/plugins` on Carbon).

Two framework-related points.

- **Clean up static data in `Unload`.** The uMod approval guide (the checklist that reviewers use for plugins submitted to the uMod directory) includes "null static references in `Unload`". The reason is that a static field can keep objects alive after the plugin has been unloaded and reloaded, which wastes memory and can leave stale data. The `Unload()` hook is called when the plugin is unloaded. The example sets its static reference to `null` there.
- **Do not store game objects in statics.** Static references to players or entities (`BasePlayer`, `BaseEntity`) are especially risky because those objects are destroyed and recreated by the game, so a static can point to something that no longer exists.

Conservative C# for this topic: classic `enum`, `const`, `static` and `readonly` are all available on every C# version. Avoid newer extras: `enum` helpers that need newer libraries (the generic `Enum.GetValues<T>()` and `Enum.Parse<T>` came with later .NET versions, not the .NET Framework family), static abstract members (C# 11), `required` members (C# 11) and static local functions (C# 8) and static lambdas (C# 9). Use `Enum.GetValues(typeof(Rank))` and `Enum.TryParse` as in the example, whose generic form is old enough for .NET Framework. This is Academy guidance (inferred), not a rule from Oxide or Carbon; confirm in your IDE.

> **Unverified:** Game members such as `player.displayName` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

#### 1. Create the file

Create `EnumTour.cs`. The file name must equal the class name, capital letters included. Paste the code from Complete example and save.

#### 2. Copy it to the plugin folder

On Windows (PowerShell):

```powershell
Copy-Item .\EnumTour.cs C:\rustserver\oxide\plugins\
```

On Ubuntu (bash):

```bash
cp EnumTour.cs ~/rustserver/oxide/plugins/
```

Use your own server folder, and `carbon/plugins` on Carbon.

#### 3. Read the console

On load you should see each rank listed with its number, and a line showing a conversion from a number to a name.

#### 4. Try the commands

- `/rank veteran` describes the Veteran rank. Capitals do not matter.
- `/rank 2` also describes Veteran, because the text was a number that matches.
- `/rank 99` and `/rank banana` are rejected.
- `/rank` with no argument lists the valid ranks.
- `/ranklast` shows the last rank text anyone asked about, which is kept in a static field.

#### 5. Reload and watch the static field reset

Edit the file (add a space) and save. The plugin reloads. Run `/ranklast` again: the remembered text should be gone, because `Unload` cleared it and the new plugin started clean.

## Complete example

**EnumTour.cs** (complete file)

```csharp
using System;

namespace Oxide.Plugins
{
    [Info("Enum Tour", "Your Name", "1.0.0")]
    [Description("Shows enums, const, static and readonly with player ranks")]
    public class EnumTour : RustPlugin
    {
        // An enum: a fixed list of named choices (each name is a number underneath).
        private enum Rank
        {
            Guest,       // 0
            Member,      // 1
            Veteran,     // 2
            Moderator    // 3
        }

        // Constants: fixed when the code is compiled.
        private const int MaxInputLength = 16;
        private const string ChatPrefix = "[Ranks] ";

        // static readonly: one shared value, set once when the plugin loads.
        private static readonly string[] Descriptions = new string[]
        {
            "Can chat and walk around.",
            "Can use the basic kit.",
            "Can use the veteran kit.",
            "Can help other players."
        };

        // A static field that changes. It must be cleared in Unload.
        private static string lastQuery;

        private void OnServerInitialized()
        {
            foreach (Rank rank in Enum.GetValues(typeof(Rank)))
            {
                Puts("EnumTour: " + rank + " = " + (int)rank);
            }

            Rank fromNumber = (Rank)2;
            Puts("EnumTour: number 2 is " + fromNumber);
        }

        private void Unload()
        {
            // Release static references so a reload starts clean.
            lastQuery = null;
        }

        // A static method: it uses no instance data, so it needs no plugin object.
        private static string Describe(Rank rank)
        {
            int index = (int)rank;
            if (index < 0 || index >= Descriptions.Length)
            {
                return "No description.";
            }
            return Descriptions[index];
        }

        [ChatCommand("rank")]
        private void RankCommand(BasePlayer player, string command, string[] args)
        {
            if (args.Length == 0)
            {
                player.ChatMessage(ChatPrefix + "Usage: /rank <guest|member|veteran|moderator>");
                return;
            }

            string text = args[0].Trim();
            if (text.Length == 0 || text.Length > MaxInputLength)
            {
                player.ChatMessage(ChatPrefix + "Please type a rank name.");
                return;
            }

            Rank rank;
            bool parsed = Enum.TryParse(text, true, out rank);

            // TryParse also accepts numbers such as "99" that are not real ranks.
            if (!parsed || !Enum.IsDefined(typeof(Rank), rank))
            {
                player.ChatMessage(ChatPrefix + "Unknown rank.");
                return;
            }

            lastQuery = rank.ToString();
            player.ChatMessage(ChatPrefix + rank + ": " + Describe(rank));
        }

        [ChatCommand("ranklast")]
        private void RankLastCommand(BasePlayer player, string command, string[] args)
        {
            string shown = lastQuery == null ? "nothing yet" : lastQuery;
            player.ChatMessage(ChatPrefix + "Last rank asked about: " + shown);
        }
    }
}
```

## How the code works

**The nested enum.** The `enum Rank` is declared **inside** the plugin class, so it is called a nested type, and it is `private` because only this plugin needs it. An enum is declared with the word `enum`, a name, and a list of names separated by commas. The comments show the hidden numbers. You can set them yourself (`Guest = 0, Member = 10`), which is wise when the numbers are saved in a file, because reordering the list would otherwise change what each number means.

**Constants.** `MaxInputLength` and `ChatPrefix` are `const`. Because the value is fixed at compile time, the compiler may copy the value into every place it is used. That is efficient, but it means a `const` is only suitable for values that truly never change. If a limit might need adjusting by a server owner, it belongs in the configuration file, covered in the configuration lessons, not in a `const`.

**`static readonly` array.** `Descriptions` is an array of texts. Arrays cannot be `const`, so we use `static readonly`: one shared array, assigned once. Note that `readonly` stops you from assigning a different array, but it does **not** stop code from changing items inside the array (`Descriptions[0] = "x"`), so treat it as fixed by discipline.

**A changing static field.** `lastQuery` is `static` but not `readonly`, so it can change. It starts as `null`, meaning "no value". It holds the last rank looked up, by anyone, which shows that a static is shared: every player's command sees the same one.

**`OnServerInitialized` and `Enum.GetValues`.** `Enum.GetValues(typeof(Rank))` returns all the values of the enum so `foreach` can loop over them (the `typeof(Rank)` part asks C# for the description of the `Rank` type itself). Printing an enum value shows its name, and `(int)rank` casts it to its number. `(Rank)2` casts a number the other way, giving `Veteran`.

**`Unload`.** The hook `Unload()` is called when the plugin is unloaded or reloaded. Setting `lastQuery = null` releases what the static field referenced. Here the cost is trivial, but the habit matters when the static holds a large list or a dictionary of player data.

**The static method.** `Describe(Rank rank)` takes an enum and returns text. It is `static` because it uses no plugin fields except other statics. It checks that the index is inside the array before reading it; an enum can be cast from any number, so `(Rank)99` is allowed by the compiler and must be handled.

**Parsing safely.** `Enum.TryParse(text, true, out rank)` tries to convert text to a `Rank`. The `true` means ignore capitals. It returns `true` or `false`, and fills `rank` through `out`. There is a subtle trap here: for numbers, `TryParse` succeeds even when no enum member has that number. `Enum.TryParse("99", ...)` returns `true` with `rank` equal to `99`, which is not any named rank. That is why the command also calls `Enum.IsDefined(typeof(Rank), rank)`, which confirms the value is one of the declared names. Input of `2` is accepted and becomes `Veteran`; input of `99` is rejected.

**The conditional operator again.** `lastQuery == null ? "nothing yet" : lastQuery` chooses between two texts based on a comparison, as shown in the earlier lesson on conditionals.

## Expected behavior

If the plugin loads, you should see:

- Four console lines at load: `Guest = 0`, `Member = 1`, `Veteran = 2`, `Moderator = 3`, followed by `number 2 is Veteran`.
- `/rank veteran`, `/rank VETERAN` and `/rank 2` each reply `[Ranks] Veteran: Can use the veteran kit.`
- `/rank 99` and `/rank banana` reply `[Ranks] Unknown rank.` with no error in the console.
- `/rank` alone shows the usage line, and a very long argument is rejected.
- `/ranklast` shows the last accepted rank, or `nothing yet` after a reload.

## Common mistakes

| Mistake | Symptom | Fix |
| --- | --- | --- |
| `Rank.vetran` | Compile error: no definition for `vetran` | The compiler is protecting you; fix the spelling and capitals. |
| Trusting `Enum.TryParse` alone | `(Rank)99` slips through as a valid value | Also call `Enum.IsDefined`. |
| Reordering enum members that are saved as numbers | Old data now means different ranks | Give explicit numbers (`Guest = 0`) and only ever add new members at the end. |
| `const` for an array or object | Compile error: a const must be a compile-time value | Use `static readonly`. |
| Using `const` for a value an administrator may want to change | The server owner must edit the source code | Put it in the configuration file. |
| Calling an ordinary (instance) method from a static method | Compile error: an object reference is required | Make the called method static too, or pass data as parameters. |
| Reading a static field that was never set | `NullReferenceException` | Compare with `null` first, or give it a starting value. |
| Forgetting to clear statics in `Unload` | Old data or memory lingers after a reload | Set references to `null` or clear collections in `Unload`. |
| Storing a `BasePlayer` in a static field | Errors later, because the object was destroyed | Store the Steam ID text instead and look the player up when needed. |
| Declaring the enum after the code that uses it | Usually fine, but confusing | Put types at the top of the class so readers meet them first. |

## Troubleshooting

**"An object reference is required for the non-static field, method or property".** A static method is using something that belongs to an instance. Either remove `static` from the method, or pass the needed values in as parameters. Instance fields and the plugin's own helper fields such as `permission` and `timer` are unavailable inside static methods.

**`/rank 2` is accepted but you expected it to be rejected.** That is the designed behaviour: a number that matches a defined member is allowed. If you want names only, check that the first character of the text is a letter before calling `TryParse`.

**`Enum.GetValues` does not compile with a generic argument.** The generic form `Enum.GetValues<Rank>()` belongs to newer .NET versions. Use the older form with `typeof(Rank)`, as in the example.

**The compiler reports "Cannot convert type" when casting.** An enum casts to and from its numeric type (`int`) explicitly. Add the cast: `(Rank)index` or `(int)rank`.

**Static data survives a reload when you expected it to reset.** A static field is cleared only if your plugin clears it. Depending on how the framework unloads the plugin's assembly, old data may not vanish by itself. That is why `Unload` should reset statics explicitly rather than relying on it.

**The value of a `const` seems not to change after you edit it.** Make sure the plugin actually reloaded. Check the console for the reload line; a compile error leaves the old version running.

## Security considerations

Enums and constants help security because they shrink the set of values your code has to handle. Parsing a player's text into an enum is where care is needed.

**Naive version:**

*Fragment, not a complete file:*

```csharp
// Unsafe: converts any number into a Rank and trusts it.
Rank rank = (Rank)int.Parse(args[0]);
GrantPermissionsFor(rank);
```

**Why it is unsafe.**

- `int.Parse` throws on bad text.
- A cast from `int` to an enum **never checks** that the number is a defined member. A player who types `99` gets a `Rank` with value 99. A `switch` with no `default`, or an `if` chain that assumes "not Guest means privileged", may then treat it as a high rank. A value outside the list falling into the wrong branch is a classic privilege-escalation bug.
- Even `Enum.TryParse` accepts undefined numbers, as shown above, and also accepts comma-separated names such as `"Guest, Moderator"`, which for an enum not designed as flags combines the numbers into a value that may match no single rank, or a different rank than either name.

**Safer version:** the `RankCommand` in the example: cap the input length, use `Enum.TryParse`, then confirm with `Enum.IsDefined`, and give every `switch` over an enum a `default` branch that **denies**.

More rules:

- **Never decide access from an enum the player supplied.** A rank typed in chat is a request, not a fact. Take the real rank from your own stored data or from a permission check.
- **Keep secrets out of constants.** A `const` string holding a webhook URL or API key is visible to anyone who has the source file, and the compiled value can be read from the plugin too. Use the configuration file with care, as covered later, and never log it.
- **Static shared state and players.** A static dictionary keyed by Steam ID is shared by everyone. A bug that writes to the wrong key leaks one player's state to another; always derive the key from the calling player, not from command text.
- **Guard shared mutable statics.** Hooks, commands, timers and web-request callbacks all run on the main thread, so two of them never change a static at the same instant. The risk is order instead: a timer callback may change a static between two commands, so a value you read earlier may be out of date by the next command. Keep changes small, and read the value again when you need it.

## Performance considerations

- Enums are integers underneath, so comparing and switching on them is as cheap as comparing numbers, and cheaper than comparing strings. Use an enum rather than text for state that is checked often, for example in a hook that runs every tick.
- `ToString()` on an enum and `Enum.TryParse` use reflection (the runtime looking up names), so they are slower than integer comparison. Parse once, at the edge, when the player's text arrives, and keep the enum value after that. Avoid calling `rank.ToString()` in hot paths.
- `Enum.GetValues(typeof(Rank))` allocates a new array each call. Call it once and store the result in a `static readonly` field if you need it often.
- A `static readonly` array or lookup built once avoids rebuilding the same fixed data on every command call.
- Constants cost nothing at run time: the compiler substitutes the value.
- Static fields that only grow, such as a static list of every command ever used, are a **memory leak**: memory the plugin never gives back until it unloads. Cap the size or store a limited history.

## Practice exercises

1. **Add a rank.** Add `Donator` to the end of the enum and a matching line in `Descriptions`. Run `/rank donator`. Explain why adding it at the end is safer than the middle. (Easy)

2. **Name your numbers.** Create `private const int KitCooldownSeconds = 300;` and print it in `OnServerInitialized` as minutes (divide by 60). Explain in a comment why this belongs in a const, or why later it should move to configuration. (Easy)

3. **Switch on the enum.** Write a static method `CanUseKit(Rank rank)` returning `bool` with a `switch`: Member, Veteran and Moderator return `true`; Guest returns `false`; a `default` returns `false`. Call it from `/rank`. (Medium)

4. **Explicit numbers.** Give each rank an explicit number (`Guest = 0, Member = 10, Veteran = 20, Moderator = 30`). Update `Describe` so it no longer depends on array position, using a `switch` instead. (Medium)

5. **Reject undefined input.** Write a command `/setrank <rank>` that only accepts rank names (not numbers) by checking that the first character is a letter, then using `TryParse` and `IsDefined`. It should only print what it would set, not change anything. (Harder)

## Exercise solutions

<details>
<summary>Solution 1</summary>

*Fragment, not a complete file:*

```csharp
private enum Rank
{
    Guest,
    Member,
    Veteran,
    Moderator,
    Donator
}
```

Add `"Supports the server."` as a fifth item of `Descriptions`. Adding at the end keeps every existing number the same (`Moderator` stays 3). Inserting in the middle would renumber later members, which breaks any number already saved in a file.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
private const int KitCooldownSeconds = 300;

// in OnServerInitialized:
Puts("EnumTour: kit cooldown is " + (KitCooldownSeconds / 60) + " minutes");
```

A const is right while the value is part of the design and the same for every server. When different server owners will want different numbers, move it into the configuration file.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
private static bool CanUseKit(Rank rank)
{
    switch (rank)
    {
        case Rank.Member:
        case Rank.Veteran:
        case Rank.Moderator:
            return true;
        case Rank.Guest:
            return false;
        default:
            return false;   // deny anything unexpected
    }
}
```

Call it with `bool allowed = CanUseKit(rank);` and add the result to the chat message. The `default` makes any future or undefined value fail closed.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
private enum Rank
{
    Guest = 0,
    Member = 10,
    Veteran = 20,
    Moderator = 30
}

private static string Describe(Rank rank)
{
    switch (rank)
    {
        case Rank.Guest: return "Can chat and walk around.";
        case Rank.Member: return "Can use the basic kit.";
        case Rank.Veteran: return "Can use the veteran kit.";
        case Rank.Moderator: return "Can help other players.";
        default: return "No description.";
    }
}
```

With explicit numbers, `Enum.IsDefined` still rejects `99` and also `5`, which sits between members.

</details>


<details>
<summary>Solution 5</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("setrank")]
private void SetRankCommand(BasePlayer player, string command, string[] args)
{
    if (args.Length == 0 || args[0].Length == 0 || args[0].Length > MaxInputLength || !char.IsLetter(args[0][0]))
    {
        player.ChatMessage(ChatPrefix + "Usage: /setrank <rank name>");
        return;
    }

    Rank rank;
    if (!Enum.TryParse(args[0], true, out rank) || !Enum.IsDefined(typeof(Rank), rank))
    {
        player.ChatMessage(ChatPrefix + "Unknown rank.");
        return;
    }

    player.ChatMessage(ChatPrefix + "Would set rank to " + rank);
}
```

`args[0][0]` is the first character of the first argument; the earlier length check makes sure it exists. A real command like this would also check a permission first.

</details>


## Knowledge check

**Question:** Why use `Rank.Veteran` instead of the text `"veteran"`?

- Text cannot be compared
- A typo in an enum name is a compile error, but a typo in text silently never matches
- Enums are always faster to type
- Text values cannot be used in `switch`

<details>
<summary>Show the answer</summary>

**Answer:** A typo in an enum name is a compile error, but a typo in text silently never matches

The compiler checks enum names, so mistakes are found before the plugin runs.

</details>


**Question:** What does `Enum.TryParse("99", out rank)` do for an enum that has no member with value 99?

- Returns false
- Throws an exception
- Returns true and gives a value that is not a named member, so you should also call `Enum.IsDefined`
- Returns the first member

<details>
<summary>Show the answer</summary>

**Answer:** Returns true and gives a value that is not a named member, so you should also call `Enum.IsDefined`

Numeric text parses successfully into any underlying number, whether or not a member has that number.

</details>


**Question:** What does the word `static` on a field mean?

- The field cannot ever change
- There is a single copy shared by the whole class instead of one per object
- The field is stored in the configuration file
- The field is visible to other plugins

<details>
<summary>Show the answer</summary>

**Answer:** There is a single copy shared by the whole class instead of one per object

Static members belong to the class. `readonly` or `const` is what limits changing.

</details>


**Question:** Which declaration is correct for a fixed array of texts?

- `private const string[] Names = new string[] { "a" };`
- `private static readonly string[] Names = new string[] { "a" };`
- `private enum string[] Names;`
- `private static const string[] Names = { "a" };`

<details>
<summary>Show the answer</summary>

**Answer:** `private static readonly string[] Names = new string[] { "a" };`

Arrays are not compile-time constants, so they use `static readonly`.

</details>


**Question:** According to the uMod approval guide, what should a plugin do with static references in `Unload`?

- Copy them to a data file
- Set them to null so they do not linger after the plugin is unloaded
- Make them `const`
- Nothing, as the game clears them

<details>
<summary>Show the answer</summary>

**Answer:** Set them to null so they do not linger after the plugin is unloaded

Releasing static references avoids stale data and memory that stays alive after a reload.

</details>


## Further reading

- [C# keywords index](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/keywords/): reference entries for `static`, `const`, `readonly` and `enum`.
- [Built-in types](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/builtin-types/built-in-types): the number types that sit underneath an enum.
- [Selection statements: if and switch](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/statements/selection-statements): switch rules when you branch on an enum.
- [uMod approval guide](https://umod.org/guides/development/approval-guide): the review checklist that includes nulling static references in `Unload`.
- [Oxide: Plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle): where `Init`, `OnServerInitialized` and `Unload` sit in a plugin's life.
- [C# version history](https://learn.microsoft.com/en-us/dotnet/csharp/whats-new/csharp-version-history): shows which static and enum-related features are too new for this course.

Next: [Lambdas, delegates and LINQ basics](Academy-L102-Lambdas-delegates-and-LINQ-basics).


---

← [L018 Attributes, namespaces and access modifiers](Academy-L018-Attributes-namespaces-and-access-modifiers) | [L102 Lambdas, delegates and LINQ basics](Academy-L102-Lambdas-delegates-and-LINQ-basics) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
