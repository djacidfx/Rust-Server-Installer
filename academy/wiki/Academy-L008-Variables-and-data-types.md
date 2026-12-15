[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L008 Variables and data types

| | |
| --- | --- |
| Module | 2 · C# fundamentals |
| Level | Beginner |
| Time | About 35 minutes |
| Framework | General |

**What you will learn**

- Declare variables and fields with the right data type
- Choose between int, long, float, double, bool, char and string
- Convert text typed by a player into a number with TryParse instead of Parse
- Explain scope, constants and default values
- Avoid the common beginner traps of integer overflow and lost decimals

**Before you start**

- [L007 C# syntax](Academy-L007-C-syntax)


## In plain English

A **variable** is a named box that holds one value while your plugin runs. Think of the label on a storage crate in your base: the label says what the crate is for, and the contents can change. In C# a variable has three things: a **type**, a **name** and a **value**.

*Fragment, not a complete file:*

```csharp
int stackSize = 1000;
```

This line says: make a box that can only hold a whole number (`int`), call it `stackSize`, and put `1000` in it. The `=` sign here does not mean "equals" in the mathematical sense. It means "store the value on the right in the box on the left". It is called the **assignment operator**.

The **type** matters because C# is a **statically typed** language: every variable has a type fixed when you write the code, and the compiler refuses to mix them up silently. If you try to store the word "hello" in an `int` box the compiler stops you. That is annoying for ten minutes and then a gift, because a whole class of mistakes is caught before a player ever sees them.

These are the types you will use all the time. Microsoft calls the keywords below **built-in types**; each is a short name for a longer .NET type, so `int` and `System.Int32` are the same thing.

| Type | Holds | Rust example |
| --- | --- | --- |
| `int` | Whole numbers from about -2.1 billion to 2.1 billion | a stack size, a player count |
| `long` | Larger whole numbers | a Unix timestamp in seconds |
| `ulong` | Whole numbers from 0 up to about 18 quintillion | a player's Steam ID, which is a 17-digit number |
| `float` | Decimal numbers, about 7 digits of precision | a player's health, a position coordinate |
| `double` | Decimal numbers, about 15 digits of precision | a calculation where small errors matter |
| `bool` | `true` or `false` | "is the player connected?" |
| `char` | One character, in single quotes: `'A'` | a command prefix such as `'/'` |
| `string` | Text, in double quotes: `"hello"` | a player's name, a chat message |

Two more words you need. A **literal** is a value written directly in code, such as `1000`, `0.5f` or `"hello"`. A **field** is a variable declared inside a class but outside any method, so it lives as long as the plugin is loaded; a **local variable** is declared inside a method and disappears when the method ends.

By the end of this lesson you will store a player's name, health and a setting in variables, show them in chat and read a number that a player types, without crashing the plugin when they type nonsense.

The example also uses three small pieces of grammar that [Boolean logic and conditionals](Academy-L011-Boolean-logic-and-conditionals) teaches properly. Here is all you need for now. An `if (question) { ... }` runs the lines in its braces only when the question is true. A `!` in front of a true-or-false value flips it, so `if (!ok)` means "if this is not ok". The line `return;` leaves the current method at once, so the lines below it do not run.

## Compatibility and framework notes

Variables and types are part of the C# language, so everything here is the same on Oxide and Carbon. The example is an Oxide-style plugin (`namespace Oxide.Plugins`, `RustPlugin`, folder `oxide/plugins`) and is expected to load on Carbon too (`carbon/plugins`). The Carbon-only `CarbonPlugin` style is not used.

Everything below works on the conservative C# level this course teaches. Avoid these newer forms in plugins: nullable annotations (`string?`), `??=`, target-typed `new()` (writing just `new()` and letting the compiler infer the type), and tuples as variables, because they depend on a newer compiler or on library types the Rust server runtime may not supply. This is Academy guidance (inferred), not a rule published by Oxide or Carbon. The `var` keyword (let the compiler infer the type) dates from C# 3 and is safe; this lesson uses it sparingly because explicit types teach better.

Notes for Rust specifically. Rust's decimal values such as health are `float`. A player's Steam ID is exposed both as a number (`player.userID`, a `ulong`) and as text (`player.UserIDString`). The Oxide permission and data APIs take the text form, so prefer `UserIDString` unless you need arithmetic.

> **Unverified:** Game members such as `player.health`, `player.displayName` and `player.userID` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

#### 1. Create the file

Create a file named `VariableTour.cs`. The file name must match the class name exactly, capital letters included. Paste the code from Complete example into it and save.

#### 2. Copy it to the plugin folder

On Windows (PowerShell):

```powershell
Copy-Item .\VariableTour.cs C:\rustserver\oxide\plugins\
```

On Ubuntu (bash):

```bash
cp VariableTour.cs ~/rustserver/oxide/plugins/
```

Replace the server folder with your own, and use `carbon/plugins` instead of `oxide/plugins` on Carbon. The server compiles the file by itself when it appears. This step needs a server with Oxide or Carbon installed; [lesson L019](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer) builds one. Until then you can still read the code and the explanations.

#### 3. Read the start-up lines

Look at the console for the three lines the plugin prints when it starts. Each line shows one variable's value.

#### 4. Try the commands

Join the server and type `/stats` in chat. You should receive your name, health and a use counter. Then type `/percent 75`, `/percent abc`, `/percent 5000` and `/percent` with no number. Compare the four replies with the code in the next sections. This is the most important step of the lesson: it shows what happens when a player types something you did not plan for.

#### 5. Change a variable

Change the text of `serverLabel`, save, and watch the plugin reload. The `/stats` reply now shows the new label.

## Complete example

**VariableTour.cs** (complete file)

```csharp
using System;

namespace Oxide.Plugins
{
    [Info("Variable Tour", "Your Name", "1.0.0")]
    [Description("Shows variables and data types with player stats")]
    public class VariableTour : RustPlugin
    {
        // Constants never change while the plugin runs.
        private const int MinPercent = 0;
        private const int MaxPercent = 100;

        // Fields live as long as the plugin is loaded.
        private string serverLabel = "Dev Server";
        private int statsUses = 0;

        private void OnServerInitialized()
        {
            int stackSize = 1000;
            float healthFraction = 0.5f;
            bool debugEnabled = true;

            Puts("VariableTour: label = " + serverLabel);
            Puts("VariableTour: stackSize = " + stackSize + ", half health = " + (100f * healthFraction));
            Puts("VariableTour: debug = " + debugEnabled);
        }

        [ChatCommand("stats")]
        private void StatsCommand(BasePlayer player, string command, string[] args)
        {
            statsUses = statsUses + 1;

            string name = player.displayName;
            float health = player.health;
            int wholeHealth = (int)Math.Round(health);
            bool isHurt = health < 100f;

            player.ChatMessage(serverLabel + ": " + name + ", health " + wholeHealth + ", hurt: " + isHurt);
            player.ChatMessage("/stats has been used " + statsUses + " time(s) since the plugin loaded.");
        }

        [ChatCommand("percent")]
        private void PercentCommand(BasePlayer player, string command, string[] args)
        {
            // Step 1: did the player type anything at all?
            if (args.Length == 0)
            {
                player.ChatMessage("Usage: /percent <number from 0 to 100>");
                return;
            }

            // Step 2: is it really a whole number? TryParse never throws.
            int percent;
            if (!int.TryParse(args[0], out percent))
            {
                player.ChatMessage("'" + args[0] + "' is not a whole number.");
                return;
            }

            // Step 3: keep it inside the range we allow.
            if (percent < MinPercent)
            {
                percent = MinPercent;
            }
            if (percent > MaxPercent)
            {
                percent = MaxPercent;
            }

            float fraction = percent / 100f;
            player.ChatMessage("Using " + percent + "% (as a fraction: " + fraction + ")");
        }
    }
}
```

## How the code works

**`using System;`.** A `using` line imports a namespace, so you can write `Math` instead of `System.Math`. The plugin needs it for `Math.Round`.

**Constants.** `private const int MinPercent = 0;` declares a **constant**: a named value that can never change. `const` values are fixed when the code is compiled, so the line must give the value immediately. The constant is named in PascalCase (every word capitalised) by convention. Constants stop you writing the mysterious number `100` in five places and then missing one when the limit changes.

**Fields.** `serverLabel` and `statsUses` are declared inside the class but outside any method, so they are fields. They keep their values between commands. `statsUses` goes up each time `/stats` is used, and returns to 0 when the plugin reloads, because reloading creates the plugin afresh. If you want a value to survive reloads you must save it to a file, which is the subject of the data-file lessons. The word `private` means only this class may use the field. Fields are named in camelCase here (first word lower case) as a style choice.

**Local variables.** In `OnServerInitialized`, `stackSize`, `healthFraction` and `debugEnabled` exist only between the braces of that method. This is **scope**: a variable can be used only inside the block where it is declared. Using `stackSize` in another method would be a compile error, which is helpful because it stops different methods from tangling their data together.

**The `f` after `0.5`.** A number with a decimal point is a `double` by default. Writing `0.5f` marks it as a `float`. Without the `f`, `float healthFraction = 0.5;` fails to compile, because squeezing a `double` into a `float` can lose detail and C# insists you say so.

**Joining text and numbers.** In `Puts("... " + stackSize + ...)`, the `+` joins text with a number by converting the number to text. This works, but it is hard to read. [Strings and interpolation](Academy-L009-Strings-and-interpolation) shows a cleaner way.

**Casting.** `(int)Math.Round(health)` does two things. `Math.Round(health)` rounds a decimal to the nearest whole number, but still returns a decimal type. The `(int)` in front is a **cast**, an explicit instruction to convert, which here drops the (already zero) decimal part. A cast from decimal to whole truncates: `(int)7.9f` is `7`, not `8`. That is why we round first.

**Comparison gives a `bool`.** `bool isHurt = health < 100f;` stores the answer to a yes/no question. The `<` operator and its relatives are covered in [Mathematical and comparison operators](Academy-L010-Mathematical-and-comparison-operators).

**Parsing input safely.** In `PercentCommand`, `args` is the list of words the player typed after the command. `args.Length` is how many words there are. If it is 0 we must not read `args[0]`, because that item does not exist and the plugin would throw an error. `int.TryParse(args[0], out percent)` tries to turn the text into an `int`. It returns `true` on success and `false` on failure. The word `out` means the method fills in the variable `percent` for us. Unlike `int.Parse`, it never throws an exception on bad text.

**Clamping.** The two `if` blocks after that squeeze the number into the allowed range, so `5000` becomes `100`. `percent / 100f` divides by a decimal literal so the answer keeps its decimal part. Dividing two `int` values would round down, which is explained in the next lesson.

## Expected behavior

If the plugin loads, you should see the following.

- At load, three console lines: the label `Dev Server`, the stack size `1000` with half health `50`, and `debug = True`. C# prints a `bool` as `True` or `False` with a capital first letter.
- `/stats` should reply with a line containing your display name, your whole-number health and `hurt: False` or `hurt: True`, followed by a counter line that starts at 1 and rises each time you use the command.
- `/percent 75` should reply `Using 75% (as a fraction: 0.75)`.
- `/percent abc` should reply that `abc` is not a whole number, and no error should appear in the console.
- `/percent 5000` should reply with 100, the clamped value.
- `/percent` with no number should show the usage line.

## Common mistakes

| Mistake | Symptom | Fix |
| --- | --- | --- |
| `float x = 0.5;` | Compile error: cannot implicitly convert type `double` to `float` | Write `0.5f`. |
| `int half = health / 2;` where `health` is a `float` | Compile error: cannot implicitly convert `float` to `int` | Cast and round explicitly: `(int)Math.Round(health / 2f)`. |
| Using `=` where you meant `==` in a test | Compile error or a value changed by accident | `=` stores a value. `==` compares two values. |
| Reading `args[0]` without checking `args.Length` | `IndexOutOfRangeException` in the console when a player types the bare command | Check `args.Length` first. |
| `int.Parse(args[0])` | `FormatException` in the console when the text is not a number | Use `int.TryParse`. |
| Declaring the same variable name twice in one method | Compile error: a local variable with this name is already defined | Give it a new name or reuse the variable without repeating the type. |
| Using a variable before giving it a value | Compile error: use of unassigned local variable | Assign a starting value on the same line. |
| Storing a Steam ID in an `int` | Compile error or wrong value, because 17-digit numbers do not fit | Use `ulong`, or keep it as the string `UserIDString`. |
| `string name = 'Alex';` | Compile error: too many characters in a character literal | Use double quotes for text. |

## Troubleshooting

**"Use of unassigned local variable".** You declared a variable but a code path can reach a use of it without a value having been stored. In `PercentCommand`, `percent` is only safe after `TryParse` has run; the early `return` statements make sure no later line is reached when it failed.

**The number printed in chat has many decimal digits.** A `float` can print values such as `0.7500001`. That is normal for binary decimals. Round before showing it, for example `Math.Round(value, 2)`, which rounds to two places.

**The health shows as `100` but you expected `100.0`.** Whole decimals print without a trailing `.0` in C#. This is cosmetic.

**`/percent 007` works but `/percent 1e3` is rejected.** `TryParse` for `int` accepts leading zeros and a leading sign by default but not scientific notation. That is usually what you want.

**The plugin reloaded and `statsUses` went back to 1.** Fields live in memory only. Reloading creates the plugin again. Persisting values is covered in the data-file lessons.

**The console reports a compile error naming a line with a `.` or `(`.** Check parentheses balance on that line: `(int)Math.Round(health)` has two `(` and two `)`.

## Security considerations

Anything a player types arrives as a `string`. The moment you turn it into a number you are crossing a trust boundary, so this is where naive code gets hurt.

**The naive version.**

*Fragment, not a complete file:*

```csharp
// Unsafe: crashes and trusts the player.
private void NaiveCommand(BasePlayer player, string command, string[] args)
{
    int amount = int.Parse(args[0]);
    GiveSomething(player, amount);
}
```

This is unsafe for four reasons. A bare command with no argument throws `IndexOutOfRangeException`. The text `abc` throws `FormatException`. A negative number or `2000000000` is accepted, so a later calculation like `amount * 100` can **overflow**: an `int` that goes past its maximum silently wraps around to a negative number by default in C#, and a reward calculation could turn into a huge or negative payout. Finally, an unhandled exception in a command handler stops that command, and repeated bad input can flood the console with error messages that hide real problems (how each framework reports it can differ by version).

**The safer version** is the pattern in `PercentCommand`: check the length, use `TryParse`, then clamp the value to a range you choose before using it. For arithmetic on values from players, convert to a larger type first (`long`) so that the multiplication cannot wrap, then check the result.

More rules from this topic:

- **Never trust a number the player types for an amount of items, money or time.** Cap it and keep the cap in a constant or in the configuration file.
- **Keep Steam IDs as strings or `ulong`.** Putting them in `int` or `float` corrupts them silently, and a corrupted ID can grant permissions to the wrong person.
- **Do not log secrets in variables.** If a variable holds a token or webhook address, do not `Puts` it. Console logs get pasted into help forums.

## Performance considerations

- Local variables of simple types such as `int`, `float` and `bool` are cheap. They live on the **stack**, a fast scratch area that is cleared automatically when a method ends. There is no reason to avoid them.
- A `string` is different. Strings cannot be changed once created, so every `+` creates a new string in memory. In a command that runs once, this is fine. In a hook that Rust fires many times per second, building strings every time creates garbage that the game's **garbage collector** (the automatic memory cleaner) must collect, which can cause frame hitches. Build messages only when you will actually send them.
- Fields hold data for the plugin's lifetime. Do not keep ever-growing data (every command a player ever typed) in a field, because the memory is not released until the plugin unloads.
- `float` takes half the memory of `double` and is what Unity and Rust use for positions and health. Prefer `float` when talking to game code and avoid mixing the two types in the same calculation, because each mix forces a conversion.

## Practice exercises

1. **Another local.** In `OnServerInitialized`, add a `string` variable named `welcomeText` holding any sentence, a `char` variable named `commandPrefix` holding `'/'`, and print both with `Puts`. (Easy)

2. **Add a constant.** Create `private const int MaxStack = 1000;` and print it in `OnServerInitialized`. Then try to assign a new value to it later in the same method and read the compile error. (Easy)

3. **Percent of health.** Add a chat command `/half` that stores `player.health / 2f` in a `float`, rounds it and tells the player the whole-number result. (Medium)

4. **Safe amount.** Write a command `/amount <n>` that accepts a whole number from 1 to 500 only. Reject missing input, non-numbers and numbers outside the range with a helpful chat message. Use a constant for each limit. (Medium)

5. **Overflow demo.** Using `long` for the result, compute `amount * 100000` for a number typed by the player and print it. Explain in a comment what would go wrong if you used `int` and the player typed `50000`. (Harder)

## Exercise solutions

<details>
<summary>Solution 1</summary>

*Fragment, not a complete file:*

```csharp
string welcomeText = "Welcome to the server";
char commandPrefix = '/';
Puts("VariableTour: " + welcomeText + " (commands start with " + commandPrefix + ")");
```

`char` uses single quotes and holds exactly one character. `string` uses double quotes.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
private const int MaxStack = 1000;

private void OnServerInitialized()
{
    Puts("VariableTour: MaxStack = " + MaxStack);
    // MaxStack = 2000;   // compile error: a constant cannot be assigned to
}
```

The compiler reports that the left side of an assignment must be a variable, property or indexer, because a constant is not one.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("half")]
private void HalfCommand(BasePlayer player, string command, string[] args)
{
    float half = player.health / 2f;
    int whole = (int)Math.Round(half);
    player.ChatMessage("Half of your health is about " + whole);
}
```

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
private const int MinAmount = 1;
private const int MaxAmount = 500;

[ChatCommand("amount")]
private void AmountCommand(BasePlayer player, string command, string[] args)
{
    if (args.Length == 0)
    {
        player.ChatMessage("Usage: /amount <" + MinAmount + "-" + MaxAmount + ">");
        return;
    }

    int amount;
    if (!int.TryParse(args[0], out amount))
    {
        player.ChatMessage("Please type a whole number.");
        return;
    }

    if (amount < MinAmount || amount > MaxAmount)
    {
        player.ChatMessage("The amount must be between " + MinAmount + " and " + MaxAmount + ".");
        return;
    }

    player.ChatMessage("Accepted amount: " + amount);
}
```

The `||` means "or"; it is explained in the boolean logic lesson. Rejecting an out-of-range value is stricter than clamping and gives the player clearer feedback.

</details>


<details>
<summary>Solution 5</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("big")]
private void BigCommand(BasePlayer player, string command, string[] args)
{
    int amount;
    if (args.Length == 0 || !int.TryParse(args[0], out amount))
    {
        player.ChatMessage("Usage: /big <whole number>");
        return;
    }

    long total = (long)amount * 100000;
    // With int: 50000 * 100000 = 5,000,000,000, which is larger than the int maximum
    // of about 2.1 billion. The result would silently wrap to a wrong, possibly negative number.
    player.ChatMessage("Total: " + total);
}
```

The cast `(long)amount` happens before the multiplication, so the arithmetic is done in `long`. Writing `(long)(amount * 100000)` would be wrong, because the overflow would already have happened inside the parentheses.

</details>


## Knowledge check

**Question:** Which type is the best fit for a player's current health as Rust reports it?

- `int`
- `float`
- `bool`
- `char`

<details>
<summary>Show the answer</summary>

**Answer:** `float`

Health can have a fractional part, and `float` is the decimal type used by Unity and Rust for values such as health and positions.

</details>


**Question:** A player types `/percent abc`. Which approach avoids an exception?

- `int.Parse(args[0])`
- `(int)args[0]`
- `int.TryParse(args[0], out percent)` and check the returned bool
- `Convert.ToInt32(args[0])` without a check

<details>
<summary>Show the answer</summary>

**Answer:** `int.TryParse(args[0], out percent)` and check the returned bool

`TryParse` returns false instead of throwing when the text is not a number, so you can reply with a friendly message.

</details>


**Question:** What does `private const int MaxPercent = 100;` mean?

- A field that can be reassigned each time `/stats` runs
- A named value that is fixed when the code is compiled and can never be changed
- A local variable that disappears after the method
- A line that prints 100

<details>
<summary>Show the answer</summary>

**Answer:** A named value that is fixed when the code is compiled and can never be changed

`const` creates a compile-time constant, which prevents accidental changes and removes magic numbers.

</details>


**Question:** Why must you write `0.5f` when assigning to a `float`?

- Because `f` means "false"
- Because a decimal literal is a `double` by default, and the `f` marks it as a `float`
- Because decimals must always end in a letter
- Because `float` cannot hold decimals

<details>
<summary>Show the answer</summary>

**Answer:** Because a decimal literal is a `double` by default, and the `f` marks it as a `float`

Converting a `double` to a `float` can lose precision, so C# demands that you say so explicitly.

</details>


**Question:** What is a variable declared inside a method called, and how long does it live?

- A local variable; it exists only until the method's block ends
- A field; it lives until the server shuts down
- A constant; it lives forever
- A literal; it lives in the file

<details>
<summary>Show the answer</summary>

**Answer:** A local variable; it exists only until the method's block ends

Locals have block scope and are discarded when the block finishes, unlike fields, which live as long as the plugin.

</details>


## Further reading

- [Built-in types](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/builtin-types/built-in-types): the full list of type keywords and their .NET names.
- [Method parameters: ref, out, in, params](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/keywords/method-parameters): explains the `out` keyword used with `TryParse`.
- [C# keywords index](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/keywords/): reference for `const`, `var`, `static` and the other words used here.
- [Arrays](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/builtin-types/arrays): `args` is an array of strings; this page explains indexing and length.
- [C# version history](https://learn.microsoft.com/en-us/dotnet/csharp/whats-new/csharp-version-history): shows which variable-related features are newer than the Rust server runtime.

Next: [Strings and interpolation](Academy-L009-Strings-and-interpolation).


---

← [L007 C# syntax](Academy-L007-C-syntax) | [L009 Strings and interpolation](Academy-L009-Strings-and-interpolation) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
