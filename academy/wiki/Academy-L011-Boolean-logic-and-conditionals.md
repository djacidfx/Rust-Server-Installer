[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L011 Boolean logic and conditionals

| | |
| --- | --- |
| Module | 2 · C# fundamentals |
| Level | Beginner |
| Time | About 35 minutes |
| Framework | General |

**What you will learn**

- Combine true and false values with && (and), || (or) and ! (not)
- Write if, else if and else chains and read them top to bottom
- Use a classic switch statement with break and default
- Explain short-circuit evaluation and use it to avoid errors
- Write a default-deny permission check that fails safely

**Before you start**

- [L010 Mathematical and comparison operators](Academy-L010-Mathematical-and-comparison-operators)


## In plain English

Up to now your plugin ran the same lines every time. A plugin becomes useful when it can **decide**: let this player use the command but not that one, send a warning only when health is low, behave differently on a PvP server and a PvE server. Deciding in C# is done with **conditionals**, which look at a **Boolean** value (named after the mathematician George Boole). A Boolean is either `true` or `false`, and its type in C# is `bool`.

You already created Booleans in the last lesson: `health < 20f` is a Boolean expression. You can also store a Boolean in a variable (`bool isLow = health < 20f;`) or receive one from a method (`player.IsConnected`).

**Combining Booleans.** Three operators join and flip them:

- `&&` is **and**: true only if both sides are true. `true && false` is `false`.
- `||` is **or**: true if at least one side is true. `true || false` is `true`.
- `!` is **not**: it flips true to false and back. `!true` is `false`.

Rust example: "the player may use the kit if they have the permission **and** they are not already in a fight" is `hasPermission && !inCombat`.

**Choosing a path.** The `if` statement runs a block only when its condition is true:

*Fragment, not a complete file:*

```csharp
if (health < 20f)
{
    player.ChatMessage("You are badly hurt.");
}
else if (health < 60f)
{
    player.ChatMessage("You are wounded.");
}
else
{
    player.ChatMessage("You are healthy.");
}
```

The computer tests the conditions from the top and runs **only the first block whose condition is true**, then skips the rest. The final `else` catches everything that did not match. The parentheses around the condition are required. The braces around the blocks are technically optional for a single statement, but always write them: leaving them out is a classic source of bugs when someone later adds a second line.

**Choosing from a list of fixed values.** When you compare one value against many exact options, `switch` is tidier than a long chain of `else if`:

*Fragment, not a complete file:*

```csharp
switch (mode)
{
    case "pvp":
        player.ChatMessage("Players can damage each other.");
        break;
    case "pve":
        player.ChatMessage("Only the environment is dangerous.");
        break;
    default:
        player.ChatMessage("Unknown mode.");
        break;
}
```

Each `case` section must end with `break`, `return`, `throw` or `goto`. C# has no silent fall-through from one section into the next, unlike some other languages. `default` runs when nothing else matched.

**A short two-way choice.** The **conditional operator** (also called the ternary operator because it has three parts) picks between two values: `condition ? valueIfTrue : valueIfFalse`. For example, `string label = isLow ? "low" : "ok";`.

## Compatibility and framework notes

Conditionals are plain C#, so everything is identical on Oxide and Carbon. The example is an Oxide-style plugin (`namespace Oxide.Plugins`, `RustPlugin`). It uses the Oxide permission API: `permission.RegisterPermission(name, this)` in `Init()` and `permission.UserHasPermission(player.UserIDString, name)`. On Carbon, the same Oxide-style calls are expected to work for plugins loaded from `carbon/plugins`; Carbon also offers its own `[Permission]` attribute, which is not used here and does not exist on Oxide.

For the permission to be usable by a player, an administrator grants it from the server console. On Oxide:

```text
oxide.grant user <player name or id> logictour.use
```

On Carbon, the command is `c.grant user <player name or id> logictour.use`. Oxide and Carbon cannot be installed on the same server, so you will only use one of them.

Conservative C# for this lesson: use the classic `switch` statement with `case "text":` labels and `break`. Avoid the **switch expression** (`mode switch { "pvp" => ..., _ => ... }`, C# 8), **relational patterns** such as `case < 0:` (C# 9) and logical patterns with `and`, `or` and `not`. They need newer compilers and the Oxide/Carbon documents do not publish a list of allowed syntax. This is Academy guidance (inferred), not a rule from Oxide or Carbon. The classic forms work with every C# version.

> **Unverified:** Game members such as `player.health` and `player.IsConnected` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

#### 1. Create the file

Create `LogicTour.cs`. The file name must equal the class name. Paste the code from Complete example and save.

#### 2. Copy it to the plugin folder

On Windows (PowerShell):

```powershell
Copy-Item .\LogicTour.cs C:\rustserver\oxide\plugins\
```

On Ubuntu (bash):

```bash
cp LogicTour.cs ~/rustserver/oxide/plugins/
```

Use your own server folder, and `carbon/plugins` on Carbon. This step needs a server with Oxide or Carbon installed; [lesson L019](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer) builds one. Until then you can still read the code and the explanations.

#### 3. Try the commands without the permission

Join the server and type `/condition`. This command needs no permission and describes your health with an `if` chain. Then type `/mode pvp`. You should be refused, because you do not yet have the `logictour.use` permission.

#### 4. Grant the permission

In the server console, grant yourself the permission, using your own name or Steam ID. On Oxide:

```text
oxide.grant user YourName logictour.use
```

On Carbon:

```text
c.grant user YourName logictour.use
```

#### 5. Try again

Now `/mode pvp`, `/mode pve`, `/mode creative` and `/mode banana` should each reply differently, and `/mode` alone shows usage.

#### 6. Revoke and retest

Revoke with `oxide.revoke user YourName logictour.use` (Carbon: `c.revoke ...`) and confirm that `/mode` is refused again. A permission check you have never seen fail is a permission check you have not tested.

## Complete example

**LogicTour.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("Logic Tour", "Your Name", "1.0.0")]
    [Description("Shows if, else, switch, && || ! and a permission check")]
    public class LogicTour : RustPlugin
    {
        private const string UsePermission = "logictour.use";

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        // An if / else if / else chain. No permission needed: it only describes the caller.
        [ChatCommand("condition")]
        private void ConditionCommand(BasePlayer player, string command, string[] args)
        {
            float health = player.health;

            string text;
            if (health < 20f)
            {
                text = "badly hurt";
            }
            else if (health < 60f)
            {
                text = "wounded";
            }
            else
            {
                text = "healthy";
            }

            bool isLow = health < 20f;
            string advice = isLow ? "Heal now." : "No action needed.";

            player.ChatMessage("You are " + text + ". " + advice);
        }

        // A switch, protected by a permission check that denies by default.
        [ChatCommand("mode")]
        private void ModeCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            // && stops at the first false, so args[0] is only read when args is not empty.
            bool hasMode = args.Length > 0 && args[0].Length > 0;
            if (!hasMode)
            {
                player.ChatMessage("Usage: /mode <pvp|pve|creative>");
                return;
            }

            string mode = args[0].ToLowerInvariant();

            switch (mode)
            {
                case "pvp":
                    player.ChatMessage("PvP: players can damage each other.");
                    break;
                case "pve":
                    player.ChatMessage("PvE: only the environment is dangerous.");
                    break;
                case "creative":
                case "build":
                    player.ChatMessage("Creative: build freely.");
                    break;
                default:
                    player.ChatMessage("Unknown mode '" + mode + "'. Use pvp, pve or creative.");
                    break;
            }
        }

        // Combining conditions with && || !
        [ChatCommand("kitcheck")]
        private void KitCheckCommand(BasePlayer player, string command, string[] args)
        {
            bool hasPermission = permission.UserHasPermission(player.UserIDString, UsePermission);
            bool isHurt = player.health < 100f;
            bool isConnected = player.IsConnected;

            bool mayHeal = isConnected && hasPermission && isHurt;
            bool needsHelp = !hasPermission || !isConnected;

            player.ChatMessage("May heal: " + mayHeal + ". Needs help: " + needsHelp + ".");
        }
    }
}
```

## How the code works

**The permission constant and `Init`.** `private const string UsePermission = "logictour.use";` stores the permission name once, so every check uses the identical text. The name starts with the lower-case plugin name and a dot (`logictour.`), which is the Oxide convention; otherwise Oxide logs a "Missing plugin name prefix" warning. `Init()` runs when the plugin loads and calls `permission.RegisterPermission(UsePermission, this)`. Registering tells Oxide the permission exists so administrators can grant it. The word `this` means "this plugin".

**`ConditionCommand` and the chain.** `string text;` declares a variable without a value. Exactly one of three branches runs, and each assigns `text`, so the compiler knows `text` always has a value by the time it is used. Then `bool isLow = health < 20f;` stores a comparison result. `isLow ? "Heal now." : "No action needed."` is the conditional operator. Read it aloud as "is it low? then this, otherwise that".

**The permission gate in `ModeCommand`.** `permission.UserHasPermission(player.UserIDString, UsePermission)` returns a `bool`. The `!` flips it, so the `if` body runs when the player does **not** have the permission, sends a refusal and `return`s, which leaves the method immediately. Everything after the gate is only reachable by permitted players. This is the pattern **guard clause**: deal with the bad cases first, return early, and keep the main work unindented below.

**Short-circuit evaluation.** In `args.Length > 0 && args[0].Length > 0`, C# evaluates the left side first. If it is `false`, the whole `&&` is already `false`, so the right side is **never evaluated**. That is what makes the expression safe: `args[0]` is only touched when at least one argument exists. Reverse the two halves and a bare `/mode` crashes with an `IndexOutOfRangeException`. The same rule applies to `||`: if the left side is `true`, the right side is skipped.

**The switch.** `args[0].ToLowerInvariant()` normalises capitals so `PVP` and `pvp` match. The `switch (mode)` compares the string against each `case`. Two labels, `case "creative":` and `case "build":`, share one section, a feature C# allows when the first label has no statements. Every section ends in `break`. `default` handles anything else and echoes the unknown text back. (Echoing player text is covered under Security.)

**`KitCheckCommand`.** Three Booleans are combined. `isConnected && hasPermission && isHurt` is true only when all three are true. `!hasPermission || !isConnected` is true when either is missing. When you mix `&&` and `||` in one expression, `&&` binds tighter (it is evaluated first), exactly as `*` binds tighter than `+`. Add parentheses whenever a reader might doubt it.

## Expected behavior

If the plugin loads, you should see the following.

- `/condition` replies with one of `badly hurt`, `wounded` or `healthy` plus advice that depends on health.
- Without the permission, `/mode pvp` replies `You do not have permission to use this command.` and nothing else.
- After granting `logictour.use`, `/mode pvp` replies with the PvP line; `/mode PVE` works the same way; `/mode build` gives the creative line; `/mode banana` gives the unknown-mode line; `/mode` alone shows usage.
- `/kitcheck` replies with two words `True` or `False`. A fully healthy player with the permission should see `May heal: False`, because `isHurt` is false.
- After revoking the permission, `/mode` should be refused again.
- If the permission name were missing the plugin prefix, you would see an Oxide warning at load.

## Common mistakes

| Mistake | Symptom | Fix |
| --- | --- | --- |
| `if (a = b)` | Compile error | Use `==` to compare. |
| Leaving the variable out of one side of a combined test, such as a bare `< 10` after `x > 5` | Compile error | Write each part as a full comparison, for example `x > 5` and `x < 10`. |
| Using and where or was meant, or the reverse | The command works for nobody, or for everybody | Say the rule aloud in words, then translate it. Test both true and false cases. |
| `else if` ladder in the wrong order, such as `health < 60f` tested before `health < 20f` | The strict case never runs, because the looser test matches first | Order from most specific to least specific. |
| Missing `break` in a `case` | Compile error: control cannot fall through | End the section with `break` or `return`. |
| Missing `default` | Silent no-op for unexpected values | Add a `default` that tells the player what is allowed. |
| Reading `args[0]` before checking `args.Length` | `IndexOutOfRangeException` | Check length first, with `&&` or an earlier `if`. |
| Braces left off an `if` and a second line added | The second line always runs | Always use braces. |
| Comparing strings with `==` without normalising capitals | `PVP` is rejected | Use `ToLowerInvariant()` or `StringComparison.OrdinalIgnoreCase`. |
| Registering `"use"` as a permission | Oxide warns about a missing prefix | Prefix with the plugin name: `logictour.use`. |
| Permission granted but not working | Check refused | Confirm the exact name with the `oxide.show` console command (Carbon: `c.show`); see the Oxide commands page. |

## Troubleshooting

**You granted the permission but `/mode` still refuses you.** Check the spelling of the permission: `logictour.use`. Check that you granted it to the right player (name or ID) and that you did not grant it to a group you are not in. The `oxide.show` console command (Carbon: `c.show`) lists permissions and groups; check the Oxide commands page for its exact arguments. Also confirm that the plugin finished loading; a compile error elsewhere means `Init` never ran and the permission was never registered.

**"Use of unassigned local variable `text`".** One branch of your chain does not assign it. Add a final `else`, or give the variable a starting value.

**Every `/mode` falls through to `default`.** Print the value with `Puts(mode)` to see what the switch really received. A leading or trailing space is a common cause; call `Trim()` on the text first.

**An `if` seems to ignore its condition.** Look for a stray semicolon, as in `if (x > 5);`. That semicolon is an empty statement, so the block below always runs. Compilers warn about this; read warnings.

**Both `if` and `else` seem to run.** They are probably two separate `if` statements instead of one chain. Check that the second begins with `else if`.

## Security considerations

Conditionals are where access control lives, so mistakes here are security bugs. The simplest example is a command that must be restricted.

**Naive version:**

*Fragment, not a complete file:*

```csharp
// Unsafe: no permission check, and it trusts a display name.
[ChatCommand("givekit")]
private void GiveKit(BasePlayer player, string command, string[] args)
{
    if (player.displayName == "Admin" || args.Length == 0)
    {
        GiveKitTo(player);
    }
}
```

**Why it is unsafe.** Players choose their own display names, so anyone can rename themselves "Admin". The `||` makes it worse: with no arguments the second half is `true`, so the kit is given to everyone who types the bare command. A single wrong operator has granted access to every player.

**Safer version:** check a real permission, deny by default, and return early.

*Fragment, not a complete file:*

```csharp
[ChatCommand("givekit")]
private void GiveKit(BasePlayer player, string command, string[] args)
{
    if (!permission.UserHasPermission(player.UserIDString, UsePermission))
    {
        return;
    }

    // Only permitted players reach this line.
    GiveKitTo(player);
}
```

Rules to keep:

- **Default deny.** Start from "no" and open the door for specific cases. Code shaped as "block the known bad people" always has a gap.
- **Put the permission check first** in every command and in every callback that performs a privileged action. Do not rely on a menu hiding the button.
- **Never decide access from text a player controls**, such as the display name or chat text. Use permissions or the player's Steam ID.
- **Do not echo unvalidated text** back into chat. The example's `default` branch prints the typed mode. Because the value passed through `ToLowerInvariant` and is short here, the risk is small, but in a real plugin trim and cap the length, as shown in the strings lesson.
- **Test the negative case.** After you write a permission check, test with a player who lacks the permission and confirm refusal. Revoke the permission from yourself to do so.
- **Fail closed on errors.** If a lookup throws or returns something unexpected, treat it as "no permission", never as "allowed".

## Performance considerations

- `if`, `switch` and the Boolean operators are almost free. Do not rewrite readable conditions to save nanoseconds.
- Short-circuiting is also a performance tool: put the **cheap** test first and the **expensive** test second, such as `isConnected && ExpensiveSearch()`. The expensive call only runs when the cheap check passes.
- A `switch` on a string compares text; for a command called once per player action that is fine. For something fired on every game tick, prefer comparing integers or enum values (covered in the lesson on enums), because they are faster and typo-proof.
- Hooks fire often. A hook that starts with a quick guard such as `if (player == null) return;` and then returns early for players you do not care about keeps the main thread free. The main thread also runs the game, so slow conditionals in busy hooks are felt by everyone.
- Avoid calling the same method repeatedly in a chain of `else if` tests. Store the result in a local variable once.

## Practice exercises

1. **Three tiers.** Add `/hunger` that treats a fake value of 30 as an example `int` and replies "starving" below 20, "hungry" below 60, otherwise "fed". Then change the number and test all three cases. (Easy)

2. **Truth table.** For `a && b`, `a || b` and `!a && b`, write a table with all four combinations of `a` and `b`. Check your table with `Puts` lines. (Easy)

3. **Weekday switch.** Add `/day <number>` with a classic `switch` over an `int`: 1 to 5 reply "work day", 6 and 7 reply "weekend" (sharing sections), anything else replies "not a day". Reject non-numbers first. (Medium)

4. **Permission pair.** Register a second permission, `logictour.admin`. Make `/resetmode` require **both** permissions, and tell the player which one is missing. (Medium)

5. **Fix the logic.** The condition `if (player.IsConnected || hasPermission)` guards a reward. Explain what is wrong and write the correct line, then write a second version that also refuses players with health at or below 0. (Harder)

## Exercise solutions

<details>
<summary>Solution 1</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("hunger")]
private void HungerCommand(BasePlayer player, string command, string[] args)
{
    int hunger = 30;   // example value; change it to test each branch

    if (hunger < 20)
    {
        player.ChatMessage("starving");
    }
    else if (hunger < 60)
    {
        player.ChatMessage("hungry");
    }
    else
    {
        player.ChatMessage("fed");
    }
}
```

With 30, the first test fails and the second passes, so you see "hungry".

</details>


<details>
<summary>Solution 2</summary>

- a false, b false: `a && b` is false, `a || b` is false, `!a && b` is false.
- a false, b true: `a && b` is false, `a || b` is true, `!a && b` is true.
- a true, b false: `a && b` is false, `a || b` is true, `!a && b` is false.
- a true, b true: `a && b` is true, `a || b` is true, `!a && b` is false.

`!a && b` is `(!a) && b`, because `!` binds tighter than `&&`.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("day")]
private void DayCommand(BasePlayer player, string command, string[] args)
{
    int day;
    if (args.Length == 0 || !int.TryParse(args[0], out day))
    {
        player.ChatMessage("Usage: /day <number>");
        return;
    }

    switch (day)
    {
        case 1:
        case 2:
        case 3:
        case 4:
        case 5:
            player.ChatMessage("work day");
            break;
        case 6:
        case 7:
            player.ChatMessage("weekend");
            break;
        default:
            player.ChatMessage("not a day");
            break;
    }
}
```

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
private const string AdminPermission = "logictour.admin";

// In Init():
// permission.RegisterPermission(AdminPermission, this);

[ChatCommand("resetmode")]
private void ResetModeCommand(BasePlayer player, string command, string[] args)
{
    if (!permission.UserHasPermission(player.UserIDString, UsePermission))
    {
        player.ChatMessage("Missing permission: " + UsePermission);
        return;
    }
    if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
    {
        player.ChatMessage("Missing permission: " + AdminPermission);
        return;
    }

    player.ChatMessage("Mode reset.");
}
```

Remember to register the new permission in `Init()`, or administrators cannot grant it.

</details>


<details>
<summary>Solution 5</summary>

With `||`, a connected player passes even without the permission, and a player with the permission passes even when not connected. The reward should need both conditions:

*Fragment, not a complete file:*

```csharp
if (player.IsConnected && hasPermission)
{
    // reward
}
```

Second version:

*Fragment, not a complete file:*

```csharp
if (player.IsConnected && hasPermission && player.health > 0f)
{
    // reward
}
```

Say the rule in plain words first ("connected and allowed and alive"); the operators then follow.

</details>


## Knowledge check

**Question:** What is the result of `true && false`?

- `true`
- `false`
- An error
- `null`

<details>
<summary>Show the answer</summary>

**Answer:** `false`

`&&` is true only when both sides are true.

</details>


**Question:** Why is `args.Length > 0 && args[0] == "x"` safe when `args` is empty?

- Because `args[0]` is never null
- Because the compiler adds a check
- Because `&&` short-circuits: when the left side is false, the right side is never evaluated
- Because empty arrays contain an empty string

<details>
<summary>Show the answer</summary>

**Answer:** Because `&&` short-circuits: when the left side is false, the right side is never evaluated

Short-circuit evaluation skips the right-hand side when the answer is already known.

</details>


**Question:** What must every `case` section in a classic C# `switch` end with?

- A semicolon only
- `break`, `return`, `throw` or `goto`
- The word `end`
- Nothing, as C# falls through automatically

<details>
<summary>Show the answer</summary>

**Answer:** `break`, `return`, `throw` or `goto`

C# does not allow silent fall-through from one section into the next.

</details>


**Question:** A command should be usable only by players who have a permission. Which design is safest?

- Allow everyone unless their name is on a block list
- Check that `displayName` equals "Admin"
- Check the permission first, return immediately if missing, and run the privileged code only after
- Hide the command from the help list

<details>
<summary>Show the answer</summary>

**Answer:** Check the permission first, return immediately if missing, and run the privileged code only after

Default-deny with an early return fails safely, while names and hidden commands can be faked or discovered.

</details>


**Question:** Which switch form should you avoid in conservative plugin code?

- The classic `switch` with `case "x":` and `break`
- The switch expression with `=>` arms, introduced in C# 8
- Sections that share several `case` labels
- A `default` section

<details>
<summary>Show the answer</summary>

**Answer:** The switch expression with `=>` arms, introduced in C# 8

The switch expression needs a newer language version than the .NET Framework default; the classic statement works everywhere.

</details>


## Further reading

- [Selection statements: if, else and switch](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/statements/selection-statements): the official reference, including the no-fall-through rule and case guards.
- [Oxide: Permissions (developers)](https://docs.oxidemod.com/guides/developers/permissions): how plugins register and check permissions on Oxide.
- [Oxide: Permissions (server owners)](https://docs.oxidemod.com/guides/owners/permissions): how administrators grant and revoke permissions to users and groups.
- [Oxide: Plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): the conventions behind permission naming and gating features.
- [C# version history](https://learn.microsoft.com/en-us/dotnet/csharp/whats-new/csharp-version-history): shows which switch and pattern features are newer than the classic forms.

Next: [Loops](Academy-L012-Loops).


---

← [L010 Mathematical and comparison operators](Academy-L010-Mathematical-and-comparison-operators) | [L012 Loops](Academy-L012-Loops) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
