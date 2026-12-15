[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L015 Methods, parameters and return values

| | |
| --- | --- |
| Module | 2 · C# fundamentals |
| Level | Beginner |
| Time | About 40 minutes |
| Framework | General |

**What you will learn**

- Write a method with parameters and a return value
- Explain void, return, out parameters and optional parameters
- Replace repeated code with a small helper method
- Validate a method's inputs before doing arithmetic with them

**Before you start**

- [L008 Variables and data types](Academy-L008-Variables-and-data-types)
- [L011 Boolean logic and conditionals](Academy-L011-Boolean-logic-and-conditionals)
- [L013 Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections)


## In plain English

A **method** is a named block of code that does one job. You have already used methods without defining any: `Puts("hello")`, `player.ChatMessage("hi")` and `string.Join(", ", names)` are all calls to methods somebody else wrote. Now you write your own.

Why bother? Imagine your plugin has five chat commands and each one starts with the same four lines that check the player's permission. If you copy those lines five times and later change the permission wording, you must find and change five places, and you will miss one. If those four lines live in one method called `HasUse`, you change them once.

A method has four parts:

- A **return type**: what kind of answer it gives back. `bool` means yes or no, `int` means a whole number, `string` means text. The special word **`void`** means "gives nothing back; it only does something".
- A **name**, written in PascalCase by convention (`StackCount`, not `stackcount`).
- A list of **parameters** in parentheses: the inputs it needs, each with a type and a name. When you call the method you pass **arguments**, the real values that fill those parameters. Parameters are the empty boxes in the method's definition; arguments are what you put in them.
- A **body** in braces: the code that runs. A method with a non-void return type must end every path with **`return`** followed by a value of that type.

Here is the smallest useful example: a method that turns an amount of an item into the number of full stacks.

*Fragment, not a complete file:*

```csharp
private int FullStacks(int amount, int stackSize)
{
    return amount / stackSize;
}
```

`int` at the start is the return type. `FullStacks` is the name. `amount` and `stackSize` are parameters. Calling `FullStacks(2500, 1000)` gives back 2, because whole-number division throws away the remainder.

In Oxide there is one more thing you should know. Some of your methods have special names or special tags above them, and Oxide calls them for you. A method named `Init`, `OnPlayerConnected` or `Unload` is a **hook**: Oxide calls it when something happens. A method with `[ChatCommand("name")]` above it runs when a player types the command. Methods you name yourself, such as `FullStacks`, run only when your own code calls them.

You will build a plugin with a stack calculator command, three helper methods and a method that returns a result through an `out` parameter. The next lesson, [Classes, objects and inheritance](Academy-L016-Classes-objects-and-inheritance), explains what the class around all these methods really is.

## Compatibility and framework notes

This lesson targets both Oxide and Carbon. Methods, parameters and return values are plain C# and identical everywhere. The example plugin uses the Oxide-style form (`namespace Oxide.Plugins`, class inheriting `RustPlugin` on one line, no constructor), which Carbon is expected to load as well.

The differences are only in the console commands and folders: `oxide/plugins` and `oxide.grant` on Oxide, `carbon/plugins` and `c.grant` on Carbon.

> **Note:** Academy guidance, inferred rather than published by Oxide or Carbon: use the classic method forms in this lesson (regular bodies, `out` parameters, optional parameters). Avoid the newest conveniences such as tuple returns until you have confirmed what your server's compiler and runtime support, because Rust plugins run on a .NET Framework 4.x library.

> **Unverified:** Game members such as `BasePlayer` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

All code is source-reviewed only: not compiled, not executed, not runtime-qualified.

## Step by step

1. Create a file named exactly `StackMath.cs`. The class inside is `StackMath`.
2. Paste the complete example below and save.
3. Copy it into `oxide/plugins` (Oxide) or `carbon/plugins` (Carbon). The commands are shown after this list.
4. Wait for the console to report the plugin `StackMath` version `1.0.0`.
5. Grant the permission: on Oxide `oxide.grant user YourName stackmath.use`, on Carbon `c.grant user YourName stackmath.use`.
6. In game, type `/stacks 2500`, then `/stacks 2500 500`, then `/stacks 0`, `/stacks -5`, `/stacks 99999999` and `/stacks abc` and read each reply.

On Windows (PowerShell):

```powershell
Copy-Item .\StackMath.cs C:\rustserver\oxide\plugins\StackMath.cs
```

On Ubuntu (bash):

```bash
cp ./StackMath.cs /home/rust/server/oxide/plugins/StackMath.cs
```

`C:\rustserver` and `/home/rust/server` are placeholders: replace them with your own server folder. If you do not have a development server yet, [Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer) shows where the installer puts the plugin folder.

## Complete example

Oxide-style plugin, save as `StackMath.cs`.

**StackMath.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("StackMath", "WildCat Studio", "1.0.0")]
    [Description("Teaches methods with a stack calculator for item amounts.")]
    public class StackMath : RustPlugin
    {
        private const string UsePermission = "stackmath.use";
        private const int DefaultStackSize = 1000;
        private const int MaxAmount = 1000000;

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        [ChatCommand("stacks")]
        private void StacksCommand(BasePlayer player, string command, string[] args)
        {
            if (!HasUse(player))
            {
                return;
            }

            if (args.Length == 0)
            {
                Reply(player, "Usage: /stacks <amount> [stack size]");
                return;
            }

            int amount;
            if (!TryReadNumber(args[0], MaxAmount, out amount))
            {
                Reply(player, $"Amount must be a whole number from 1 to {MaxAmount}.");
                return;
            }

            int stackSize = DefaultStackSize;
            if (args.Length > 1 && !TryReadNumber(args[1], MaxAmount, out stackSize))
            {
                Reply(player, $"Stack size must be a whole number from 1 to {MaxAmount}.");
                return;
            }

            Reply(player, Describe(amount, stackSize));
        }

        // Returns true when the player may use the plugin. Tells them when not.
        private bool HasUse(BasePlayer player)
        {
            if (permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                return true;
            }

            Reply(player, "You do not have permission to use this command.");
            return false;
        }

        // void: does something, returns nothing.
        private void Reply(BasePlayer player, string message)
        {
            player.ChatMessage(message);
        }

        // Returns true and fills 'value' when the text is a whole number from 1 to max.
        private bool TryReadNumber(string text, int max, out int value)
        {
            if (!int.TryParse(text, out value))
            {
                value = 0;
                return false;
            }

            if (value < 1 || value > max)
            {
                value = 0;
                return false;
            }

            return true;
        }

        // Rounds up: 2500 items in stacks of 1000 need 3 stacks.
        private int StackCount(int amount, int stackSize)
        {
            return (amount + stackSize - 1) / stackSize;
        }

        // 'stackSize' is validated by the caller, so it is never zero here.
        private string Describe(int amount, int stackSize = DefaultStackSize)
        {
            int full = amount / stackSize;
            int rest = amount % stackSize;
            int total = StackCount(amount, stackSize);
            return $"{amount} items in stacks of {stackSize}: {full} full stack(s), {rest} left over, {total} slot(s) needed.";
        }
    }
}
```

## How the code works

**Constants.** `DefaultStackSize` and `MaxAmount` are `const` values: they are named numbers that never change. Naming them keeps "1000" from appearing in several places with different meanings.

**`StacksCommand`** is the handler for the chat command. Its first line, `if (!HasUse(player)) { return; }`, calls a helper. `!` means "not", and a bare `return;` in a `void` method ends the method early. The whole permission check, including the refusal message, now lives in one method.

**`HasUse`** returns a `bool`. Every path through it ends in a `return`: `true` when the player has the permission, otherwise it replies and returns `false`. If you forgot the final `return false;` the compiler would refuse the file, saying that not all code paths return a value.

**`Reply`** is a `void` method. It exists so the exact way of sending a message is written once. If you later want every reply to carry a prefix, you change one line.

**`TryReadNumber`** shows an **out parameter**. A method normally returns one value. Sometimes you want two: "did it work?" and "what is the number?". The method returns the yes/no as its normal return value and hands the number back through `out int value`. The caller writes `out amount`, and after the call `amount` holds whatever the method assigned. The rule is that the method must assign every `out` parameter before it returns on every path, which is why `value = 0;` appears before each `return false;`. This is the same shape as `int.TryParse`, which the method uses internally. The name starting with `Try` is a C# habit meaning "this will not throw an error; it tells you if it failed".

**`StackCount`** returns an `int`. Adding `stackSize - 1` before dividing makes whole-number division round up instead of down.

**`Describe`** has an **optional parameter**: `int stackSize = DefaultStackSize` means the caller may leave it out and the default is used. Optional parameters must come last. It also shows methods calling other methods (`StackCount`), which is how larger plugins are built from small pieces.

**Where the checks happen.** Notice that `StackCount` and `Describe` do not re-check that `stackSize` is positive; the command validated it earlier through `TryReadNumber`. A comment says so. That is a design choice: check at the edge where player input enters, then trust the values inside.

**Note on `args[1]`.** The code `args.Length > 1 && !TryReadNumber(args[1], ...)` uses `&&`, which stops evaluating as soon as the left side is false. So `args[1]` is only read when it exists.

## Expected behavior

If the plugin loads, the console should name `StackMath` and version `1.0.0`. For a player with the permission:

- `/stacks`: the usage line.
- `/stacks 2500`: a line saying 2500 items in stacks of 1000 need 2 full stacks, 500 left over, 3 slots.
- `/stacks 2500 500`: 5 full stacks, 0 left over, 5 slots.
- `/stacks 0`, `/stacks -5`, `/stacks 99999999` and `/stacks abc`: the "must be a whole number from 1 to 1000000" message, and nothing in the console.

A player without the permission sees only the permission refusal.

## Common mistakes

- **Missing `return`.** A method returning `bool` or `int` must return on every path. The compiler error says "not all code paths return a value".
- **Returning in a `void` method.** `return true;` inside a `void` method is an error. Use plain `return;`.
- **Mixing up parameters and arguments.** The names in the method definition are the parameters; the values at the call are the arguments. Order matters: `Describe(500, 1000)` is not `Describe(1000, 500)`.
- **Forgetting `out` at the call.** `TryReadNumber(args[0], MaxAmount, amount)` fails; write `out amount`.
- **Not assigning an out parameter.** The compiler reports that the out parameter must be assigned before control leaves the method.
- **Integer division surprises.** `5 / 2` is `2`, not `2.5`, when both sides are `int`.
- **Dividing by zero.** `amount / 0` throws a `DivideByZeroException` for integers.
- **Writing a method inside another method.** Methods belong inside the class, side by side, not nested.
- **Naming a hook wrongly.** `onplayerconnected` or a different parameter list is simply a normal method that Oxide never calls. Hook names and parameter lists must match exactly.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| "Not all code paths return a value" | A branch of a non-void method ends without `return` | Add the missing `return` |
| "The out parameter must be assigned before control leaves the current method" | An `out` parameter not set on some path | Assign it before every `return` |
| "No overload for method takes N arguments" | Wrong number of arguments at the call | Compare the call with the method's parameter list |
| Plugin not loaded | File name is not `StackMath.cs` or class line was split | Rename the file; keep the class declaration on one line |
| Command does nothing | Permission not granted or the plugin did not compile | Run the grant command and check the console for compile errors |
| Hook method never runs | The name or parameters differ from the hook's definition | Copy the hook signature from the hooks reference exactly |

## Security considerations

A method is only as safe as the values it is given. Here is a naive version of the calculator that trusts the player:

*Fragment, not a complete file:*

```csharp
[ChatCommand("stacks")]
private void StacksCommand(BasePlayer player, string command, string[] args)
{
    int amount = int.Parse(args[0]);
    int stackSize = int.Parse(args[1]);
    player.ChatMessage((amount / stackSize).ToString());
}
```

It is unsafe for several reasons. A missing argument throws an index error. Text that is not a number throws a format error. `/stacks 10 0` divides by zero. A huge value such as `2000000000` can make `amount + stackSize - 1` exceed the largest `int` and silently wrap around to a negative number, giving a nonsense answer. Anyone on the server can type these, as often as they like. Beyond the errors, think ahead: if this method were later changed to give items, "nonsense numbers" would become "unlimited items".

The safe version validates once at the edge with `TryReadNumber`: it requires an argument, a real number, a minimum of 1 and a maximum of one million. After that, the helpers can rely on sane values. Keep the same habit when you write methods that give items or change health: validate the amount, check the permission, and refuse politely.

A second point: `HasUse` is a method, so a new command added later can forget to call it. A missing call is a missing permission check. When you add a command, treat "call `HasUse` first" as part of the template.

## Performance considerations

- **Calling a method is cheap.** Do not avoid helpers to save time; a clear helper costs almost nothing. Readability is worth far more.
- **What a method does matters.** A hook such as `OnPlayerConnected` runs on the main thread, and every call a hook makes adds to its time. A helper that loops over every player, called from a hook that fires many times per second, adds up quickly.
- **Do not repeat expensive work.** If a method computes the same value on every call (for example building a long string), compute it once and keep it in a field.
- **Avoid creating objects in hot methods.** Each `new List<...>()` or string concatenation inside a method called every tick creates garbage the server must clean. Commands typed by players are not hot paths; frequently fired hooks are.
- **Return early.** Checking cheap conditions first and returning (as `HasUse` and the argument checks do) saves work on calls that will be refused anyway.

## Practice exercises

1. **Easy.** Add a method `int Percent(int part, int whole)` that returns `part * 100 / whole`. Call it from a new command `/percent <part> <whole>` after validating both numbers.
2. **Easy.** Change `Describe` so the default stack size is 500 by editing only the constant, and confirm that `/stacks 2000` follows it.
3. **Medium.** Write `bool IsFull(int amount, int stackSize)` that returns true when `amount` is an exact multiple of `stackSize`, and use it in `Describe` to add the words "perfect fit" to the message.
4. **Medium.** Write a method `string Plural(int count, string word)` that returns `"1 stack"` for one and `"3 stacks"` for others. Use it so the output no longer says `stack(s)`.
5. **Harder.** Write `bool TryReadTwo(string[] args, out int a, out int b)` that validates two arguments in one call and use it to simplify `StacksCommand`. Think about what each `out` should be when the method returns false.

## Exercise solutions

<details>
<summary>Solution 1</summary>

*Fragment, not a complete file:*

```csharp
private int Percent(int part, int whole)
{
    return part * 100 / whole;
}
```

`whole` must not be zero. `TryReadNumber` already refuses values below 1, so using it for both arguments means zero never reaches `Percent`. With the 1,000,000 limit, `part * 100` stays far below the largest `int`.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
private const int DefaultStackSize = 500;
```

`StacksCommand` starts `stackSize` at `DefaultStackSize`, so one edit changes the behaviour. This is why named constants are better than repeating a number.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
private bool IsFull(int amount, int stackSize)
{
    return amount % stackSize == 0;
}
```

In `Describe`, append `IsFull(amount, stackSize) ? " Perfect fit." : ""` to the text. The `%` operator gives the remainder, and a remainder of zero means an exact fit.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
private string Plural(int count, string word)
{
    return count == 1 ? $"{count} {word}" : $"{count} {word}s";
}
```

Use `Plural(full, "full stack")` and `Plural(total, "slot")`. The `? :` form picks one of two values based on a condition.

</details>


<details>
<summary>Solution 5</summary>

*Fragment, not a complete file:*

```csharp
private bool TryReadTwo(string[] args, out int a, out int b)
{
    a = 0;
    b = 0;
    if (args.Length < 2)
    {
        return false;
    }

    return TryReadNumber(args[0], MaxAmount, out a) && TryReadNumber(args[1], MaxAmount, out b);
}
```

Both outputs are set to 0 first, so every path assigns them. When the method returns false the caller must ignore the values.

</details>


## Knowledge check

**Question:** What does the word `void` mean in a method's definition?

- The method returns zero
- The method returns nothing
- The method cannot take parameters
- The method is private

<details>
<summary>Show the answer</summary>

**Answer:** The method returns nothing

`void` is used when a method only performs an action and gives no value back.

</details>


**Question:** What is the difference between a parameter and an argument?

- There is no difference
- A parameter is in the definition; an argument is the real value passed at the call
- A parameter is always a number
- An argument is only used with `out`

<details>
<summary>Show the answer</summary>

**Answer:** A parameter is in the definition; an argument is the real value passed at the call

Parameters are the named inputs of a method; arguments fill them when the method is called.

</details>


**Question:** In `TryReadNumber(text, max, out value)`, what must the method do with `value`?

- Read it before the call
- Assign it on every path before returning
- Leave it unchanged
- Return it twice

<details>
<summary>Show the answer</summary>

**Answer:** Assign it on every path before returning

An `out` parameter must be assigned by the method before it returns.

</details>


**Question:** Why does the example validate player input in the command instead of inside every helper?

- Check once where untrusted input enters, then helpers can rely on sane values
- Helpers cannot contain `if` statements
- Validation is optional in C#
- Commands run faster that way

<details>
<summary>Show the answer</summary>

**Answer:** Check once where untrusted input enters, then helpers can rely on sane values

Validating at the edge keeps the checks in one place and keeps helpers simple.

</details>


## Further reading

- [Method parameters: ref, out, in, params (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/keywords/method-parameters): precise rules for `out` and other parameter kinds.
- [Named and optional arguments (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/programming-guide/classes-and-structs/named-and-optional-arguments): optional parameters and passing arguments by name.
- [Object-oriented C# (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/object-oriented/): where methods fit inside classes.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): naming, input validation and keeping hooks light.
- [Oxide plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle): which hook methods Oxide calls and when.


---

← [L014 Dictionaries](Academy-L014-Dictionaries) | [L016 Classes, objects and inheritance](Academy-L016-Classes-objects-and-inheritance) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
