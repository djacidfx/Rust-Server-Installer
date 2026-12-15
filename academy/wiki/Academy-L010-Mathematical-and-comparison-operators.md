[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L010 Mathematical and comparison operators

| | |
| --- | --- |
| Module | 2 · C# fundamentals |
| Level | Beginner |
| Time | About 30 minutes |
| Framework | General |

**What you will learn**

- Use + - * / % and the shortcuts ++, --, += and -=
- Predict the result of integer division and remainders
- Compare numbers with == != < > <= >= and store the answer in a bool
- Avoid division by zero, integer overflow and floating-point equality traps
- Use Math.Min, Math.Max, Math.Abs and Math.Round for simple calculations

**Before you start**

- [L008 Variables and data types](Academy-L008-Variables-and-data-types)


## In plain English

An **operator** is a symbol that does something to values, the way `+` adds two numbers on a calculator. The values it works on are called **operands**. In `17 + 5`, the `+` is the operator and `17` and `5` are the operands. An **expression** is any combination of values and operators that produces a result, such as `17 + 5` or `health - damage`.

There are two families you need now.

**Arithmetic operators** produce a number.

| Operator | Meaning | Example | Result |
| --- | --- | --- | --- |
| `+` | add | `17 + 5` | `22` |
| `-` | subtract | `17 - 5` | `12` |
| `*` | multiply | `17 * 5` | `85` |
| `/` | divide | `17 / 5` | `3` (both are whole numbers, so the answer is whole) |
| `%` | remainder (also called modulo) | `17 % 5` | `2` |

The last two rows surprise beginners. When **both** operands are whole numbers (`int` or `long`), `/` throws away the fractional part: `17 / 5` is `3`, not `3.4`. The `%` operator gives what was left over: five goes into seventeen three times with two remaining. If at least one operand is a decimal, the result is a decimal: `17 / 5f` is `3.4`. Rust players already think this way. If you have 17 wood and a recipe needs 5, you can make 3 items (`17 / 5`) and have 2 wood left (`17 % 5`).

**Comparison operators** ask a yes-or-no question and produce a `bool`, either `true` or `false`.

| Operator | Question |
| --- | --- |
| `==` | are they equal? |
| `!=` | are they different? |
| `<` | is the left smaller? |
| `>` | is the left bigger? |
| `<=` | is the left smaller or equal? |
| `>=` | is the left bigger or equal? |

A single `=` stores a value. A double `==` compares. Mixing these up is one of the most common beginner mistakes, and the next lesson shows how comparisons drive decisions.

There are also shortcuts. `count++` adds one to `count`; `count--` subtracts one. `count += 5` means `count = count + 5`, and `-=`, `*=` and `/=` work the same way.

When an expression has several operators, C# follows the usual school rules: `*`, `/` and `%` happen before `+` and `-`, and parentheses force the order. `2 + 3 * 4` is `14` but `(2 + 3) * 4` is `20`. When in doubt, add parentheses; they cost nothing and make the intent clear.

## Compatibility and framework notes

Operators are part of C#, so everything here is identical on Oxide and Carbon. The example is an Oxide-style plugin (`namespace Oxide.Plugins`, `RustPlugin`, folder `oxide/plugins`, or `carbon/plugins` on Carbon).

A conservative-C# note that matters here: the `Math` class in the .NET Framework family has `Math.Min`, `Math.Max`, `Math.Abs`, `Math.Round`, `Math.Floor` and `Math.Ceiling`. It does **not** have `Math.Clamp`, which only exists in newer .NET versions. If you copy code that uses `Math.Clamp` from a modern .NET tutorial, it can fail to compile in a Rust plugin. Use `Math.Min` and `Math.Max` together instead, as the example does. Unity also has its own `Mathf.Clamp`, which belongs to the game's engine assemblies; this lesson does not rely on it. This is Academy guidance (inferred): Oxide and Carbon do not publish a list of available .NET members, so confirm in your IDE.

Avoid newer operator syntax such as relational patterns (`x is > 5 and < 10`, C# 9), the index-from-end operator `^`, range `..`, and `??=`. They are fine in other C# contexts but are outside this course's conservative level.

> **Unverified:** Game members such as `player.health` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

#### 1. Create the file

Create `OperatorTour.cs`. The file name must equal the class name, capital letters included. Paste the code from Complete example and save.

#### 2. Copy it to the plugin folder

On Windows (PowerShell):

```powershell
Copy-Item .\OperatorTour.cs C:\rustserver\oxide\plugins\
```

On Ubuntu (bash):

```bash
cp OperatorTour.cs ~/rustserver/oxide/plugins/
```

Use your own server folder, and `carbon/plugins` on Carbon. This step needs a server with Oxide or Carbon installed; [lesson L019](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer) builds one. Until then you can still read the code and the explanations.

#### 3. Predict, then read

Before looking at the console, write down what you expect `17 / 5`, `17 % 5` and `0.1 + 0.2 == 0.3` to print. Then read the start-up lines. If a result surprises you, that is the lesson working.

#### 4. Try the commands in chat

- `/stacks 2300 1000` tells you how many full stacks and how many leftover items.
- `/stacks 2300 0` and `/stacks -5 100` and `/stacks abc 10` show how bad input is rejected.
- `/damage 30` shows what your health would be after 30 damage, without changing anything.
- `/uses` shows a counter that goes up each time you run it.

#### 5. Change the numbers

Edit `MaxItems`, save, and run `/stacks` with a number just above and just below the new limit.

## Complete example

**OperatorTour.cs** (complete file)

```csharp
using System;

namespace Oxide.Plugins
{
    [Info("Operator Tour", "Your Name", "1.0.0")]
    [Description("Shows arithmetic and comparison operators")]
    public class OperatorTour : RustPlugin
    {
        private const int MaxItems = 100000;
        private const int MaxStackSize = 1000000;

        private int uses = 0;

        private void OnServerInitialized()
        {
            int a = 17;
            int b = 5;

            Puts($"OperatorTour: {a} + {b} = {a + b}");
            Puts($"OperatorTour: {a} - {b} = {a - b}");
            Puts($"OperatorTour: {a} * {b} = {a * b}");
            Puts($"OperatorTour: {a} / {b} = {a / b} (whole numbers)");
            Puts($"OperatorTour: {a} % {b} = {a % b} (remainder)");
            Puts($"OperatorTour: {a} / 5.0 = {a / 5.0f} (one operand is a decimal)");

            // Comparison results are bools.
            bool bigger = a > b;
            Puts($"OperatorTour: {a} > {b} is {bigger}");

            // Decimals are stored approximately, so == can fail.
            double sum = 0.1 + 0.2;
            Puts($"OperatorTour: 0.1 + 0.2 == 0.3 is {sum == 0.3}");
            Puts($"OperatorTour: close enough is {Math.Abs(sum - 0.3) < 0.000001}");
        }

        [ChatCommand("stacks")]
        private void StacksCommand(BasePlayer player, string command, string[] args)
        {
            if (args.Length < 2)
            {
                player.ChatMessage("Usage: /stacks <items> <stack size>");
                return;
            }

            int amount;
            int stackSize;
            if (!int.TryParse(args[0], out amount) || !int.TryParse(args[1], out stackSize))
            {
                player.ChatMessage("Both values must be whole numbers.");
                return;
            }

            // Guard every rule before doing arithmetic: no negatives, no zero divisor, sane limits.
            if (amount < 0 || amount > MaxItems)
            {
                player.ChatMessage("Items must be between 0 and " + MaxItems + ".");
                return;
            }
            if (stackSize < 1 || stackSize > MaxStackSize)
            {
                player.ChatMessage("Stack size must be between 1 and " + MaxStackSize + ".");
                return;
            }

            int fullStacks = amount / stackSize;
            int leftover = amount % stackSize;
            int totalStacks = fullStacks;
            if (leftover > 0)
            {
                totalStacks++;
            }

            player.ChatMessage($"{amount} items: {fullStacks} full stack(s), {leftover} left over, {totalStacks} slot(s) needed.");
        }

        [ChatCommand("damage")]
        private void DamageCommand(BasePlayer player, string command, string[] args)
        {
            float damage;
            if (args.Length == 0 || !float.TryParse(args[0], out damage) || float.IsNaN(damage))
            {
                player.ChatMessage("Usage: /damage <number>");
                return;
            }

            // Keep the input in a sensible range using Min and Max (Math.Clamp is not available).
            damage = Math.Max(0f, Math.Min(damage, 1000f));

            float after = player.health - damage;
            bool wouldDie = after <= 0f;
            after = Math.Max(0f, after);

            player.ChatMessage($"With {damage:F0} damage your health would be {after:F0}. Fatal: {wouldDie}");
        }

        [ChatCommand("uses")]
        private void UsesCommand(BasePlayer player, string command, string[] args)
        {
            uses++;
            player.ChatMessage("This command has run " + uses + " time(s) since the plugin loaded.");
        }
    }
}
```

## How the code works

**Start-up arithmetic.** The first block prints five results for `a = 17` and `b = 5`. Inside an interpolated string, `{a + b}` is a full expression that is calculated and then turned into text. For `a / b` both operands are `int`, so the answer is `3`. For `a / 5.0f`, the second operand is a `float` (a decimal), so C# converts `17` to a decimal first and the result is `3.4`.

**Comparison results.** `bool bigger = a > b;` stores `true` in a `bool` variable. Printing a `bool` shows `True` or `False` with a capital first letter.

**The decimal trap.** `0.1 + 0.2 == 0.3` prints `False`. Computers store decimals in binary, and `0.1` has no exact binary form, just as one third has no exact decimal form. The sum comes out as something like `0.30000000000000004`. For this reason, **never compare decimal values with `==`**. Instead ask whether the difference is small enough: `Math.Abs(sum - 0.3) < 0.000001`. `Math.Abs` returns the **absolute value**, the number without its sign, so the order of subtraction does not matter. The same applies to `float` values such as health and positions: write `health <= 0f` (a range test) rather than `health == 0f`.

**`StacksCommand`, guards first.** The command reads two numbers from `args`. It checks `args.Length < 2` before touching `args[1]`. Then `int.TryParse` is used for both values with `||` ("or"): if either fails, the plugin stops. After that come **guards**: tests that reject values that would make arithmetic wrong or dangerous, before the arithmetic happens. Without the guard `stackSize < 1`, the line `amount / stackSize` would throw a `DivideByZeroException` when the player types `0`, and would give a negative count for a negative stack size.

**Division and remainder together.** `amount / stackSize` is the number of full stacks, `amount % stackSize` is the leftover count, and `totalStacks++` rounds up by adding one more stack when a leftover exists. Because both numbers are `int`, the division truncates, which is exactly what we want here. For 2300 items in stacks of 1000, you get 2 full stacks, 300 left over and 3 slots.

**`DamageCommand`, float parsing and clamping.** `float.TryParse` works like `int.TryParse` for decimals. It also accepts the special text `NaN` ("not a number"), which would slip through the clamp below, so the check `float.IsNaN(damage)` rejects it in the same `if`. `Math.Min(damage, 1000f)` returns the smaller of two values, so it caps the upper end. `Math.Max(0f, ...)` returns the larger, so it sets a floor. Together they clamp the value into the range 0 to 1000. The comparison `after <= 0f` is a range test, safe for decimals. The command only calculates; it does not change the player's health.

**`uses++`.** The field `uses` is increased by one each time the command runs. `uses++` is shorthand for `uses = uses + 1`. The field lives as long as the plugin is loaded, so it returns to 0 on reload.

## Expected behavior

If the plugin loads, you should see:

- Console lines for the six calculations: `22`, `12`, `85`, `3`, `2` and `3.4`.
- `17 > 5 is True`.
- `0.1 + 0.2 == 0.3 is False` and `close enough is True`.
- `/stacks 2300 1000` replies with 2 full stacks, 300 left over and 3 slots needed.
- `/stacks 2300 0`, `/stacks -5 100` and `/stacks abc 10` each reply with a helpful message, and no error appears in the console.
- `/damage 30` reports your health minus 30, never below 0. If your health is 20, it says health would be 0 and Fatal: True. `/damage NaN` shows the usage line.
- `/uses` counts 1, 2, 3 on repeated use.

## Common mistakes

| Mistake | Symptom | Fix |
| --- | --- | --- |
| `if (health = 0)` | Compile error | `=` stores, `==` compares. |
| `int half = 7 / 2;` expecting `3.5` | Gets `3` | Make one operand a decimal: `7 / 2f`. |
| `float percent = 3 / 4;` expecting `0.75` | Gets `0` because the division happened on whole numbers first | Write `3 / 4f` or `(float)3 / 4`. |
| `x == 0.3` with decimals | Never matches | Compare with a small tolerance, or use `<` and `>`. |
| Dividing by a value from a player | `DivideByZeroException` | Check the divisor is above zero first. |
| `amount * price` with large numbers in `int` | Silent wrap-around to a wrong or negative value | Do the arithmetic in `long` and check the result. |
| `a + b * c` when you meant `(a + b) * c` | A smaller result than expected | Add parentheses. |
| `Math.Clamp(x, 0, 10)` copied from a new tutorial | Compile error: `Clamp` does not exist | Use `Math.Max(0, Math.Min(x, 10))`. |
| `5 % 0` | `DivideByZeroException` for integers | Guard the right operand too. |
| `uses = uses++` | The counter does not change | Write either `uses++;` or `uses = uses + 1;`. |

## Troubleshooting

**The number is off by one.** Check whether you wanted `<` or `<=`. "Fewer than 10" excludes 10; "at most 10" includes it. Test the boundaries: 9, 10 and 11.

**You always get 0 from a division.** Both sides are integers and the true result is below one. Convert one side to a decimal first.

**The console shows `NaN` or `Infinity`.** Dividing a decimal by zero gives `Infinity`, not an exception, and `0f / 0f` gives `NaN` ("not a number"). Guard against zero before dividing decimals as well. A `NaN` compares false against everything, including itself, which makes logic around it confusing.

**The result looks like `-2147483648`.** That is the smallest `int`. A calculation overflowed the maximum of about 2.1 billion and wrapped around. Use `long`.

**`/damage 5.5` fails in some regions.** `float.TryParse` uses the machine's culture by default, so a server with a comma-decimal setting may reject `5.5`. For commands that take decimals you can parse with a fixed culture instead: `float.TryParse(args[0], NumberStyles.Float, CultureInfo.InvariantCulture, out damage)`, which needs `using System.Globalization;` at the top of the file (the strings lesson shows the same `CultureInfo.InvariantCulture` idea for output).

## Security considerations

Arithmetic on numbers a player supplies is where economy exploits are born. Imagine a plugin that gives scrap for a number of items.

**Naive version:**

*Fragment, not a complete file:*

```csharp
// Unsafe: no guards at all.
int items = int.Parse(args[0]);
int perItem = 3000;
int reward = items * perItem;
GiveScrap(player, reward);
```

**Why it is unsafe.**

- `items` can be negative, so the reward becomes negative and might take scrap away or, in other code, grant it by subtracting a negative.
- `items * perItem` can **overflow**. By default C# arithmetic on `int` does not raise an error when it passes the maximum; it wraps around. A carefully chosen number such as `1431656` times `3000` wraps to a small or negative number, and a different choice can wrap into a large positive one. Anyone can try numbers until one pays out.
- A divisor typed by the player can be zero and throw an exception.
- A value such as `float.NaN` or `Infinity`, which `float.TryParse` accepts for the right text, passes some comparisons and fails others, and can slip past a check like `damage < 1000f`.

**Safer version:**

*Fragment, not a complete file:*

```csharp
int items;
if (args.Length == 0 || !int.TryParse(args[0], out items) || items < 1 || items > 500)
{
    return;
}

long reward = (long)items * 3000;       // arithmetic in long cannot overflow here
if (reward > 1000000)
{
    return;
}
```

The guard rejects negatives and huge values up front. The `(long)` cast is placed on one operand *before* the multiplication so the multiplication itself happens in `long`. When the numbers are large and you want a loud failure instead of a silent wrap, C# provides a `checked(...)` expression that throws `OverflowException` on overflow; a `try`/`catch` around it is covered in the exceptions lesson.

Also remember that comparisons are not permissions. `if (player.health > 50f)` is a game rule, not security. Who may run a command is decided with permission checks, which later lessons teach.

## Performance considerations

- Arithmetic and comparison are extremely cheap. A modern processor does billions per second, so you do not need to avoid operators for speed.
- `%` and `/` on integers are slower than `+` and `*`, but still too cheap to matter in plugin code.
- What does cost time is **how often** you do it. A calculation inside a hook that Rust fires for every hit, every tick or for every entity multiplies. Calculate constants once and store them in a `const` field instead of recomputing them. For example, write `private const float HalfMax = 100f / 2f;` rather than dividing in every call (the compiler will also fold constant expressions).
- Prefer comparing squared distances to taking square roots in frequently run code. `Math.Sqrt` is slower than multiplication, and `distanceSquared < range * range` gives the same answer for positive numbers.
- All of this runs on the main thread. A loop doing arithmetic over thousands of entities for each player each second is where performance trouble starts, not a single division.

## Practice exercises

1. **Quarter stacks.** Add `/quarter <items>` that tells the player how many items are a quarter of the number, using integer division, and how many are left over with `%`. (Easy)

2. **Boundary test.** Write down the results of `10 / 3`, `10 % 3`, `-10 / 3`, `-10 % 3`, `10 / 3f`. Add `Puts` lines to `OnServerInitialized` to check your guesses against the console. (Easy)

3. **Percent hurt.** Add `/hurt` that shows the percentage of health lost, assuming a maximum of 100, as a whole number. Make sure there is no integer-division bug. (Medium)

4. **Safe change.** Write `/change <price> <paid>` that reports the change owed, rejecting negative numbers, prices above 100000, and payments lower than the price. Use `long` for the subtraction. (Medium)

5. **Near enough.** Write a helper method `private bool NearlyEqual(float a, float b)` that returns `true` when the numbers differ by less than 0.001, and use it in a command that compares two decimals typed by the player. (Harder)

## Exercise solutions

<details>
<summary>Solution 1</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("quarter")]
private void QuarterCommand(BasePlayer player, string command, string[] args)
{
    int items;
    if (args.Length == 0 || !int.TryParse(args[0], out items) || items < 0 || items > MaxItems)
    {
        player.ChatMessage("Usage: /quarter <0-" + MaxItems + ">");
        return;
    }

    player.ChatMessage($"A quarter of {items} is {items / 4}, with {items % 4} left over.");
}
```

</details>


<details>
<summary>Solution 2</summary>

`10 / 3` is `3`, `10 % 3` is `1`, `-10 / 3` is `-3` (integer division truncates toward zero, not downward), `-10 % 3` is `-1` (the remainder takes the sign of the left operand), and `10 / 3f` is `3.333333`. Test them with `Puts($"{-10 / 3} {-10 % 3}");`.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("hurt")]
private void HurtCommand(BasePlayer player, string command, string[] args)
{
    float health = Math.Max(0f, Math.Min(player.health, 100f));
    int lostPercent = (int)Math.Round(100f - health);
    player.ChatMessage("You have lost about " + lostPercent + "% of your health.");
}
```

The key is `100f`, a decimal literal. Using whole numbers throughout would not break this particular calculation, but the clamp and the `Math.Round` keep the result sensible if the health is a decimal like 87.6.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("change")]
private void ChangeCommand(BasePlayer player, string command, string[] args)
{
    long price;
    long paid;
    if (args.Length < 2 || !long.TryParse(args[0], out price) || !long.TryParse(args[1], out paid))
    {
        player.ChatMessage("Usage: /change <price> <paid>");
        return;
    }

    if (price < 0 || price > 100000 || paid < price || paid > 100000000)
    {
        player.ChatMessage("Those amounts are not allowed.");
        return;
    }

    long change = paid - price;
    player.ChatMessage("Change owed: " + change);
}
```

</details>


<details>
<summary>Solution 5</summary>

*Fragment, not a complete file:*

```csharp
private bool NearlyEqual(float a, float b)
{
    return Math.Abs(a - b) < 0.001f;
}

[ChatCommand("same")]
private void SameCommand(BasePlayer player, string command, string[] args)
{
    float first;
    float second;
    if (args.Length < 2 || !float.TryParse(args[0], out first) || !float.TryParse(args[1], out second))
    {
        player.ChatMessage("Usage: /same <number> <number>");
        return;
    }

    player.ChatMessage(NearlyEqual(first, second) ? "They are the same." : "They differ.");
}
```

`return` in a method that has a return type (here `bool`) hands the answer back to the caller. Methods with return values are taught in a later lesson.

</details>


## Knowledge check

**Question:** What is the value of `17 % 5`?

- 3
- 2
- 3.4
- 12

<details>
<summary>Show the answer</summary>

**Answer:** 2

`%` gives the remainder after division. Five fits into seventeen three times (15), leaving 2.

</details>


**Question:** What does `7 / 2` produce when both numbers are `int`?

- 3.5
- 3
- 4
- An error

<details>
<summary>Show the answer</summary>

**Answer:** 3

Integer division discards the fractional part. Use `7 / 2f` to get `3.5`.

</details>


**Question:** Why is `if (damage == 0.3f)` a risky test?

- `==` cannot compare numbers
- `0.3f` is not a valid literal
- Decimals are stored approximately, so values that should be equal may differ by a tiny amount
- It always throws an exception

<details>
<summary>Show the answer</summary>

**Answer:** Decimals are stored approximately, so values that should be equal may differ by a tiny amount

Binary floating-point cannot store many decimal fractions exactly, so compare with a range or a tolerance.

</details>


**Question:** A player types `0` as the stack size and your code does `amount / stackSize` with `int` values. What happens?

- The result is 0
- The result is infinity
- A `DivideByZeroException` is thrown
- The compiler rejects the code

<details>
<summary>Show the answer</summary>

**Answer:** A `DivideByZeroException` is thrown

Integer division by zero is a run-time error, so check the divisor before dividing.

</details>


**Question:** What is the safest way to multiply a number from a player by 3000?

- `int result = items * 3000;`
- Validate the range, then `long result = (long)items * 3000;`
- `float result = items * 3000;`
- `string result = items + "3000";`

<details>
<summary>Show the answer</summary>

**Answer:** Validate the range, then `long result = (long)items * 3000;`

Validating the input and doing the multiplication in a larger type prevents silent integer overflow.

</details>


## Further reading

- [Built-in types](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/builtin-types/built-in-types): the numeric types and their .NET names, which decide how arithmetic behaves.
- [if, else and switch (selection statements)](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/statements/selection-statements): where comparison results are put to work.
- [Method parameters: ref, out, in, params](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/keywords/method-parameters): explains `out`, used with `TryParse` in this lesson.
- [C# keywords index](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/keywords/): entry point to the operator and keyword reference pages.
- [C# language versioning](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/language-versioning): why newer operator syntax may not suit a .NET Framework based server.

Next: [Boolean logic and conditionals](Academy-L011-Boolean-logic-and-conditionals).


---

← [L009 Strings and interpolation](Academy-L009-Strings-and-interpolation) | [L011 Boolean logic and conditionals](Academy-L011-Boolean-logic-and-conditionals) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
