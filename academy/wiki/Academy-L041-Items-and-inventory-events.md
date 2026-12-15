[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L041 Items and inventory events

| | |
| --- | --- |
| Module | 5 · Hooks and game events |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Name the main item and inventory hooks and what each one receives
- Tell a "before" hook that can cancel from an "after" hook that only notifies
- Write a hook that returns null for "no opinion" and a non-null value to cancel a pickup
- Keep a hook that runs on every inventory change fast enough for a busy server

**Before you start**

- [L036 Finding and interpreting hook documentation](Academy-L036-Finding-and-interpreting-hook-documentation)
- [L037 Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle)
- [L040 Damage and combat events](Academy-L040-Damage-and-combat-events)


## In plain English

An **item** in Rust is anything a player can carry: a rifle, a stack of wood, a bandage. An **inventory** is a set of **containers**, which are the slots where items sit: the main backpack, the belt (the hotbar), the worn clothing slots, and also boxes, furnaces and other storage in the world. Whenever the game moves an item into a container, out of a container, onto the ground or into someone's hands, it announces the event to the server mod. Those announcements are **hooks**: named moments in the game's code where Oxide (or Carbon) calls the methods in your plugin that carry the same name and take the same kinds of parameters. If you have not read the lesson on reading hook documentation, start with [Finding and interpreting hook documentation](Academy-L036-Finding-and-interpreting-hook-documentation).

There are two families of hook, and the difference matters a great deal:

- A **notification hook** runs after something has happened. Your plugin can look, log or react, but it cannot undo what already happened. `OnItemAddedToContainer` and `OnItemRemovedFromContainer` are of this kind.
- A **cancellable hook** runs before the game finishes the action. Your method can return a value, and for most such hooks any non-null return stops the action. `CanMoveItem` and `OnItemPickup` are of this kind. **Null** is the C# word for "no value at all"; returning null (or returning nothing from a `void` method) means "I have no opinion, carry on".

This lesson covers the item hooks that the sources used for this course confirm: `OnItemAddedToContainer`, `OnItemRemovedFromContainer`, `CanMoveItem`, `CanAcceptItem`, `OnItemAction`, `OnItemUse`, `OnItemPickup`, `OnItemDropped`, `OnMaxStackable`, `OnLoseCondition`, `OnActiveItemChange` and `OnActiveItemChanged`. You will not use all of them; the goal is to know that they exist, which ones are cheap and which ones are expensive, and how to write one safely. At the end you will build a small plugin that logs when watched items enter an inventory and refuses to let players pick up a banned item from the ground. The same ideas appear again in [the item blacklist project](Academy-P19-Item-blacklists).

One more idea before the details: items have a **short name**, a lower-case identifier such as `rifle.ak` or `wood`. Plugins compare short names rather than display names because short names do not change with the player's language.

## Compatibility and framework notes

This lesson targets **Oxide-style plugins** (the `namespace Oxide.Plugins` dialect) and is expected to load on Carbon too, because Carbon runs Oxide-style source plugins. The hook names, parameter lists and return rules below come from the Oxide hook documentation as analysed in the Academy the sources used for this course.

- **Same on both:** the plugin source, the hook method names and the Oxide-style registration of hooks. Carbon describes itself as applying hooks dynamically, so that only the hooks your plugins implement fire (a self-description, not independently measured).
- **Different or unknown:** the Oxide documentation does not mark any hook as having a Carbon equivalent, and the sources used for this course did not check each of these hooks against Carbon's own hook reference. Before you rely on a hook on Carbon, look it up in Carbon's hook reference (linked in Further reading).

> **Unverified:** Whether every hook in this lesson exists with an identical signature in Carbon was not checked. Treat Carbon support as "expected, confirm before shipping".

> **Unverified:** Game members such as `Item.info.shortname`, `Item.amount`, `ItemContainer`, `WorldItem` and `BasePlayer.displayName` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

Hook signatures are version-sensitive: Rust updates monthly and Facepunch can rename or change game code. The parameter lists below are a December 2026 snapshot. If your server prints a "hook not found" style warning or your method never runs, re-read the hook page for your Oxide version.

## Step by step

You will create the plugin file `ItemWatch.cs`, load it on a test server and watch the console.

#### Step 1: Pick a folder

Plugins live in the plugin folder under your server's root. On Oxide the folder is `oxide/plugins`. On Carbon it is `carbon/plugins`. Use a test server, not your live one.

#### Step 2: Create the file

Create a file called exactly `ItemWatch.cs`. The Oxide loader requires the file name to equal the class name, so a file named `itemwatch.cs` or `Item Watch.cs` would not match the class `ItemWatch`. Paste in the complete example from the next section.

#### Step 3: Copy it into the server

On Windows (PowerShell), from the folder that holds your file:

```powershell
Copy-Item .\ItemWatch.cs C:\rustserver\oxide\plugins\ItemWatch.cs
```

On Ubuntu (bash):

```bash
cp ItemWatch.cs /home/rust/server/oxide/plugins/ItemWatch.cs
```

The two paths are examples; use your own server folder. On Carbon replace `oxide` with `carbon`.

#### Step 4: Watch the console

Oxide watches the plugin folder and compiles a new or changed file by itself. Look at the server console (or the latest file in the `oxide/logs` folder) for a line showing the plugin loaded, or for a compile error with a line number. If you want to reload by hand, type `oxide.reload ItemWatch` in the server console (Carbon: `c.reload ItemWatch`).

#### Step 5: Trigger the hooks

Join the test server. Give yourself a watched item, move it between your backpack and belt, drop it, and try to pick up the banned item from the ground. Read the console after each action and compare it with the "Expected behavior" section.

## Complete example

This is an original plugin for Oxide-style loading. Item short names are placed in two sets (a **set** is a collection that holds each value once and answers "do you contain this?" very quickly). The plugin logs when a watched item enters a container and cancels the pickup of banned items from the ground.

**ItemWatch.cs** (complete file)

```csharp
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("Item Watch", "WildCat Studio", "1.0.0")]
    [Description("Logs watched items entering containers and blocks pickup of banned items.")]
    public class ItemWatch : RustPlugin
    {
        // Short names of items we want to hear about. Confirm names in game.
        private readonly HashSet<string> watched = new HashSet<string>
        {
            "rifle.ak",
            "explosive.timed"
        };

        // Items that players may not pick up from the ground.
        private readonly HashSet<string> blockedPickups = new HashSet<string>
        {
            "explosive.timed"
        };

        // After hook: runs every time an item is inserted into any container.
        private void OnItemAddedToContainer(ItemContainer container, Item item, BasePlayer sourcePlayer)
        {
            // Hot hook: leave as early as possible.
            if (item == null || item.info == null)
            {
                return;
            }

            if (!watched.Contains(item.info.shortname))
            {
                return;
            }

            string who = sourcePlayer != null ? sourcePlayer.displayName : "the server";
            Puts($"Watched item {item.info.shortname} x{item.amount} entered a container (source: {who}).");
        }

        // Before hook: a non-null return cancels the pickup.
        private object OnItemPickup(Item item, BasePlayer player, WorldItem instance)
        {
            if (item == null || item.info == null || player == null)
            {
                return null;
            }

            if (!blockedPickups.Contains(item.info.shortname))
            {
                return null;
            }

            player.ChatMessage("You are not allowed to pick that item up.");
            Puts($"Blocked pickup of {item.info.shortname} by {player.displayName}.");
            return false;
        }
    }
}
```

This file is source-reviewed only: it has not been compiled, executed or runtime-qualified.

## How the code works

**`using System.Collections.Generic;`** at the top makes the `HashSet<string>` type available. A `using` line tells the compiler which library namespaces to search for type names.

**`namespace Oxide.Plugins { ... }`** wraps the plugin. Oxide expects Oxide-style plugins to live in this block-style namespace. Never write `namespace uMod.Plugins` for a Rust server; the Oxide compiler rejects it.

**`[Info("Item Watch", "WildCat Studio", "1.0.0")]`** is an **attribute**: a label in square brackets that gives information to the loader. The three values are the plugin's title, its author and its version. `[Description(...)]` adds a one-line description.

**`public class ItemWatch : RustPlugin`** declares the plugin. The whole declaration sits on one line and ends in a base type whose name ends in `Plugin`, which is what the Oxide loader looks for. The class name equals the file name. There is no constructor (a **constructor** is a special method that runs when an object is created; Oxide plugins use `Init()` instead).

**The two `HashSet<string>` fields** are the plugin's rules. The words `private readonly` mean "only this class can see it, and the field can never be pointed at a different set after creation". The comparison `watched.Contains(item.info.shortname)` is fast no matter how many names the set holds.

**`OnItemAddedToContainer`** is a notification hook, so it returns `void` (nothing). The table in the sources used for this course gives `ItemContainer container, Item item, BasePlayer sourcePlayer` and states that `sourcePlayer` may be null, which is why the code tests `sourcePlayer != null` before reading `displayName`. The first lines check for null again: a hook that runs this often must never throw an error on an unexpected value. The `$"..."` text is **string interpolation**: the parts inside braces are replaced by values.

**`OnItemPickup`** is a cancellable hook, so its return type is `object`, a type that can hold anything, including nothing. Returning `null` means "no objection". Returning `false` is a non-null value, so the pickup is cancelled. the sources used for this course are explicit that for this hook "any non-null" cancels: returning `true` would cancel too, which surprises beginners who read `true` as "allow".

### The hooks you did not use

| Hook | Signature | What a return does |
|---|---|---|
| `OnItemRemovedFromContainer` | `void (ItemContainer container, Item item, BasePlayer sourcePlayer)` | Nothing; runs after removal. |
| `CanMoveItem` | `object (Item item, PlayerInventory playerLoot, ItemContainerId targetContainer, int targetSlot, int amount, ItemMoveModifier modifier)` | Non-null cancels the move. |
| `CanAcceptItem` | `object (ItemContainer container, Item item, int targetPos, BasePlayer player)` | Return an `ItemContainer.CanAcceptResult` value; other types are ignored. |
| `OnItemAction` | `object (Item item, string action, BasePlayer player)` | Non-null cancels the item action (drop, consume and so on). |
| `OnItemUse` | `object (Item item, int amountToConsume)` | Return an `int` to replace the amount consumed; it does not cancel. |
| `OnItemDropped` | `void (Item item, BaseEntity entity)` | Nothing; after the drop. |
| `OnMaxStackable` | `object (Item item)` | Return an `int` as the maximum stack size. |
| `OnLoseCondition` | `void (Item item, ref float amount)` | Change `amount` to change durability loss. |
| `OnActiveItemChange` | `object (BasePlayer player, Item oldItem, ItemId newItemId)` | Non-null cancels. |
| `OnActiveItemChanged` | `void (BasePlayer player, Item oldItem, Item newItem)` | Nothing; after. |

Notice the pattern from the sources used for this course: present tense (`OnActiveItemChange`) runs before and can cancel; past tense (`OnActiveItemChanged`) runs after and only notifies. That is a reading of the data rather than a published rule, so check each hook page. Note too that three different return rules appear in this one table: "non-null cancels", "return a typed value to replace something" and "return a specific result type". [Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts) explains why this matters.

## Expected behavior

If the plugin loads, you should see the plugin listed as loaded in the console. After that:

- When a `rifle.ak` or `explosive.timed` enters any container (including when you join with one, since the game inserts items into your containers), you should see a console line beginning "Watched item".
- When you walk up to a dropped `explosive.timed` and try to pick it up, you should receive the chat message "You are not allowed to pick that item up", the item should stay on the ground, and the console should show "Blocked pickup".
- Items not in the sets should produce no output at all.

If you see nothing, go through the troubleshooting section. Exact timing, and whether a given action reaches `OnItemPickup` (as opposed to some other route such as looting a container), depends on the game version and is not claimed here.

## Common mistakes

- **Wrong file name.** The file must be `ItemWatch.cs` to match the class `ItemWatch`. Symptom: the plugin does not load and the console complains about the class or file name. Fix: rename the file or the class so they match exactly, including capitalisation.
- **Class declaration split across lines.** Writing `public class ItemWatch` on one line and `: RustPlugin` on the next can stop the loader finding the main class. Keep it on one line.
- **Wrong parameter types.** A hook runs only when your method's name and parameter types match what the game passes. `OnItemAddedToContainer(Item item)` is not the same hook. Symptom: no error, but the method never runs. Fix: copy the signature from the hook page.
- **Returning `true` to "allow".** For `OnItemPickup` any non-null value cancels. Return `null` to allow.
- **Forgetting that after-hooks cannot cancel.** Returning `false` from `OnItemAddedToContainer` does nothing because the item is already inside. Use `CanMoveItem` or `CanAcceptItem` to stop an insertion beforehand.
- **Assuming `sourcePlayer` is never null.** Items created by the server, for example when a box spawns its loot, have no source player. Always test for null.
- **Reading the wrong word.** `OnPlayerWounded` is not a hook and neither is `OnItemPicked`. Use only names found in the hook index.

## Troubleshooting

- **The plugin does not appear in the loaded list.** Look for a compile error in the console; fix the first one listed, because later errors are often caused by it. Check braces, semicolons and the namespace line.
- **Compile error mentioning a type such as `WorldItem` or `ItemContainer`.** These types come from the game's assemblies. A server without the expected assemblies, or a game update that renamed a type, produces this. Open the hook page for your version and compare the parameter types.
- **The hook never fires.** Check that the plugin actually loaded, that the method name is spelled exactly like the hook, and that the parameters match. Reload with `oxide.reload ItemWatch` (Carbon: `c.reload ItemWatch`) and repeat the action.
- **The console is flooded.** A hook such as `OnItemAddedToContainer` runs for every inventory change, including world loot spawning. If you log without filtering, the log grows quickly. Keep the early return for unwatched items.
- **A hook was removed after a game update.** Re-read the hook documentation; items hooks are version-sensitive.

## Security considerations

Anything a player does with an inventory is player-controlled input as far as your plugin is concerned. Players can move items quickly, repeatedly and in combinations you did not imagine.

**Naive version.** The following fragment tries to stop a banned item being moved by checking only one hook and trusting what it sees:

*Fragment, not a complete file:*

```csharp
// NAIVE: refuses every move of this item for everyone, and still misses other routes.
private object CanMoveItem(Item item, PlayerInventory playerLoot, ItemContainerId targetContainer, int targetSlot, int amount, ItemMoveModifier modifier)
{
    if (item.info.shortname == "explosive.timed")
    {
        return false;
    }
    return null;
}
```

This is unsafe for three reasons. First, it throws an error if `item` or `item.info` is null, and an exception inside a hook that runs on every move can spam the console and slow the server. Second, it blocks the move for everyone, including administrators you wanted to exempt, because there is no permission check. Third, it covers one route only: items can reach an inventory by crafting, looting, being given by another plugin or being picked up from the ground, and each route uses different hooks. A rule such as "players may not hold this item" cannot be enforced by one hook.

**Safer version.** Check for null, compare short names against a set, exempt a permission (see [Permission registration](Academy-L045-Permission-registration)), and enforce the rule at each route you care about, as `OnItemPickup` does in the complete example. When you cancel, tell the player why with a chat message, because a silent cancel looks like a bug and invites repeated attempts. Never grant items inside these hooks without a limit, since a hook that fires per inventory change can create runaway loops: giving an item inside `OnItemAddedToContainer` triggers `OnItemAddedToContainer` again.

Also treat logs as data you must protect: item events include player names and, if you add them, Steam IDs. Do not write secrets or webhook addresses to the log.

## Performance considerations

the sources used for this course classify these item hooks as **hot** (run very often): `OnItemAddedToContainer`, `OnItemRemovedFromContainer`, `CanMoveItem`, `CanAcceptItem`, `OnMaxStackable` and `OnLoseCondition`. This ranking is inferred from where the hooks are placed in the game code, not measured, but the consequence is practical.

- **Subscribe only to what you need.** Oxide calls only hooks that a plugin implements, so leaving out an unused hook method costs nothing.
- **Return early.** Do the cheapest test first, as the example does with `Contains`.
- **No allocation in the hot path.** Avoid building lists, using LINQ (a feature for querying collections that creates temporary objects) or creating strings you will throw away. The `$"..."` line in the example runs only after the cheap filter has passed.
- **No logging per event** unless the event is rare by construction.
- **No file or web access** inside these hooks. Everything runs on the server's main thread (the single thread that also runs the game), so a slow hook delays every player.
- **`OnMaxStackable`** is called whenever a stack size is evaluated, so a lookup there must be a dictionary read and nothing more.

## Practice exercises

1. **Add a third watched item.** Add `"wood"` to `watched`, reload the plugin and join the server. Describe what you see in the console, and explain why this is a poor item to watch.
2. **Notify on removal.** Add an `OnItemRemovedFromContainer` method with the signature from the table that logs watched items leaving a container. Reuse the same `watched` set.
3. **Count, do not print.** Replace the `Puts` in `OnItemAddedToContainer` with a counter of how many watched items entered a container since the plugin loaded, and print the counter once when the plugin unloads (use the `Unload()` hook from [Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle)).
4. **Exempt a group.** Plan (in words and pseudocode, since permissions come in the next lessons) how `OnItemPickup` should skip the block for administrators. Say which permission name you would register and where.
5. **Review a hook list.** For each of `OnItemUse`, `OnMaxStackable`, `CanAcceptItem` and `OnItemAction`, write the kind of return value it expects. Check your answer against the table.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add the line `"wood",` inside the `watched` initialiser (mind the comma between entries and no comma after the last). After reloading, the console should print a line for every stack of wood that enters any container, including each time a tree gives you wood. It is a poor choice because gathering produces many small insertions, which floods the log and costs time in a hot hook. Prefer rare, interesting items.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
private void OnItemRemovedFromContainer(ItemContainer container, Item item, BasePlayer sourcePlayer)
{
    if (item == null || item.info == null)
    {
        return;
    }

    if (!watched.Contains(item.info.shortname))
    {
        return;
    }

    Puts($"Watched item {item.info.shortname} left a container.");
}
```
It returns `void` because it is a notification hook, and it uses the same early-return structure.

</details>


<details>
<summary>Solution 3</summary>

Add a field `private int enteredCount;`, replace the `Puts` line with `enteredCount++;`, and add:

*Fragment, not a complete file:*

```csharp
private void Unload()
{
    Puts($"Watched items entered containers {enteredCount} times while loaded.");
}
```
The counter is reset every time the plugin reloads, because the field lives in memory only. Saving counters between reloads needs data files, covered later in the Academy.

</details>


<details>
<summary>Solution 4</summary>

Register a permission in `Init()`, for example `itemwatch.bypass`, using `permission.RegisterPermission("itemwatch.bypass", this)`. At the top of `OnItemPickup`, after the null checks, add: if `permission.UserHasPermission(player.UserIDString, "itemwatch.bypass")` then `return null`. The prefix `itemwatch.` matches the lower-case plugin name, which is the convention Oxide enforces with a warning. The next lessons cover each call in detail.

</details>


<details>
<summary>Solution 5</summary>

`OnItemUse`: return an `int` to replace the amount consumed (it does not cancel). `OnMaxStackable`: return an `int` as the maximum stack size. `CanAcceptItem`: return an `ItemContainer.CanAcceptResult` value (other types are ignored). `OnItemAction`: any non-null value cancels the action. Four hooks, three different rules.

</details>


## Knowledge check

**Question:** Which statement about `OnItemAddedToContainer` is correct?

- Returning `false` stops the item entering the container.
- It runs after the item is inserted, so it can react but not cancel.
- It runs only for items a player picks up from the ground.
- It runs only when the plugin has a permission registered.

<details>
<summary>Show the answer</summary>

**Answer:** It runs after the item is inserted, so it can react but not cancel.

It is a notification hook placed after the insert. To stop an insert you need a before hook such as `CanAcceptItem` or `CanMoveItem`.

</details>


**Question:** In `OnItemPickup`, what does returning `true` do?

- Allows the pickup explicitly.
- Cancels the pickup, because any non-null return cancels.
- Gives the player a second copy of the item.
- Nothing; only `false` is read.

<details>
<summary>Show the answer</summary>

**Answer:** Cancels the pickup, because any non-null return cancels.

The hook checks for non-null, not for a boolean. Return `null` for "no objection".

</details>


**Question:** Why must the body of `OnMaxStackable` be extremely cheap?

- Because it can only run once per server start.
- Because plugins cannot use sets inside it.
- Because it is called whenever a stack size is evaluated, which happens very often.
- Because it runs on a background thread.

<details>
<summary>Show the answer</summary>

**Answer:** Because it is called whenever a stack size is evaluated, which happens very often.

Frequent hooks multiply any slowness. Hooks run on the main thread, so a slow hook delays the whole server.

</details>


**Question:** What should a plugin do when `sourcePlayer` in `OnItemAddedToContainer` is null?

- Throw an error so the server logs it.
- Handle it, because the server itself can insert items with no player involved.
- Assume the item is cheating.
- Cancel the insert.

<details>
<summary>Show the answer</summary>

**Answer:** Handle it, because the server itself can insert items with no player involved.

the sources used for this course state that `sourcePlayer` may be null. Dereferencing it would raise an error.

</details>


## Further reading

- [Oxide hook index](https://docs.oxidemod.com/hooks/index): the official list of hooks grouped by category; look up each item hook here for your version.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): a short official introduction to how hooks run and how a return value can block an action.
- [OnEntityTakeDamage hook page](https://docs.oxidemod.com/hooks/entity/OnEntityTakeDamage): an example of how a generated hook page lists variants and return behaviour.
- [Carbon hook reference](https://carbonmod.gg/references/hooks/): Carbon's own hook list, to check whether a hook exists on Carbon before relying on it.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): conventions on null checks, performance and permissions that apply to hook code.


---

← [L040 Damage and combat events](Academy-L040-Damage-and-combat-events) | [L042 Building and entity events](Academy-L042-Building-and-entity-events) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
