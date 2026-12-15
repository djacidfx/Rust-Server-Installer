[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L044 Hook return values and plugin conflicts

| | |
| --- | --- |
| Module | 5 · Hooks and game events |
| Level | Intermediate |
| Time | About 45 minutes |
| Framework | Oxide |

**What you will learn**

- State the real propagation rule - every plugin runs, the last non-null return wins
- Explain when Oxide logs a hook conflict warning and when it does not
- Recognise the three return patterns - non-null cancels, a bool is honoured, a typed value replaces
- Write hooks that return null unless they have a deliberate opinion

**Before you start**

- [L036 Finding and interpreting hook documentation](Academy-L036-Finding-and-interpreting-hook-documentation)
- [L040 Damage and combat events](Academy-L040-Damage-and-combat-events)
- [L041 Items and inventory events](Academy-L041-Items-and-inventory-events)
- [L042 Building and entity events](Academy-L042-Building-and-entity-events)
- [L043 Gathering and crafting events](Academy-L043-Gathering-and-crafting-events)


## In plain English

When something happens in the game, such as a player trying to mount a horse, Oxide runs a **hook**: it looks through every loaded plugin for a method with the matching name and parameter types and calls each one. Each method may hand back a **return value**, a piece of information passed back to whoever called the method. A method that is declared `void` returns nothing. A method declared `object` may return `null`, meaning "no value at all", or any other value such as `true`, `false`, a number or an item.

So far you have seen hooks used one plugin at a time. A real server runs dozens of plugins, and several may implement the same hook. That raises three questions this lesson answers precisely, using the Academy the sources used for this course on how Oxide's plugin manager behaves:

1. **Which plugin's answer counts when several answer?** The rule is: Oxide runs the method in **every** plugin that implements the hook, in order. It does *not* stop at the first plugin that returns something. When all have run, the call returns the value of the **last plugin that returned a non-null value**. A `null` return, or a `void` method, means "no opinion" and never wins over a real answer.
2. **When does Oxide warn about a conflict?** Only when two or more plugins returned non-null values *and the values differ*. Value types such as numbers and booleans are compared by value; reference types such as strings and items are compared by identity (whether they are the very same object). The warning reads like `Calling hook X resulted in a conflict between the following plugins: ...` and lists each plugin with its value, finishing with the winner. Two plugins that both return `false` do not conflict.
3. **What does the game do with the final value?** That depends on the individual hook, not on Oxide. The game's own patched code looks at the final value and decides. There are three common patterns, and the next section names them.

The most important consequence is that "stopping" a hook is not done by the plugin chain halting. Every plugin still runs. The game decides, after the chain has finished, by looking at the final value.

## Compatibility and framework notes

This lesson targets **Oxide-style plugins**. The propagation and conflict rules come from Oxide's plugin manager (`PluginManager.CallHook` and its conflict logging, as recorded in the sources used for this course). They are specific to Oxide.

- **Carbon:** Carbon is a separate implementation. the sources used for this course does not record that Carbon combines return values or logs conflicts in the same way. Treat "last non-null wins" and the exact warning text as Oxide facts and check Carbon behaviour on your own server before relying on it.
- **Order:** the sources used for this course say plugins are called "in order" but do not state how that order is decided. Never write a plugin whose correctness depends on running before or after another plugin.
- **Covalence twins:** for some events Oxide calls both a Rust-specific hook and a game-agnostic one (for example `OnPlayerChat` then `OnUserChat`). A plugin that implements both is called twice, and the first non-null result from the Rust-specific hook wins over the game-agnostic result.

> **Unverified:** Whether Carbon logs a conflict message, and in what wording, was not checked in the sources used for this course.

> **Unverified:** Game members such as `BaseMountable`, `PlayerInventory`, `Item.info.shortname` and the item `shortname` strings come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

This lesson's task is to read and reason, then run a small experiment with one plugin.

#### Step 1: Learn the three patterns

the sources used for this course sorted about fifty hooks by what the game does with the final value:

1. **Non-null cancels.** Any non-null return, `true`, `false`, `0` or a string, cancels the action. `false` does not mean "allow". Examples: `CanMountEntity`, `CanBuild`, `OnPlayerAttack`, `OnItemPickup`, `OnEntityKill`.
2. **A bool is honoured.** The game checks `is bool`. `true` forces "allow", `false` forces "deny", and any non-bool is ignored. Examples: `CanWearItem`, `CanCraft`, `CanBeWounded`, `CanChangeGrade`, `CanNetworkTo`, `CanUseLockedEntity`.
3. **A typed value replaces something.** The game checks for a specific type and uses your value instead of its own. Examples: `OnItemUse` (an `int` replaces the amount consumed), `OnMaxStackable` (an `int` becomes the maximum stack size), `OnDispenserBonus` (an `Item` replaces the bonus item), `CanAcceptItem` (an `ItemContainer.CanAcceptResult`).

Some hooks are notifications only (`void`): `OnEntityDeath`, `OnItemAddedToContainer`, `OnPlayerConnected`. Their return value is not used at all.

#### Step 2: Create the experiment plugin

Create `ReturnPatterns.cs`, with the file name equal to the class name. On Windows (PowerShell):

```powershell
Copy-Item .\ReturnPatterns.cs C:\rustserver\oxide\plugins\ReturnPatterns.cs
```

On Ubuntu (bash):

```bash
cp ReturnPatterns.cs /home/rust/server/oxide/plugins/ReturnPatterns.cs
```

On Carbon use `carbon/plugins`. The paths are examples.

#### Step 3: Grant yourself the permission

The plugin registers `returnpatterns.admin`. Grant it to yourself from the server console. On Oxide:

```text
oxide.grant user <yourSteamId> returnpatterns.admin
```

On Carbon:

```text
c.grant user <yourSteamId> returnpatterns.admin
```

The next lessons explain these commands.

#### Step 4: Run the experiment

Type `/rplock` in chat to turn the restrictions on, try to mount a horse or a chair, then `/rplock` again to turn them off. Watch the chat and the console.

#### Step 5: Provoke a conflict (optional, on a test server)

Create a second plugin, `ReturnPatternsRival.cs`, that returns `true` from `CanMountEntity` while the first returns `false`. Because the values differ, Oxide should log a conflict message naming both plugins. If both return `false`, no message should appear. This is the behaviour recorded in the sources used for this course, written as an expectation. Notice that mounting is cancelled in both cases, because `CanMountEntity` cancels on any non-null value: the conflict warning is about two plugins disagreeing, not about the outcome changing.

## Complete example

**ReturnPatterns.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("Return Patterns", "WildCat Studio", "1.0.0")]
    [Description("Shows the three hook return patterns behind one admin toggle.")]
    public class ReturnPatterns : RustPlugin
    {
        private const string AdminPermission = "returnpatterns.admin";
        private const int LockedWoodStack = 500;

        private bool locked;

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
        }

        [ChatCommand("rplock")]
        private void CmdLock(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            locked = !locked;
            player.ChatMessage(locked ? "Restrictions are ON." : "Restrictions are OFF.");
        }

        // Pattern 1: any non-null return cancels. Null means "no opinion".
        private object CanMountEntity(BasePlayer player, BaseMountable entity)
        {
            if (!locked)
            {
                return null;
            }

            if (player != null)
            {
                player.ChatMessage("Mounting is disabled right now.");
            }

            return false;
        }

        // Pattern 2: a bool is honoured. Only deny when we mean it; never return true here
        // without a reason, because true forces "allow" over other plugins' denials.
        private object CanWearItem(PlayerInventory inventory, Item item, int targetSlot, BasePlayer player)
        {
            if (!locked || item == null || item.info == null)
            {
                return null;
            }

            if (item.info.shortname == "hazmatsuit")
            {
                return false;
            }

            return null;
        }

        // Pattern 3: an int replaces the maximum stack size. HOT hook: keep it tiny.
        private object OnMaxStackable(Item item)
        {
            if (!locked || item == null || item.info == null)
            {
                return null;
            }

            if (item.info.shortname == "wood")
            {
                return LockedWoodStack;
            }

            return null;
        }
    }
}
```

This file is source-reviewed only: it has not been compiled, executed or runtime-qualified.

## How the code works

**The frame.** A block-scoped `namespace Oxide.Plugins`, an `[Info]` attribute and the one-line class `public class ReturnPatterns : RustPlugin` with no constructor. The file name is `ReturnPatterns.cs`.

**`Init()`** is the earliest lifecycle method; Oxide calls it when the plugin loads. The plugin registers one permission there. The name starts with the lower-case plugin name and a dot, `returnpatterns.admin`, which is the convention (Oxide logs a warning "Missing plugin name prefix" if it is missing). More in [Permission registration](Academy-L045-Permission-registration).

**`/rplock`.** The chat command first checks `permission.UserHasPermission(player.UserIDString, AdminPermission)`. `UserIDString` is the player's Steam ID as text, which is what the permission system expects. If the player lacks the permission the method returns immediately, so nobody without the permission can flip the switch. The line `locked = !locked;` flips a **boolean** (a true/false value) using the `!` operator, which means "not".

**Pattern 1: `CanMountEntity`.** While `locked` is false the method returns `null`, which means no opinion, and the game proceeds. While locked it returns `false`. In this hook any non-null cancels, so `true` would have cancelled as well. The code sends a chat message because the game gives the player no explanation.

**Pattern 2: `CanWearItem`.** Here the game checks for a boolean. The method answers only for one item and otherwise returns `null`. The comment in the code is the key point: a plugin that returns `true` from a pattern-2 hook is not "staying out of the way"; it forces an allow, which can override another plugin's deliberate denial. Return `true` only when you really intend to override.

**Pattern 3: `OnMaxStackable`.** The game checks for an `int`. The method returns `500` for wood while locked. Returning a number of any other type, for example a `float`, would be ignored. Because the hook runs whenever a stack size is evaluated, the body is a few comparisons and no allocation.

### How the combination works, with two plugins

| Plugin A returns | Plugin B returns | Value the game sees | Warning logged? |
|---|---|---|---|
| `null` | `null` | `null` | No |
| `false` | `null` | `false` | No |
| `false` | `false` | `false` | No (same value) |
| `false` | `true` | `true` if B ran last, else `false` | Yes (different non-null values) |
| `true` | `false` | `false` if B ran last, else `true` | Yes |

The order in the last two rows is decided by Oxide, not by you. This is why you must not write plugins that depend on being first or last. The table shows what the plugin chain returns. What the game then does with `true` or `false` depends on the hook's pattern: for a pattern 1 hook such as `CanMountEntity` both values cancel, while for a pattern 2 hook such as `CanWearItem` `true` allows and `false` denies.

## Expected behavior

If the plugin loads and you hold the permission, `/rplock` should reply "Restrictions are ON." While locked you should be unable to mount seats or horses and should see "Mounting is disabled right now.", you should be unable to equip a hazmat suit, and wood stacks should be limited to the number in the code. Typing `/rplock` again should reply "Restrictions are OFF." and restore normal behaviour. A player without the permission should see "You do not have permission to use this command.".

If you add a rival plugin that returns a different non-null value from `CanMountEntity`, you should see a console warning beginning "Calling hook CanMountEntity resulted in a conflict between the following plugins". Exact formatting can differ between Oxide versions. Existing stacks that are already larger than a lowered maximum may behave in ways the sources used for this course do not describe; test on a throwaway server.

## Common mistakes

- **Believing the first plugin wins.** Every plugin runs; the last non-null return wins. A plugin cannot "block the rest".
- **Returning `false` to mean "allow".** In pattern 1 any non-null cancels, including `false`. The safe default is always `return null;`.
- **Returning `true` everywhere "to be safe".** In pattern 2 `true` forces allow and can undo other plugins' restrictions.
- **Returning the wrong type.** Returning `500f` from `OnMaxStackable` (a `float`) is ignored; the hook wants an `int`.
- **Depending on plugin order.** Order is not documented in the sources used for this course; a design that needs it will break.
- **Ignoring the conflict warning.** It tells you two plugins disagree about the same action; one of them is losing silently.
- **Forgetting the message.** Many cancel paths are silent to the player. Send your own `ChatMessage`.
- **Assuming a hook means the same on Carbon.** Check Carbon's reference.

## Troubleshooting

- **My `return false` has no effect.** Another plugin may have returned a non-null value after yours and won. Look for a conflict warning. If there is none, check the hook's pattern: if it is pattern 3, a `false` is not an `int` and is ignored.
- **Players are blocked and no plugin of mine returns anything.** Search for other plugins implementing the same hook. Read the files in the plugin folder and search them for the hook name.
- **A conflict warning appears on every action.** Two plugins return different values from the same hook. Remove or reconfigure one.
- **The hook never runs.** Check the name and parameter types against the hook index; a mismatch fails silently.
- **`/rplock` says "You do not have permission".** Grant the permission with the command in Step 3, then try again.

## Security considerations

A return value is a decision the game will obey. A plugin that returns a wrong value silently grants or removes abilities for every player.

**Naive version.** A plugin that "makes sure" players cannot be harmed by returning an answer from a damage hook without conditions:

*Fragment, not a complete file:*

```csharp
// NAIVE: always returns a non-null value.
private object OnEntityTakeDamage(BaseCombatEntity entity, HitInfo info)
{
    return false;   // cancels ALL damage to ALL entities for everyone
}
```

This is unsafe because any non-null return cancels damage, so the plugin turns off all combat, raiding and animal damage, probably not what the author intended, and it makes every other damage plugin lose. It is also a very hot hook, so the plugin costs time on every hit.

**Safer version.** Return `null` by default and a non-null value only for a narrow, deliberate condition, as the example does, and check permissions and null values before deciding. When two administrators write rules that overlap, a conflict warning is your signal to resolve them.

A second risk is **trusting another plugin's decision**: if your plugin allows an action by returning `true` from a bool hook, you also override restrictions meant for security, such as locks. Use `true` rarely and log why. Never return a value in order to hide an action from logs; that is concealment, not game design.

## Performance considerations

Every plugin implementing a hook is called every time the hook fires, so the cost is the sum over all plugins. The sources used for this course mark `OnMaxStackable`, `CanNetworkTo`, `OnPlayerInput`, `OnPlayerTick`, `OnEntityTakeDamage`, `OnPlayerAttack` and `OnItemAddedToContainer` as hot hooks. For these:

- Do not implement the hook unless you must; Oxide only calls hooks a plugin has.
- Make the first statement a null or flag check so the common case costs almost nothing, as `OnMaxStackable` does with `locked`.
- Do not allocate, log or look anything up in a list.
- Remember conflicts cost you in another way: the work of a losing plugin is wasted.

## Practice exercises

1. **Predict the value.** Plugin A returns `null`, plugin B returns `false`, plugin C returns `null` from `CanMountEntity`. What value does the game see, and is a conflict logged?
2. **Classify.** Put each hook in a pattern: `CanBuild`, `CanCraft`, `OnItemUse`, `OnEntityDeath`, `OnItemPickup`.
3. **Fix the bug.** A plugin returns `true` from `OnItemPickup` to "allow" pickups. What does it actually do, and how do you correct it?
4. **Add a safe branch.** Extend `CanWearItem` so that, in addition to the hazmat suit, it denies `"metal.facemask"` while locked. Keep the early return.
5. **Design a policy.** Two plugins both want to decide `CanMountEntity`. Explain in a short paragraph how you would combine their rules into one plugin so there is only one answer.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Every plugin runs. A and C return `null` (no opinion); B returns `false`. The game sees `false`. Only one plugin returned a non-null value, so no conflict is logged.

</details>


<details>
<summary>Solution 2</summary>

`CanBuild`: pattern 1 (non-null cancels). `CanCraft`: pattern 2 (a bool is honoured). `OnItemUse`: pattern 3 (an `int` replaces the consumed amount). `OnEntityDeath`: notification only, the return is unused. `OnItemPickup`: pattern 1 (non-null cancels).

</details>


<details>
<summary>Solution 3</summary>

Returning `true` is a non-null value, so it cancels the pickup. To allow, return `null`. The corrected body ends with `return null;` and returns a non-null value only for the items it means to block.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
if (item.info.shortname == "hazmatsuit" || item.info.shortname == "metal.facemask")
{
    return false;
}
```
Keep the line `if (!locked || item == null || item.info == null) return null;` first so the hook still exits quickly when nothing is locked. Confirm both short names in your game version.

</details>


<details>
<summary>Solution 5</summary>

Combine the rules in a single plugin that evaluates both conditions and returns one answer, or return `null` when neither applies. Alternatively, keep one plugin as the authority and have the other call it through a plugin reference (a later lesson). The aim is that exactly one plugin returns a non-null value for a given action, so there is nothing to conflict.

</details>


## Knowledge check

**Question:** Two plugins implement `CanMountEntity`. The first returns `false` and the second returns `null`. What happens?

- The second plugin is never called.
- Both run; the game sees `false` and no conflict is logged.
- A conflict is always logged.
- The first plugin is unloaded.

<details>
<summary>Show the answer</summary>

**Answer:** Both run; the game sees `false` and no conflict is logged.

Every plugin runs and the last non-null value wins. Only one non-null value exists, so nothing conflicts.

</details>


**Question:** When does Oxide log a hook conflict?

- Whenever two plugins implement the same hook.
- Whenever a hook returns false.
- When two or more plugins return non-null values that differ.
- Only when a plugin throws an error.

<details>
<summary>Show the answer</summary>

**Answer:** When two or more plugins return non-null values that differ.

Two plugins returning the same value (for example both `false`) do not conflict.

</details>


**Question:** What does returning `true` from `CanWearItem` do?

- It does nothing, `true` is ignored.
- It forces "allow", because this hook honours a bool, which can override other plugins' denials.
- It cancels the equip.
- It is the same as returning `null`.

<details>
<summary>Show the answer</summary>

**Answer:** It forces "allow", because this hook honours a bool, which can override other plugins' denials.

In pattern 2 `true` forces allow and `false` forces deny. Return `null` for no opinion.

</details>


**Question:** `OnMaxStackable` returns `500f` (a `float`). What does the game do?

- Uses 500 as the stack size.
- Ignores the value, because the hook expects an `int`.
- Crashes the server.
- Rounds up to 501.

<details>
<summary>Show the answer</summary>

**Answer:** Ignores the value, because the hook expects an `int`.

Pattern 3 hooks read a specific type; other types are ignored.

</details>


**Question:** What is the safest default return value for a hook that returns `object`?

- `false`
- `true`
- `null`
- `0`

<details>
<summary>Show the answer</summary>

**Answer:** `null`

`null` means no opinion and never overrides anything, while the other values are non-null and can cancel or force results.

</details>


## Further reading

- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): the short official introduction, including the example of returning null to allow and false to block.
- [Oxide hook index](https://docs.oxidemod.com/hooks/index): every hook's signature and its documented return behaviour; remember that the real effect can differ, as this lesson explains.
- [OnEntityTakeDamage hook page](https://docs.oxidemod.com/hooks/entity/OnEntityTakeDamage): shows a hook where a return value cancels damage.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): guidance on null checks, performance and permissions in published plugins.
- [Carbon hook reference](https://carbonmod.gg/references/hooks/): Carbon's own list; confirm behaviour there before assuming Oxide's rules apply.


---

← [L043 Gathering and crafting events](Academy-L043-Gathering-and-crafting-events) | [L045 Permission registration](Academy-L045-Permission-registration) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
