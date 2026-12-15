[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L012 Loops

| | |
| --- | --- |
| Module | 2 · C# fundamentals |
| Level | Beginner |
| Time | About 35 minutes |
| Framework | General |

**What you will learn**

- Write for, foreach, while and do-while loops and say when each fits
- Use break to stop early and continue to skip one round
- Loop over the players currently online with foreach
- Put a hard limit on any loop whose size a player can influence
- Recognise an infinite loop and the changes that cause one

**Before you start**

- [L011 Boolean logic and conditionals](Academy-L011-Boolean-logic-and-conditionals)


## In plain English

A **loop** repeats a block of code. Imagine a server restart announcement that must tell every online player a message: you do not want to write the same line a hundred times, and you do not know how many players there will be. A loop says "do this once for each player".

C# has four kinds of loop. Each repeats a block between braces, and each decides when to stop by testing a Boolean condition (see the [previous lesson](Academy-L011-Boolean-logic-and-conditionals)).

**`for`** repeats a block a counted number of times. Its parentheses hold three parts separated by semicolons: where to start, when to keep going and what to do after each round.

*Fragment, not a complete file:*

```csharp
for (int i = 1; i <= 3; i++)
{
    Puts("Round " + i);
}
```

Read it as: start with `i` at 1; keep going while `i` is at most 3; after each round add one to `i`. It prints rounds 1, 2 and 3. A single pass through the block is called an **iteration**. The name `i` is a convention for a loop counter.

**`foreach`** visits every item of a collection, one at a time, with no counter to manage. A **collection** is any object that holds many values, such as an array (a fixed list) or the list of online players.

*Fragment, not a complete file:*

```csharp
foreach (string item in items)
{
    Puts("Item: " + item);
}
```

Read it as "for each `item` in `items`". Inside the block `item` holds the current one. You cannot assign a new value to the loop variable.

**`while`** repeats as long as a condition is true, and checks **before** each round, so it may run zero times.

*Fragment, not a complete file:*

```csharp
while (wood >= 10)
{
    wood = wood - 10;
    crafted++;
}
```

**`do ... while`** checks **after** each round, so the block always runs at least once.

*Fragment, not a complete file:*

```csharp
do
{
    attempts++;
} while (attempts < 3);
```

Two keywords change a loop's flow from inside. `break` leaves the loop entirely. `continue` skips the rest of the current round and moves on to the next.

The danger of loops is that they do not stop on their own if the condition never becomes false. That is an **infinite loop**, and on a game server it freezes the whole game, because plugin code runs on the same thread that runs the server. Much of this lesson is about preventing that.

## Compatibility and framework notes

Loops are plain C#, so everything is the same on Oxide and Carbon. The example is an Oxide-style plugin (`namespace Oxide.Plugins`, `RustPlugin`, folder `oxide/plugins`, or `carbon/plugins` on Carbon).

The example reads `BasePlayer.activePlayerList`, the game's list of players currently connected. This member is standard and widely used, and the Oxide Rust integration itself reads it. Its exact collection type belongs to the game's assemblies and may change; a `foreach` over it works for any enumerable collection, which is why this lesson does not depend on the type.

Conservative C# notes. Use plain loops and `foreach`. Avoid loop-related newer syntax: `await foreach` and async streams (C# 8), collection expressions for array initialisers such as `string[] items = ["a", "b"];` (C# 12) and ranges or indices such as `items[^1]` (C# 8). Write `new string[] { "a", "b" }` instead. This is Academy guidance (inferred), not a rule published by Oxide or Carbon. LINQ, which can replace some loops, is taught later in [Lambdas, delegates and LINQ basics](Academy-L102-Lambdas-delegates-and-LINQ-basics). It exists on this runtime, but Oxide's guidelines advise against heavy LINQ in code that runs often.

> **Unverified:** Game members such as `BasePlayer.activePlayerList`, `player.displayName` and `player.IsConnected` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

#### 1. Create the file

Create `LoopTour.cs`. The file name must equal the class name, capital letters included. Paste the code from Complete example and save.

#### 2. Copy it to the plugin folder

On Windows (PowerShell):

```powershell
Copy-Item .\LoopTour.cs C:\rustserver\oxide\plugins\
```

On Ubuntu (bash):

```bash
cp LoopTour.cs ~/rustserver/oxide/plugins/
```

Use your own server folder, and `carbon/plugins` on Carbon. This step needs a server with Oxide or Carbon installed; [lesson L019](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer) builds one. Until then you can still read the code and the explanations.

#### 3. Read the start-up lines

Watch the console. You will see the output of each loop type. Predict how many lines each will print before you look.

#### 4. Try the commands

- `/count 5` replies with `1, 2, 3, 4, 5`.
- `/count 5000` is capped to a small limit rather than flooding chat.
- `/count abc` and `/count` show usage.
- `/online` lists the connected players, up to a limit.

#### 5. Prove the limit works

Change `MaxCount` to 3, save, run `/count 10`, and confirm the reply stops at 3. Then change it back.

## Complete example

**LoopTour.cs** (complete file)

```csharp
using System.Text;

namespace Oxide.Plugins
{
    [Info("Loop Tour", "Your Name", "1.0.0")]
    [Description("Shows for, foreach, while, do-while, break and continue")]
    public class LoopTour : RustPlugin
    {
        private const int MaxCount = 20;
        private const int MaxListed = 10;

        private void OnServerInitialized()
        {
            // for: a counted loop.
            for (int i = 1; i <= 3; i++)
            {
                Puts("LoopTour: for step " + i);
            }

            // foreach: every item of an array.
            string[] resources = new string[] { "wood", "stone", "metal fragments" };
            foreach (string resource in resources)
            {
                Puts("LoopTour: resource " + resource);
            }

            // while: checks first. How many 10-wood crafts can 35 wood pay for?
            int wood = 35;
            int crafted = 0;
            while (wood >= 10)
            {
                wood = wood - 10;
                crafted++;
            }
            Puts("LoopTour: crafted " + crafted + ", wood left " + wood);

            // do-while: runs once before the first check.
            int attempts = 0;
            do
            {
                attempts++;
            } while (attempts < 3);
            Puts("LoopTour: attempts " + attempts);

            // continue and break.
            for (int n = 1; n <= 10; n++)
            {
                if (n % 2 == 0)
                {
                    continue;      // skip even numbers
                }
                if (n > 7)
                {
                    break;         // stop the whole loop
                }
                Puts("LoopTour: odd number " + n);
            }
        }

        [ChatCommand("count")]
        private void CountCommand(BasePlayer player, string command, string[] args)
        {
            int requested;
            if (args.Length == 0 || !int.TryParse(args[0], out requested) || requested < 1)
            {
                player.ChatMessage("Usage: /count <number>");
                return;
            }

            // The player decides the number, so we decide the limit.
            int count = requested;
            if (count > MaxCount)
            {
                count = MaxCount;
            }

            StringBuilder builder = new StringBuilder();
            for (int i = 1; i <= count; i++)
            {
                if (i > 1)
                {
                    builder.Append(", ");
                }
                builder.Append(i);
            }

            if (requested > count)
            {
                builder.Append(" (limited to " + MaxCount + ")");
            }

            player.ChatMessage(builder.ToString());
        }

        [ChatCommand("online")]
        private void OnlineCommand(BasePlayer player, string command, string[] args)
        {
            StringBuilder builder = new StringBuilder();
            int total = 0;

            foreach (BasePlayer other in BasePlayer.activePlayerList)
            {
                total++;
                if (total > MaxListed)
                {
                    continue;      // keep counting, stop listing
                }

                if (total > 1)
                {
                    builder.Append(", ");
                }
                builder.Append(other.displayName);
            }

            if (total > MaxListed)
            {
                builder.Append(" and " + (total - MaxListed) + " more");
            }

            player.ChatMessage("Online (" + total + "): " + builder.ToString());
        }
    }
}
```

## How the code works

**The `for` loop in `OnServerInitialized`.** `int i = 1` runs once at the start. `i <= 3` is tested before every round, and `i++` runs after every round. The body prints `for step 1`, `2` and `3`. When `i` becomes 4 the test fails and the loop ends, so the body ran three times. The variable `i` exists only inside the loop (scope again).

**The `foreach` loop.** `new string[] { "wood", "stone", "metal fragments" }` creates an **array**, a fixed-size list of strings, and fills it. `foreach (string resource in resources)` visits each one in order. `foreach` needs no counter, so it cannot be off by one.

**The `while` loop.** `wood` starts at 35. The condition `wood >= 10` is tested first. Round one leaves 25, round two 15, round three 5, and then the test fails. So `crafted` is 3 and 5 wood is left, the same answer as `35 / 10` and `35 % 10`. The loop is a good fit when the number of rounds is not known in advance. Notice that the loop body changes the variable the condition tests. That is the rule for avoiding infinite loops: **every pass must move toward the condition becoming false.**

**The `do-while` loop.** `attempts` goes 1, 2, 3. The check `attempts < 3` happens after the body, so the body ran at least once even if the check would have been false at the start. Note the semicolon after the closing `while (...)`; this is the one loop that needs it.

**`continue` and `break`.** For each `n` from 1 to 10: if `n % 2 == 0` (even) the loop jumps to the next round with `continue`, so even numbers print nothing. If `n > 7` the loop ends with `break`. So the output is the odd numbers 1, 3, 5 and 7. When `n` is 9 the `break` fires and 10 is never reached.

**`CountCommand`.** The player supplies `requested`, but the loop uses `count`, which is capped at `MaxCount`. The loop builds `1, 2, 3` in a `StringBuilder`, adding the comma and space before every number except the first. It then appends a note if the player asked for more than the cap. This is the key habit: **the loop bound is a value you control, not a value the player controls.**

**`OnlineCommand`.** `foreach (BasePlayer other in BasePlayer.activePlayerList)` visits each connected player. The variable is named `other` because `player` is already the parameter, and two variables with the same name in one scope is a compile error. The counter `total` counts everyone. After `MaxListed` names the loop uses `continue` to skip listing but still counts, so the message can say "and 3 more". The expression `(total - MaxListed)` is wrapped in parentheses so the subtraction happens before the text is joined.

## Expected behavior

If the plugin loads, you should see:

- The console prints `for step 1` to `3`, the three resource names, `crafted 3, wood left 5`, `attempts 3` and then the odd numbers 1, 3, 5, 7. That is twelve `LoopTour:` lines.
- `/count 5` replies `1, 2, 3, 4, 5`.
- `/count 5000` replies with the numbers 1 to 20 followed by `(limited to 20)`.
- `/count abc` and `/count` reply with the usage line, and `/count 0` or `/count -4` is also refused.
- `/online` replies with a line such as `Online (2): PlayerOne, PlayerTwo`. With more than ten players it ends with `and N more`.

## Common mistakes

| Mistake | Symptom | Fix |
| --- | --- | --- |
| `for (int i = 0; i <= items.Length; i++)` | `IndexOutOfRangeException` on the last round | Use `<` with `Length`: indexes run from 0 to `Length - 1`. |
| Forgetting `i++` in a `while` loop | The server freezes: infinite loop | Make sure the body changes what the condition tests. |
| A semicolon after the `for` or `while` header, as in `for (...);` | The loop body runs once, after the empty loop finishes | Remove the semicolon. |
| Adding or removing items of a collection inside a `foreach` over it | `InvalidOperationException`: collection was modified | Collect changes in a separate list and apply them after the loop, or loop over a copy. |
| Using `foreach` on a variable that is `null` | `NullReferenceException` | Check for `null` first. |
| Reusing the loop counter name in the same scope | Compile error: name already defined | Pick another name. |
| Calling `continue` at the end of the body, doing nothing useful | Code that looks busy but does nothing | Remove it. |
| Off-by-one: `i < count` when you wanted `i <= count` | One item too few | Decide whether the range includes the end, and test the smallest and largest values. |
| Building a message with `text = text + x;` in a long loop | Slow, lots of memory churn | Use `StringBuilder`. |
| Missing semicolon after `do { } while (...)` | Compile error | Add it. |

## Troubleshooting

**The whole server froze after a plugin loaded.** A loop is probably not ending. Stop the server process from your operating system, remove the plugin file from the plugin folder, restart, and look for a `while` whose variable never changes, or a `for` with the wrong direction (`i--` where `i++` was meant). This is why you develop on a **development server**, never a live one.

**`/online` lists nobody, or only you.** The list contains connected players only, not sleepers or offline players. If you are alone on a test server, one name is the right answer.

**`/count 5000` still sends 5000 numbers.** You used `requested` instead of `count` in the loop condition. The condition must use the capped variable.

**"A local variable named `i` cannot be declared in this scope".** Two loops in one method are fine, but a variable named `i` declared outside a loop and again inside it clash. Rename one.

**The compiler complains about `other`.** Check that the `foreach` item type matches the collection's items. If the list contained a different type, the compiler would say it cannot convert. Use your IDE's hover text to see the actual type.

## Security considerations

Loops are where a small request becomes a large amount of work. Whenever a player can influence how many times a loop runs, a malicious or careless player can turn one chat message into a server freeze. This is a denial-of-service weakness (making a service unusable) that costs the attacker nothing.

**Naive version:**

*Fragment, not a complete file:*

```csharp
// Unsafe: the loop count comes straight from the player.
[ChatCommand("spam")]
private void NaiveCount(BasePlayer player, string command, string[] args)
{
    int n = int.Parse(args[0]);
    string text = "";
    for (int i = 0; i < n; i++)
    {
        text = text + i + ", ";
    }
    player.ChatMessage(text);
}
```

**Why it is unsafe.**

- `/spam 2000000000` asks for two billion rounds. The main thread, which also runs the game, is busy until it finishes, so every player sees the server stop responding.
- `text = text + ...` creates a new, longer string each round, so memory use grows far faster than the number of rounds. It can exhaust memory, not just time.
- `abc` or a missing number throws an exception, as the earlier lessons showed, and a negative number quietly produces nothing useful.
- Nested loops multiply: two loops of `n` rounds each cost `n * n`. A "check every player against every other player" loop with a large list is a classic accident.

**Safer version:** the pattern used in `CountCommand`: parse safely with `TryParse`, reject non-positive values, cap the count with a constant you chose, build the text with `StringBuilder`, and tell the player when the request was limited.

More rules:

- **Bound every loop** whose size is influenced by input, by a file, by the number of entities or by a web response. Prefer an explicit maximum in a `const` or a configuration value.
- **Give every `while` an exit.** If a `while` waits for something external, add a counter and `break` after a fixed number of attempts. Never wait in a loop for the world to change; use a timer instead (see the timers lessons).
- **Do not loop over all entities in the world** in response to a player command. The count is large and grows with the map.
- **Be careful with data from files.** A data file or web response that contains a million entries makes a loop over it a million rounds. Check sizes before looping.
- **Log carefully inside loops.** Writing one console line per round for a large collection fills the log and slows the server.

## Performance considerations

- **Everything in a loop is multiplied.** A tiny cost times thousands of rounds is a large cost. Move work that does not change out of the loop: calculate a value once before the loop, not on each round.
- **Allocations per round are the silent cost.** Creating a new string, array or list inside a loop that runs often creates **garbage**, short-lived memory that the automatic memory cleaner must collect, and a collection pass can make the game stutter. Prefer reusing a `StringBuilder` or building the text once.
- **Prefer `foreach` for readability; use `for` when you need the index or want to remove items.** `foreach` over an array or a `List<T>` is efficient. Each is fine at plugin scale.
- **Do not loop in frequent hooks without a plan.** A hook that Rust fires many times per second, containing a loop over all players, runs that loop many times per second. Check cheap conditions first and `return` early; the guard-clause habit from the previous lesson applies.
- **Hooks and commands run on the main thread.** There is no separate thread to absorb the work, so long loops must be short, split across several timer ticks, or avoided.
- **Stop when you have your answer.** Use `break` or `return` as soon as you find the player you are looking for. Walking the rest of the list is wasted work.

## Practice exercises

1. **Countdown.** In `OnServerInitialized`, write a `for` loop that counts down from 5 to 1 using `i--` and prints each number. (Easy)

2. **Sum.** Use a `foreach` over `new int[] { 3, 8, 12, 5 }` to add the numbers into a `total` variable and print it. (Easy)

3. **First match.** Add `/find <text>`. Loop over `BasePlayer.activePlayerList` and tell the player the first display name that contains the text (ignoring capitals), then stop looping. Reject empty text. (Medium)

4. **Triangle with limit.** Add `/triangle <rows>` that sends a message showing rows of stars (1 star, 2 stars, ...) using a nested loop. Cap the rows at 8 and build the text with `StringBuilder`. (Medium)

5. **Bounded wait.** Write a `while` loop that doubles a number starting at 1 until it passes 1000, with a second safety counter that breaks out after at most 50 rounds. Explain why the safety counter is useful even though the loop should end naturally. (Harder)

## Exercise solutions

<details>
<summary>Solution 1</summary>

*Fragment, not a complete file:*

```csharp
for (int i = 5; i >= 1; i--)
{
    Puts("LoopTour: countdown " + i);
}
```

It starts at 5, keeps going while `i >= 1`, and subtracts one each round.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
int total = 0;
foreach (int number in new int[] { 3, 8, 12, 5 })
{
    total = total + number;
}
Puts("LoopTour: total " + total);
```

The total is 28.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("find")]
private void FindCommand(BasePlayer player, string command, string[] args)
{
    string text = string.Join(" ", args).Trim();
    if (text.Length == 0)
    {
        player.ChatMessage("Usage: /find <part of a name>");
        return;
    }

    foreach (BasePlayer other in BasePlayer.activePlayerList)
    {
        if (other.displayName.IndexOf(text, System.StringComparison.OrdinalIgnoreCase) >= 0)
        {
            player.ChatMessage("Found: " + other.displayName);
            return;      // stop at the first match
        }
    }

    player.ChatMessage("Nobody matches.");
}
```

`return` ends the whole method, which also ends the loop. If the loop finishes without a match, the final message runs.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("triangle")]
private void TriangleCommand(BasePlayer player, string command, string[] args)
{
    int rows;
    if (args.Length == 0 || !int.TryParse(args[0], out rows) || rows < 1)
    {
        player.ChatMessage("Usage: /triangle <rows>");
        return;
    }
    if (rows > 8)
    {
        rows = 8;
    }

    StringBuilder builder = new StringBuilder();
    for (int row = 1; row <= rows; row++)
    {
        for (int star = 1; star <= row; star++)
        {
            builder.Append("*");
        }
        builder.AppendLine();
    }

    player.ChatMessage(builder.ToString());
}
```

The inner loop runs `row` times for each outer round, so the total work is about `rows * rows / 2`. With the cap of 8 that is 36 stars; without a cap it grows with the square of the player's number.

</details>


<details>
<summary>Solution 5</summary>

*Fragment, not a complete file:*

```csharp
int value = 1;
int safety = 0;
while (value <= 1000)
{
    value = value * 2;
    safety++;
    if (safety >= 50)
    {
        PrintWarning("LoopTour: safety limit reached");
        break;
    }
}
Puts("LoopTour: value " + value);
```

The value passes 1000 after 10 doublings (it reaches 1024), so the safety counter never fires. It is useful because a later edit, such as changing `* 2` to `* 1` or `* 0`, would make the loop endless; the counter turns a frozen server into a logged warning.

</details>


## Knowledge check

**Question:** Which loop always runs its body at least once?

- `for`
- `while`
- `foreach`
- `do ... while`

<details>
<summary>Show the answer</summary>

**Answer:** `do ... while`

A `do ... while` loop tests its condition after the body. The others test before the first round.

</details>


**Question:** What does `continue` do inside a loop?

- Ends the loop completely
- Skips the rest of the current round and moves to the next one
- Restarts the plugin
- Repeats the same round

<details>
<summary>Show the answer</summary>

**Answer:** Skips the rest of the current round and moves to the next one

`continue` jumps to the next iteration, while `break` ends the loop.

</details>


**Question:** A player types `/count 2000000000`. What protects the server in the example?

- The `foreach` keyword
- A bigger `int`
- The loop uses `count`, a value capped at `MaxCount`, not the number the player typed
- The chat window refuses long numbers

<details>
<summary>Show the answer</summary>

**Answer:** The loop uses `count`, a value capped at `MaxCount`, not the number the player typed

The server owner decides the bound. Any loop whose size a player can influence needs a hard limit.

</details>


**Question:** Why does `for (int i = 0; i <= items.Length; i++)` fail on the last round?

- `i` is declared twice
- `Length` is not a property of arrays
- Valid indexes are 0 to `Length - 1`, so the last round reads past the end of the array
- `for` loops cannot use arrays

<details>
<summary>Show the answer</summary>

**Answer:** Valid indexes are 0 to `Length - 1`, so the last round reads past the end of the array

Arrays are zero-indexed. Use `<` with `Length`.

</details>


**Question:** What happens if you add a player to a list inside a `foreach` over that same list?

- The new player is visited later in the same loop
- Nothing, as lists are copied automatically
- An `InvalidOperationException` is thrown because the collection changed while it was being enumerated
- The loop restarts from the beginning

<details>
<summary>Show the answer</summary>

**Answer:** An `InvalidOperationException` is thrown because the collection changed while it was being enumerated

`foreach` relies on the collection staying unchanged. Collect changes and apply them after the loop.

</details>


## Further reading

- [Iteration statements: for, foreach, while and do](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/statements/iteration-statements): the official reference for every loop and for `break` and `continue`.
- [Arrays](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/builtin-types/arrays): fixed-size, zero-indexed arrays, the most common thing to loop over.
- [List of T](https://learn.microsoft.com/en-us/dotnet/api/system.collections.generic.list-1): the resizable list you will loop over most often in plugins.
- [Oxide: Best practices](https://docs.oxidemod.com/guides/developers/best-practices): the official advice on caching and avoiding repeated work.
- [Oxide: Plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): the community review rules, which include avoiding needless hooks and expensive world-wide lookups such as `FindObjectsOfType`.

Next: [Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections).


---

← [L011 Boolean logic and conditionals](Academy-L011-Boolean-logic-and-conditionals) | [L013 Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
