[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L042 Building and entity events

| | |
| --- | --- |
| Module | 5 · Hooks and game events |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Explain what an entity is and name the hooks for building, upgrading, spawning and death
- Choose between CanBuild (before, cancellable) and OnEntityBuilt (after, notification)
- Write a build limit that counts per player and tells the player why a placement was refused
- Recognise which entity hooks are very hot and keep their bodies small

**Before you start**

- [L036 Finding and interpreting hook documentation](Academy-L036-Finding-and-interpreting-hook-documentation)
- [L040 Damage and combat events](Academy-L040-Damage-and-combat-events)
- [L041 Items and inventory events](Academy-L041-Items-and-inventory-events)


## In plain English

In Rust almost everything that exists in the world, apart from the terrain, is an **entity**: a player, a wall, a door, a campfire, a storage box, a barrel, a minicopter. Entities are created (the game calls this **spawning**), take damage, die (health reaches zero) and are finally removed from the world (the game calls this **kill**, which means "remove from the server", not "murder"). **Building** is a special case: a player holds a hammer or a building plan, points at the ground and the game places a new structure entity. The code in the game that handles placement is called the **planner**.

For every stage of this life cycle Oxide offers hooks. A **hook** is a named method in your plugin that the game calls at a given moment, provided your method has the right name and parameter types. This lesson covers:

- `CanBuild`: before a structure is placed. A non-null return cancels the placement.
- `OnEntityBuilt`: after a structure is placed. Nothing can be cancelled any more.
- `OnStructureUpgrade` and `OnStructureUpgraded`: before and after a building piece is upgraded from, say, wood to stone.
- `CanChangeGrade`: a permission question about upgrading or downgrading, answered with a boolean.
- `OnEntitySpawned`: after any entity appears, including every entity when the server loads.
- `OnEntityDeath`: after an entity's health reaches zero. It cannot be cancelled.
- `OnEntityKill`: before an entity is removed. A non-null return cancels the removal.
- `CanPickupEntity`: before a player picks an entity up (for example a placed item), answered with a boolean.

The most important design habit is to ask: *do I need to stop the action, or only to react to it?* To stop, use a "can" or "before" hook. To react (count, log, tell a friend), use an "after" hook, which is cheaper to reason about and cannot break gameplay when it fails. At the end of this lesson you will build `BuildCounter`, a plugin that limits how many structures a player may place in one session and logs what was built. The finished server-side design is expanded in [the building restrictions project](Academy-P18-Building-restrictions).

A warning that applies to every hook in this lesson: the entity hooks are among the busiest on the server, and a plugin that does too much work inside them lowers every player's frame rate on the server side. The performance section explains how to avoid that.

## Compatibility and framework notes

This lesson targets **Oxide-style plugins** and is expected to load on Carbon because Carbon runs Oxide-style source plugins. The signatures in this lesson come from the Oxide hook documentation and the injected game code summarised in the Academy the sources used for this course.

- **Same on both (expected):** plugin source, hook names and signatures for the commonly used hooks.
- **Different:** Carbon describes itself as applying hooks dynamically (a self-description), and behaviour of individual hooks can differ between Oxide and Carbon without being documented in one place (the Academy's notes name `OnEntityTakeDamageCombat` as an example of a Carbon-side variant). Oxide documentation never marks hooks as Carbon-compatible.

> **Unverified:** Whether each hook below exists on Carbon with the same signature was not checked in the sources used for this course. Use Carbon's hook reference before depending on one.

> **Unverified:** Game members such as `Planner`, `Construction`, `Construction.Target`, `BaseNetworkable`, `BaseEntity.OwnerID`, `BaseEntity.ShortPrefabName`, `Planner.GetOwnerPlayer()` and the `ToBaseEntity()` extension come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

Two names that look plausible do not exist: `OnBuildingBlockUpgrade` (use `OnStructureUpgrade`) and `OnCropGather` (a gathering hook, see [Gathering and crafting events](Academy-L043-Gathering-and-crafting-events)). Always confirm a name in the hook index before coding.

## Step by step

#### Step 1: Decide what rule you want

Write the rule as a sentence before touching code: "A player may place at most 50 structures while this plugin is loaded." A rule you can say in one sentence is a rule you can test.

#### Step 2: Choose the hooks

A limit needs a *before* hook to refuse the placement: `CanBuild`. It also needs a count, so you need an *after* hook to increment the counter: `OnEntityBuilt`. Counting in the before hook would count attempts that other plugins later cancel.

#### Step 3: Create the file

Create `BuildCounter.cs` in your editor and paste in the code from the next section. The class name and file name must match exactly. Then copy the finished file into the server's plugin folder.

On Windows (PowerShell):

```powershell
Copy-Item .\BuildCounter.cs C:\rustserver\oxide\plugins\BuildCounter.cs
```

On Ubuntu (bash):

```bash
cp BuildCounter.cs /home/rust/server/oxide/plugins/BuildCounter.cs
```

On Carbon use `carbon/plugins` instead of `oxide/plugins`. The paths are examples.

#### Step 4: Load and watch

Oxide compiles the file automatically. Read the console for the load line or a compile error. To reload by hand use `oxide.reload BuildCounter` (Carbon: `c.reload BuildCounter`).

#### Step 5: Test with a low limit

The example uses a limit of 3 so you can reach it quickly. Place four floors or foundations on a test server and watch what happens on the fourth.

## Complete example

**BuildCounter.cs** (complete file)

```csharp
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("Build Counter", "WildCat Studio", "1.0.0")]
    [Description("Limits how many structures a player may place and logs placements.")]
    public class BuildCounter : RustPlugin
    {
        // Low on purpose so a tester can reach it quickly. Real servers use a config file.
        private const int MaxPlacements = 3;

        // Steam ID (as a number) -> placements counted since this plugin loaded.
        private readonly Dictionary<ulong, int> placed = new Dictionary<ulong, int>();

        // Before hook: a non-null return cancels the placement.
        private object CanBuild(Planner planner, Construction construction, Construction.Target target)
        {
            if (planner == null)
            {
                return null;
            }

            BasePlayer player = planner.GetOwnerPlayer();
            if (player == null)
            {
                return null;
            }

            int count;
            placed.TryGetValue(player.userID, out count);

            if (count >= MaxPlacements)
            {
                // CanBuild cancels silently, so tell the player why.
                player.ChatMessage($"Build limit reached ({MaxPlacements}). Ask an administrator.");
                return false;
            }

            return null;
        }

        // After hook: the structure already exists.
        private void OnEntityBuilt(Planner planner, UnityEngine.GameObject gameObject)
        {
            if (planner == null || gameObject == null)
            {
                return;
            }

            BasePlayer player = planner.GetOwnerPlayer();
            BaseEntity entity = gameObject.ToBaseEntity();
            if (player == null || entity == null)
            {
                return;
            }

            int count;
            placed.TryGetValue(player.userID, out count);
            placed[player.userID] = count + 1;

            Puts($"{player.displayName} placed {entity.ShortPrefabName} ({count + 1} of {MaxPlacements}).");
        }

        // After hook: reacts when something is destroyed by damage.
        private void OnEntityDeath(BaseCombatEntity entity, HitInfo info)
        {
            if (entity == null || entity.OwnerID == 0UL)
            {
                return;
            }

            int count;
            if (placed.TryGetValue(entity.OwnerID, out count) && count > 0)
            {
                placed[entity.OwnerID] = count - 1;
            }
        }
    }
}
```

This file is source-reviewed only: it has not been compiled, executed or runtime-qualified.

## How the code works

**The namespace, `[Info]` and class line** follow the usual Oxide pattern: a block-scoped `namespace Oxide.Plugins`, an `[Info(title, author, version)]` attribute and a one-line class declaration `public class BuildCounter : RustPlugin` with no constructor. The file name `BuildCounter.cs` equals the class name.

**`private const int MaxPlacements = 3;`** declares a **constant**: a named number the program can never change while running. Naming it makes the rule easy to find and change. Later in the Academy you will move such values into a configuration file.

**`Dictionary<ulong, int>`** is a **dictionary**: a collection of pairs that maps a key to a value. Here the key is the player's numeric Steam ID (`ulong` is a large whole number type) and the value is how many structures they have placed. `TryGetValue` looks a key up and, if the key is missing, leaves `count` at zero, which is exactly the starting count we want.

**`CanBuild(Planner planner, Construction construction, Construction.Target target)`** has the signature from the sources used for this course. It returns `object`, so it can return `null` or `false`. A non-null result cancels the placement, and the sources used for this course record that the cancel is *silent* (the client gets no message). That is why the code sends a chat message itself. The player is found with `planner.GetOwnerPlayer()`, and the code checks for null at every step because a hook must never crash on an unexpected value.

**`OnEntityBuilt(Planner instance, UnityEngine.GameObject gameObject)`** is the after hook. The sources used for this course say to turn the placed `GameObject` into an entity with the `ToBaseEntity()` extension. A **GameObject** is Unity's name for a thing in the 3D scene; an entity is Rust's own object attached to it. The plugin increments the count and logs `entity.ShortPrefabName`, the internal short name of the placed prefab (a **prefab** is a ready-made template the game copies when it creates something).

**`OnEntityDeath(BaseCombatEntity entity, HitInfo info)`** is a notification hook. It cannot cancel anything. The plugin uses the entity's `OwnerID`, the Steam ID of the player who owns it, to give back a slot. This only covers entities that die from damage: the sources used for this course state that `OnEntityDeath` fires after health reaches zero. Demolishing a structure with the hammer or removing it with a tool may take a different path, so treat this count as approximate. A real plugin would recount from the world at load or store its own list.

## Expected behavior

If the plugin loads, you should see it listed as loaded. When you place a foundation, floor or wall with the building plan, you should see a console line such as "<your name> placed foundation (1 of 3)". The exact short name text depends on the game. After the third placement the fourth attempt should be refused: nothing is placed, and you should receive the chat message about the build limit. If you restart the server or reload the plugin, the counters reset, because they live only in memory.

Whether every placement route (for example placing a deployable item such as a box) reaches `CanBuild` and `OnEntityBuilt` the same way is not confirmed here; test the cases you care about on a test server.

## Common mistakes

- **Counting in `CanBuild`.** `CanBuild` can run for placements that another plugin later cancels. Count in `OnEntityBuilt`.
- **Returning `true` to allow.** For `CanBuild` any non-null value cancels. Return `null` to allow.
- **Silent refusal.** `CanBuild` shows the player nothing. Without your own message players will assume the game is broken.
- **Mistyped hook names.** `OnBuildingBlockUpgrade` does not exist; the real name is `OnStructureUpgrade`. A misspelled hook method compiles fine and never runs.
- **Using `OnEntitySpawned` for placement.** It also fires for every entity at server load and for every barrel and tree-like object the game spawns, so it is not a reliable "player built this" signal.
- **Forgetting the parameters on `OnEntityBuilt`.** The method needs `(Planner, UnityEngine.GameObject)`. Writing `OnEntityBuilt(BaseEntity entity)` is a different, non-matching method.
- **Treating `OwnerID` as always set.** Many world entities have an owner of zero. The example tests for it.

## Troubleshooting

- **Nothing is logged when you build.** Confirm the plugin loaded, that the hook names are exact, and that the parameter types match. Check the console for compile errors first; one error prevents everything.
- **Compile error about `Planner` or `Construction`.** These types are in the game's assemblies. A game update can rename them. Look the hook up in the hook index and compare.
- **The limit seems to count wrongly after removals.** As explained above, only deaths by damage reduce the count. Demolition does not necessarily reach `OnEntityDeath`.
- **Players keep building past the limit.** Another route may exist that does not call `CanBuild`. Test deployables and upgrades separately and add the matching hooks (`OnStructureUpgrade`, `CanChangeGrade`) when you need them.
- **The server lags after the plugin loads.** Look for work inside `OnEntitySpawned`, `OnEntityKill` or `OnEntityTakeDamage`. See the performance section.

## Security considerations

Building rules are a gameplay-fairness feature, but they also prevent abuse: unlimited deployables can be used to lag a server on purpose.

**Naive version.** Count placements in the client-facing path and trust a number the player sends:

*Fragment, not a complete file:*

```csharp
// NAIVE: a chat command lets the player report their own count.
[ChatCommand("built")]
private void CmdBuilt(BasePlayer player, string command, string[] args)
{
    int reported = int.Parse(args[0]);   // crashes on empty or non-number input
    placed[player.userID] = reported;     // trusts the player
}
```

This is unsafe because the player controls `args`: an empty argument list throws an exception (an error that stops the method), a non-number throws another, and, worst of all, the player can set their own count to zero and escape the limit. **State that decides a rule must be written only by server-side hooks**, never by a value a player supplies.

**Safer version.** The example changes the count only inside `OnEntityBuilt` and `OnEntityDeath`, which the server calls with entities the server itself created. If you add an administrator command to reset a count, protect it with a permission check (see [Permission registration](Academy-L045-Permission-registration)) and validate the argument with `ulong.TryParse`, which returns false instead of crashing.

Also guard against **unbounded growth**: a dictionary keyed by player that is never cleaned grows for as long as the server runs. For a few hundred players this is harmless, but know the habit. And never log more than you need: placement logs with Steam IDs are personal data on a public server.

## Performance considerations

the sources used for this course (an inference from where each hook is injected, not a measurement) mark these as hot:

- `OnEntitySpawned` fires for every entity at server load (thousands) and for every spawn afterwards.
- `OnEntityKill` fires for everything removed, including entities already dying.
- `OnEntityDeath` fires on every destruction (rated medium) and `OnEntityTakeDamage` on every hit (hot).
- `OnEntitySaved` fires for each entity serialised to a connection and is the busiest of all.
- `CanBuild` is rated medium: once per placement attempt.

Practical rules:

- Implement only the hooks you need. A hook you do not write costs nothing.
- Return at the first cheap test, as the example does with null and owner checks.
- Do not scan the world (the plugin guidelines advise against `FindObjectsOfType`) inside these hooks.
- Do not allocate lists or build strings you may not use. The `Puts` interpolation in `OnEntityBuilt` is acceptable because placement is rare; the same line in `OnEntitySpawned` would not be.
- Hooks run on the main thread; any slow call delays the whole server.

## Practice exercises

1. **Change the limit.** Set `MaxPlacements` to 5, reload, and describe what you expect to see on the sixth attempt.
2. **Show the count.** Add a chat command `/builds` that tells the player how many placements they have used. Use the `[ChatCommand("builds")]` form.
3. **Log upgrades.** Add `OnStructureUpgraded` (same parameters as `OnStructureUpgrade`) that logs the player and the grade. Explain why you chose the "after" hook.
4. **Admin exemption.** Describe in words how you would let players with a permission named `buildcounter.unlimited` skip the limit, and where you register the permission.
5. **Pick the right hook.** For each goal choose a hook: (a) refuse to upgrade a wall to metal, (b) log every new campfire, (c) stop a specific box from ever being destroyed, (d) allow pickup only for the owner.

## Exercise solutions

<details>
<summary>Solution 1</summary>

After five placements the sixth attempt should be refused with the message "Build limit reached (5). Ask an administrator." Only the constant changes; the rest of the code reads it.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("builds")]
private void CmdBuilds(BasePlayer player, string command, string[] args)
{
    int count;
    placed.TryGetValue(player.userID, out count);
    player.ChatMessage($"You have used {count} of {MaxPlacements} placements.");
}
```
The command reads only server-held data and takes no arguments, so there is nothing for the player to abuse.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
private void OnStructureUpgraded(BuildingBlock instance, BasePlayer player, BuildingGrade.Enum type, ulong skin)
{
    if (instance == null || player == null)
    {
        return;
    }

    Puts($"{player.displayName} upgraded a block to {type}.");
}
```
`OnStructureUpgraded` is the after (past tense) hook and cannot cancel; use `OnStructureUpgrade` if you want to refuse the upgrade. the sources used for this course give both the same parameters. A notification is enough to log.

</details>


<details>
<summary>Solution 4</summary>

Register the permission in `Init()` with `permission.RegisterPermission("buildcounter.unlimited", this)`. In `CanBuild`, after finding `player`, return `null` early when `permission.UserHasPermission(player.UserIDString, "buildcounter.unlimited")` is true. The lower-case plugin name followed by a dot is the convention.

</details>


<details>
<summary>Solution 5</summary>

(a) `OnStructureUpgrade` (before, cancellable; non-null cancels) or `CanChangeGrade` (bool). (b) `OnEntityBuilt`, or `OnEntitySpawned` if you must also see non-player spawns. (c) `OnEntityTakeDamage` (a non-null return blocks the damage, so the box never reaches zero health) or `OnEntityKill` (a non-null return cancels removal); note that `OnEntityDeath` cannot cancel, and `OnEntityKill` is far hotter, so prefer the damage hook and keep it tiny. (d) `CanPickupEntity`, which expects a bool: `false` denies, `true` allows.

</details>


## Knowledge check

**Question:** Why does `BuildCounter` increment its counter in `OnEntityBuilt` rather than `CanBuild`?

- `CanBuild` cannot read the player.
- `CanBuild` may run for placements that are cancelled afterwards; `OnEntityBuilt` runs only after a structure exists.
- `OnEntityBuilt` runs before `CanBuild`.
- Dictionaries cannot be changed in `CanBuild`.

<details>
<summary>Show the answer</summary>

**Answer:** `CanBuild` may run for placements that are cancelled afterwards; `OnEntityBuilt` runs only after a structure exists.

Counting in the "before" hook would count attempts that never became structures.

</details>


**Question:** What happens if a plugin's `CanBuild` returns `true`?

- The structure is allowed, even if other plugins object.
- The placement is cancelled, because any non-null value cancels.
- The player receives the structure for free.
- Nothing, only `false` is read.

<details>
<summary>Show the answer</summary>

**Answer:** The placement is cancelled, because any non-null value cancels.

The injected code checks for non-null. Return `null` for "no objection".

</details>


**Question:** Which of these hook names does not exist?

- OnEntityBuilt
- OnStructureUpgrade
- OnBuildingBlockUpgrade
- CanBuild

<details>
<summary>Show the answer</summary>

**Answer:** OnBuildingBlockUpgrade

The upgrade hooks are `OnStructureUpgrade` and `OnStructureUpgraded`. A method with a non-existent hook name compiles but never runs.

</details>


**Question:** Why is `OnEntitySpawned` a poor choice for "a player placed something"?

- It cannot see the entity.
- It also fires for every entity spawned by the world and at server load, not only player placements.
- It only fires for vehicles.
- It requires a permission.

<details>
<summary>Show the answer</summary>

**Answer:** It also fires for every entity spawned by the world and at server load, not only player placements.

The sources used for this course record that it fires for each entity at load. Use `OnEntityBuilt` with the planner for player placements.

</details>


## Further reading

- [Oxide hook index](https://docs.oxidemod.com/hooks/index): find the Structure and Entity hook pages and their signatures here.
- [OnEntityTakeDamage hook page](https://docs.oxidemod.com/hooks/entity/OnEntityTakeDamage): a model of how a hook page documents variants and return behaviour.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): the official statement that some hooks block, some run after, and some do both.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): advice on performance, null checks and avoiding needless hooks.
- [Carbon hook reference](https://carbonmod.gg/references/hooks/): confirm a hook exists on Carbon before relying on it.


---

← [L041 Items and inventory events](Academy-L041-Items-and-inventory-events) | [L043 Gathering and crafting events](Academy-L043-Gathering-and-crafting-events) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
