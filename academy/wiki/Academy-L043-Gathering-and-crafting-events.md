[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L043 Gathering and crafting events

| | |
| --- | --- |
| Module | 5 · Hooks and game events |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Name the gathering hooks and the crafting hooks and what each one receives
- Explain how OnDispenserGather lets a plugin change an item before the player receives it
- Write a bounded resource multiplier that cannot overflow or be abused
- Choose between OnItemCraft, CanCraft and OnItemCraftFinished for a given goal

**Before you start**

- [L036 Finding and interpreting hook documentation](Academy-L036-Finding-and-interpreting-hook-documentation)
- [L041 Items and inventory events](Academy-L041-Items-and-inventory-events)


## In plain English

**Gathering** is how players get raw resources: hitting a tree with a hatchet yields wood, hitting a rock yields stone and ore, picking up a hemp plant yields cloth. **Crafting** is how players turn those resources into new items using a blueprint, a recipe that lists the ingredients and the time it takes. Both are some of the most popular things to adjust on a modded server: "double gather rates" and "faster crafting" are among the most requested changes.

The game exposes these systems through **hooks**, named methods in your plugin that Oxide calls at specific moments if the method's name and parameter types match. The gathering and crafting hooks the Academy's research confirms are:

| Goal | Hook | Kind |
|---|---|---|
| A player hits a tree or rock and receives a resource | `OnDispenserGather` | Before the player receives it; can change or replace |
| Extra bonus item for finishing a tree or rock | `OnDispenserBonus` | Return an `Item` to replace the bonus item |
| Picking up a ground resource such as a mushroom or hemp seed pickup | `OnCollectiblePickup` | Before; non-null cancels |
| Picking a planted crop | `OnGrowableGather` | Before; non-null cancels |
| A craft is about to be queued | `OnItemCraft` | Before; see notes |
| Asking whether a craft is allowed | `CanCraft` | Question; a bool overrides |
| A craft finished | `OnItemCraftFinished` | After; notification |
| A craft was cancelled | `OnItemCraftCancelled` | After; notification |

A **resource dispenser** is the game's name for the part of a tree or rock that hands out resources. Each hit makes the dispenser create an **item** (a stack of wood, say) and give it to the player. The hook `OnDispenserGather` runs after the item has been created and before the player receives it, which is the place to change how much arrives. the sources used for this course record that if your method returns a non-null value, the game does *not* hand the item over itself and you are responsible for giving it out; if you return `null` after changing `item.amount`, the game carries on and gives the modified item. That second behaviour is how a simple multiplier is written. It is inferred from the injected code the sources used for this course describe, so confirm it on a test server before you trust it.

Two names that appear in guesses online do not exist: `OnCropGather` (use `OnGrowableGather`) and `OnPlayerWounded` (a different topic). Use only names found in the hook index.

This lesson ends with a plugin that multiplies wood, stone and ore yields by a fixed factor, with a hard cap, and logs finished crafts. It is the basis of [the resource multipliers project](Academy-P16-Resource-multipliers) and, for crafting, [the crafting speed project](Academy-P17-Crafting-speed-control).

## Compatibility and framework notes

This lesson targets **Oxide-style plugins**, expected to load on Carbon too since Carbon runs Oxide-style source plugins.

- **Same (expected):** hook names, signatures and the `null`-means-continue convention for the hooks below.
- **Carbon differences:** Carbon describes itself as applying hooks at runtime, only for hooks that loaded plugins use (a self-description), and has its own hook reference. The Oxide documentation marks no hook as Carbon-compatible.
- **Server rates:** many servers also have built-in gather and craft settings in the game's own server variables. Those are separate from plugins and are not covered by the sources used for this course, so this lesson says nothing about their names. If you also run a rate plugin, the two multiply each other.

> **Unverified:** Whether each hook in this lesson exists on Carbon with the same signature was not verified in the sources used for this course.

> **Unverified:** Game members such as `ResourceDispenser`, `Item.amount`, `Item.info.shortname`, `ItemCraftTask`, `ItemCrafter`, `ItemBlueprint` and `CollectibleEntity` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** the sources used for this course could not confirm the exact effect of returning `true` versus `false` from `OnItemCraft` for a player craft: the injected code checks whether the return is a bool, but which value allows is not recorded. This lesson therefore does not use a return from `OnItemCraft`.

## Step by step

#### Step 1: Write down the rule

"Wood, stone and metal ore gathered by a player are multiplied by 2, never producing more than 1,000 in one hit."

#### Step 2: Choose hooks

A yield change belongs in `OnDispenserGather`. A log of finished crafts belongs in `OnItemCraftFinished`, because that hook cannot cancel anything and so cannot break crafting.

#### Step 3: Create `ResourceBoost.cs`

Create the file in your editor and paste in the code from the next section. The file name must equal the class name. Copy it into the plugin folder. On Windows (PowerShell):

```powershell
Copy-Item .\ResourceBoost.cs C:\rustserver\oxide\plugins\ResourceBoost.cs
```

On Ubuntu (bash):

```bash
cp ResourceBoost.cs /home/rust/server/oxide/plugins/ResourceBoost.cs
```

For Carbon use the `carbon/plugins` folder. The paths are examples; use your own server's.

#### Step 4: Load it

Oxide compiles a new file automatically. Read the console for a load message or a compile error. Reload manually with `oxide.reload ResourceBoost` (Carbon: `c.reload ResourceBoost`).

#### Step 5: Gather and craft

Hit a tree with a hatchet and note how much wood arrives compared with an unmodded server. Craft a simple item such as a bandage and read the console.

## Complete example

**ResourceBoost.cs** (complete file)

```csharp
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("Resource Boost", "WildCat Studio", "1.0.0")]
    [Description("Multiplies selected gathered resources with a hard cap and logs finished crafts.")]
    public class ResourceBoost : RustPlugin
    {
        // How many times the base yield is multiplied.
        private const int Multiplier = 2;

        // Never hand out more than this many in one hit, whatever the multiplier.
        private const int MaxPerHit = 1000;

        // Short names of items that get the multiplier. Confirm names in game.
        private readonly HashSet<string> boosted = new HashSet<string>
        {
            "wood",
            "stones",
            "metal.ore"
        };

        // Runs when a tree or rock is about to give the player a resource.
        private object OnDispenserGather(ResourceDispenser dispenser, BasePlayer player, Item item)
        {
            if (player == null || item == null || item.info == null)
            {
                return null;
            }

            if (!boosted.Contains(item.info.shortname))
            {
                return null;
            }

            // Use long arithmetic so a large number cannot overflow an int.
            long boostedAmount = (long)item.amount * Multiplier;
            if (boostedAmount > MaxPerHit)
            {
                boostedAmount = MaxPerHit;
            }

            item.amount = (int)boostedAmount;

            // Returning null means "carry on": the game then gives the item as usual.
            return null;
        }

        // After a craft finishes: notification only, nothing can be cancelled here.
        private void OnItemCraftFinished(ItemCraftTask task, Item item, ItemCrafter crafter)
        {
            if (item == null || item.info == null)
            {
                return;
            }

            Puts($"Craft finished: {item.info.shortname} x{item.amount}.");
        }
    }
}
```

This file is source-reviewed only: it has not been compiled, executed or runtime-qualified.

## How the code works

**Namespace, attributes and class.** `namespace Oxide.Plugins { ... }`, `[Info(...)]`, `[Description(...)]` and the one-line `public class ResourceBoost : RustPlugin` are the standard Oxide frame. The file name is `ResourceBoost.cs`, equal to the class name, and the class has no constructor.

**Constants.** `Multiplier` and `MaxPerHit` are `const` values: numbers fixed at compile time. Giving them names turns "magic numbers" into documented rules. A later lesson moves them into a configuration file so an administrator can change them without editing code.

**The `boosted` set.** A `HashSet<string>` answers "is this short name in the list?" quickly. `wood`, `stones` and `metal.ore` are item short names; confirm them in your game version because a short name is part of the game's data.

**`OnDispenserGather`.** The signature `object OnDispenserGather(ResourceDispenser dispenser, BasePlayer player, Item item)` is the one in the sources used for this course. It returns `object` so it can return `null` (continue) or another value (stop the default giving). Line by line: the first `if` protects against missing values; the second skips items that are not in the boosted set. The multiplication is done in `long` (a larger whole-number type) because `int.MaxValue` is about 2.1 billion and a careless multiplier could wrap around into a negative number. Then the code caps the result at `MaxPerHit`, writes it back into `item.amount`, and returns `null`. Because the sources used for this course say a non-null return stops the game's default ownership and giving, returning `null` leaves the default in place, now with the larger amount.

**`OnItemCraftFinished`.** The signature `void OnItemCraftFinished(ItemCraftTask task, Item item, ItemCrafter crafter)` returns nothing. It is a notification hook: by the time it runs the item exists. The example logs one line per finished craft.

### Other hooks in the family

*Fragment, not a complete file:*

```csharp
// Before a player picks a collectible: non-null cancels.
private object OnCollectiblePickup(CollectibleEntity entity, BasePlayer player, bool eat)
{
    return null; // no opinion
}

// Before a planted crop is picked: non-null cancels.
private object OnGrowableGather(GrowableEntity plant, BasePlayer player, bool eat)
{
    return null; // no opinion
}

// Return an Item to replace the bonus item; null keeps the default.
private object OnDispenserBonus(ResourceDispenser dispenser, BasePlayer player, Item item)
{
    return null;
}

// A bool overrides the decision: true forces allow, false forces deny, null means no opinion.
private object CanCraft(ItemCrafter crafter, ItemBlueprint bp, int amount, bool free)
{
    return null;
}
```

Each of these returns `null` to take no part. In the sources used for this course `CanCraft` and `CanWearItem` are of the "bool is honoured, other types ignored" kind, `OnCollectiblePickup` and `OnGrowableGather` are "non-null cancels", and `OnDispenserBonus` is "return an `Item` to replace". Three hooks, three different rules; [Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts) is devoted to that.

## Expected behavior

If the plugin loads, you should see it listed as loaded. When you hit a tree, a rock or an ore node, you should receive roughly twice the usual amount of the boosted resources, never more than 1,000 from one hit. Items not in the set (for example sulfur ore) should be unchanged. When you finish a craft you should see a console line "Craft finished: ...". If you cancel a craft nothing is logged by this plugin, because it does not implement `OnItemCraftCancelled`.

The exact amounts depend on the game's base rates, the tool and any other plugin that changes gathering. These are expectations, not measured results.

## Common mistakes

- **Returning a non-null value by accident.** Writing `return true;` at the end of `OnDispenserGather` tells Oxide to stop the default giving, so the player receives nothing. Return `null` when you only changed the amount.
- **Multiplying `int` values without a cap.** An uncapped multiplier from a config typo (`Multiplier = 100000`) can create absurd stacks or integer overflow.
- **Boosting every item.** Without the `boosted` filter the multiplier would also touch every other resource that passes through the hook (for example sulfur ore or high-quality metal ore), not only the ones you chose.
- **Using a hook name that does not exist.** `OnCropGather` is not a hook; use `OnGrowableGather`. A misspelled hook compiles and never runs.
- **Trying to cancel crafting from `OnItemCraftFinished`.** It runs after the craft; use a before or question hook such as `CanCraft`.
- **Stacking two multiplier plugins.** Each multiplies the result of the other. Install one.
- **File name mismatch.** A file called `Resourceboost.cs` does not match the class `ResourceBoost`.

## Troubleshooting

- **No change in yield.** Confirm the plugin loaded, that the short names in `boosted` match the items in your game version, and that no other plugin returns a value from `OnDispenserGather` before or after yours (the next lesson explains how return values from several plugins combine).
- **Players get nothing.** Look for a stray `return true;` or `return false;` in your hook.
- **Compile error mentioning `ResourceDispenser` or `ItemCraftTask`.** The type names come from the game assemblies; a game update may have changed them. Compare with the hook page.
- **A conflict warning appears in the console.** Two plugins returned different non-null values from the same hook. See the next lesson.
- **Lag while gathering.** `OnDispenserGather` runs once per hit. Remove logging and allocation from it.

## Security considerations

Resource rates affect the economy of the whole server, so mistakes here are exploits.

**Naive version.** A plugin that lets a chat command set the multiplier:

*Fragment, not a complete file:*

```csharp
// NAIVE: any player can set the rate to anything.
[ChatCommand("rate")]
private void CmdRate(BasePlayer player, string command, string[] args)
{
    multiplier = int.Parse(args[0]);   // no permission check, no validation
}
```

This is unsafe for four reasons. There is no permission check, so every player can change the server's economy. There is no range check, so `2000000000` followed by a multiplication overflows. `int.Parse` throws an exception when the argument is missing or not a number. And the new value is trusted for every later gather.

**Safer version.** Keep the multiplier in a constant or in a configuration file only an administrator can edit; clamp it to a sensible range when it is loaded; multiply in `long` and cap per hit (as the example does). If you do need a command, require a permission ([Permission registration](Academy-L045-Permission-registration)), parse with `int.TryParse` and reject values outside, say, 1 to 10. Never let a value from a player or a web request reach `item.amount` unchecked.

Another abuse to consider is **duplication**: giving an item inside `OnItemAddedToContainer` or from a gather hook without a limit can cause loops. Keep hook bodies free of item creation unless you have thought through which hook fires next.

## Performance considerations

- `OnDispenserGather` is rated by the sources used for this course as "hot-ish": once per hit. Keep it to a set lookup and arithmetic. No logging.
- `OnItemCraftFinished` runs once per finished craft; a `Puts` there is acceptable on a test server, but on a busy server logging each craft creates a large log.
- `CanCraft` is a question hook; keep it cheap and return `null` as soon as the answer is "no opinion".
- Hooks run on the main thread, so no web requests or file writes inside them.
- Avoid creating items in these hooks; `ItemManager.CreateByName` allocates, and a cascade of created items triggers further item hooks (see [Items and inventory events](Academy-L041-Items-and-inventory-events)).

## Practice exercises

1. **Change the boost.** Set `Multiplier` to 3 and `MaxPerHit` to 500. For a base yield of 200, predict the amount received.
2. **Add an item.** Add `"sulfur.ore"` to the set. Explain why you should confirm the short name before relying on it.
3. **Log gathers.** Add a `Puts` to `OnDispenserGather` that names the player and item, then explain why you would remove it on a busy server.
4. **Cap check.** Write down what would happen if the code used `int` arithmetic and a multiplier of 3,000,000 on an item of 1,000.
5. **Choose a hook.** Pick the best hook for each: (a) double all hemp pickups, (b) forbid crafting of one item, (c) record when a craft finishes, (d) replace the bonus item of a tree.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Base yield 200 times 3 is 600, which exceeds `MaxPerHit`, so the cap applies and the player should receive 500.

</details>


<details>
<summary>Solution 2</summary>

Add `"sulfur.ore",` to the initialiser. Short names are part of the game's data and have changed between versions for some items, so check with the game or an item list before using one; a wrong name is not an error, it never matches and the item is silently not boosted.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
Puts($"{player.displayName} gathered {item.info.shortname} x{item.amount}.");
```
Place it after the `boosted` check. On a busy server this line runs once per hit, for every player; the log file grows quickly and the string work happens on the main thread.

</details>


<details>
<summary>Solution 4</summary>

`3,000,000 x 1,000 = 3,000,000,000`, which is larger than the biggest `int` (about 2,147,483,647). The result would wrap around to a negative number in unchecked arithmetic, giving a nonsense or negative `item.amount`. The `long` multiplication and the cap prevent it.

</details>


<details>
<summary>Solution 5</summary>

(a) Hemp pickups are collectibles or crops, so `OnCollectiblePickup` or `OnGrowableGather`; note that those hooks can only cancel, not scale, so a multiplier would have to give extra items itself. (b) `CanCraft`, returning `false` for that blueprint. (c) `OnItemCraftFinished`. (d) `OnDispenserBonus`, returning a replacement `Item`.

</details>


## Knowledge check

**Question:** In `ResourceBoost`, why does `OnDispenserGather` return `null` after changing `item.amount`?

- Because `null` gives the player extra items.
- Because a non-null return stops the game giving the item itself, and the plugin only wanted to change the amount.
- Because null deletes the item.
- Because hooks must always return null.

<details>
<summary>Show the answer</summary>

**Answer:** Because a non-null return stops the game giving the item itself, and the plugin only wanted to change the amount.

the sources used for this course say a non-null result stops the default giving; returning null keeps the default with the changed amount.

</details>


**Question:** Why is the multiplication done with `long` and capped?

- Because `long` is faster.
- To stop an `int` overflow and to bound the stack a single hit can create.
- Because `Item.amount` is a `long`.
- Because Oxide requires it.

<details>
<summary>Show the answer</summary>

**Answer:** To stop an `int` overflow and to bound the stack a single hit can create.

Large multipliers on an `int` can wrap to negative numbers, and an uncapped yield is an economy exploit.

</details>


**Question:** Which hook is correct for logging a finished craft without any chance of breaking crafting?

- CanCraft
- OnItemCraft
- OnItemCraftFinished
- OnDispenserBonus

<details>
<summary>Show the answer</summary>

**Answer:** OnItemCraftFinished

It runs after the craft and cannot cancel anything, so a bug in it cannot block crafting.

</details>


**Question:** Which hook name does not exist?

- OnGrowableGather
- OnCollectiblePickup
- OnCropGather
- OnDispenserGather

<details>
<summary>Show the answer</summary>

**Answer:** OnCropGather

The planted-crop hook is `OnGrowableGather`. A plugin method named `OnCropGather` compiles and never runs.

</details>


## Further reading

- [Oxide hook index](https://docs.oxidemod.com/hooks/index): the Resource, Item and Crafting categories list these hooks with their signatures.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): the official explanation that a plugin method runs only when its name and parameters match.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): advice on input validation and avoiding needless allocation in plugins.
- [Carbon hook reference](https://carbonmod.gg/references/hooks/): check a hook exists on Carbon before relying on it.
- [Oxide best practices](https://docs.oxidemod.com/guides/developers/best-practices): general habits for safe, fast plugins.


---

← [L042 Building and entity events](Academy-L042-Building-and-entity-events) | [L044 Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
