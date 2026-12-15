[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Entities and ownership reference


**Applies to:** Oxide (hook data from the Oxide docs source). Carbon hook parity is not verified here. Confidence is stated per row.

> **Unverified:** Game members such as those of `BaseEntity`, `BaseNetworkable` and `BuildingPrivlidge` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## What the source review confirms about ownership

The review confirms **hook names and the types in their signatures**. They do **not** confirm any field, property or method that stores or returns the owner of an entity. The Facepunch pages on entities and items were listed but not read. Treat the owner of a placed entity as something you must look up yourself in your IDE; this page does not name a member for it. For teaching, see [Entity ownership and building restrictions](Academy-L070-Entity-ownership-and-building-restrictions) and [Building and entity events](Academy-L042-Building-and-entity-events).

What can be said safely:

| Statement | Confidence |
| --- | --- |
| A player is identified by `userID` (`ulong`) and `UserIDString` (`string`) | Seen in Oxide source |
| Building authorization is tied to the tool cupboard class, which game code spells `BuildingPrivlidge` | Seen in hook signatures |
| Oxide offers hooks to veto authorization, assignment, placement, looting, pickup, lock use and damage | Seen in hook data |
| How the game remembers who placed an entity | Not confirmed |

## Entity types seen in hook signatures

The class hierarchy is **not** documented here; the table records only where each type appears.

| Type | Seen in | Confidence |
| --- | --- | --- |
| `BaseNetworkable` | `OnEntitySpawned`, `OnEntityKill`, `OnEntitySaved`, `CanNetworkTo` | Verified (hook data) |
| `BaseEntity` | `OnLootEntity`, `OnRocketLaunched` | Verified (hook data) |
| `BaseCombatEntity` | `OnEntityTakeDamage`, `OnEntityDeath`, `CanPickupEntity` | Verified (hook data) |
| `BasePlayer` | Player overloads such as `OnEntityTakeDamage(BasePlayer, HitInfo)` | Verified (hook data) |
| `HitInfo` | Damage and death hooks | Verified (hook data) |
| `BaseMountable` | `CanMountEntity`, `CanDismountEntity` | Verified (hook data) |
| `BuildingBlock`, `BuildingGrade.Enum` | `OnStructureUpgrade`, `CanChangeGrade` | Verified (hook data) |
| `Planner`, `Construction`, `Construction.Target` | `CanBuild`, `OnEntityBuilt` | Verified (hook data) |
| `BuildingPrivlidge` | `OnCupboardAuthorize`, `OnCupboardAssign` | Verified (hook data); note the spelling |
| `BaseLock`, `CodeLock`, `KeyLock` | `CanUseLockedEntity`, `CanUnlock` | Verified (hook data) |
| `Door` | `OnDoorOpened` | Verified (hook data) |
| `StorageContainer`, `LootableCorpse`, `ResourceContainer`, `DroppedItemContainer`, `WorldItem` | `CanLootEntity` (the second parameter varies by patch) | Verified (hook data) |
| `ResourceDispenser`, `CollectibleEntity`, `GrowableEntity` | Gathering hooks | Verified (hook data) |
| `RelationshipManager.PlayerTeam` | Team hooks | Verified (hook data) |

`CanLootEntity` is the example of a wrinkle: the second parameter type differs between patches. A signature that declares the base type binds to all of them, so declare `BaseEntity`. This was verified for the patches reviewed.

## Hooks about entities and building

| Hook | Signature as recorded | Return behaviour | Perf | Confidence |
| --- | --- | --- | --- | --- |
| `OnEntitySpawned` | `void OnEntitySpawned(BaseNetworkable instance)` | None. Fires once per entity at world load too | Hot at load | Verified |
| `OnEntityKill` | `object OnEntityKill(BaseNetworkable instance)` | Non-null cancels removal | Hot | Verified |
| `OnEntityDeath` | `void OnEntityDeath(BaseCombatEntity instance, HitInfo info)` | None; cannot cancel | Medium | Verified |
| `OnEntityTakeDamage` | `object OnEntityTakeDamage(BaseCombatEntity entity, HitInfo hitInfo)` | Non-null blocks damage; you may instead edit the `HitInfo`. This form is not called for players; player damage reaches plugins through a separate overload (confirm its parameters in your IDE) | Hot | Verified |
| `OnEntityBuilt` | `void OnEntityBuilt(Planner instance, UnityEngine.GameObject gameObject)` | None. Use the `ToBaseEntity()` extension on the game object | - | Verified |
| `CanBuild` | `object CanBuild(Planner planner, Construction construction, Construction.Target target)` | Non-null cancels placement silently, with no client message | Medium | Verified |
| `OnStructureUpgrade` | `object OnStructureUpgrade(BuildingBlock instance, BasePlayer player, BuildingGrade.Enum type, ulong skin)` | Non-null cancels | - | Verified |
| `CanChangeGrade` | `object CanChangeGrade(BasePlayer player, BuildingBlock instance, BuildingGrade.Enum iGrade, ulong iSkin)` | Honours a `bool` only | - | Verified |
| `OnCupboardAuthorize` | `object OnCupboardAuthorize(BuildingPrivlidge privlidge, BasePlayer player)` | Non-null cancels | - | Verified |
| `OnCupboardAssign` | Called with `(BuildingPrivlidge, ulong userID, BasePlayer player)` | Non-null cancels | - | Verified (call arguments) |
| `CanPickupEntity` | `object CanPickupEntity(BasePlayer player, BaseCombatEntity entity)` | `bool`: false denies, true allows | - | Verified |
| `CanLootEntity` | `object CanLootEntity(BasePlayer player, <type> entity)` | Non-null denies | - | Verified |
| `CanUseLockedEntity` | `object CanUseLockedEntity(BasePlayer player, BaseLock lockEntity)` | `bool`: true allows, false denies | - | Verified |
| `CanUnlock` | `object CanUnlock(BasePlayer player, CodeLock/KeyLock instance)` | Non-null cancels the unlock request | - | Verified |
| `CanMountEntity` / `CanDismountEntity` | `(BasePlayer player, BaseMountable entity)` | Non-null cancels | - | Verified |
| `CanNetworkTo` | `object CanNetworkTo(BaseNetworkable instance, BasePlayer player)` | `bool`: false hides the entity from that player | Very hot | Verified |

Return values are decided per hook, never globally. Read the entry in the [hook reference](Academy-Reference-Hooks) and the lessons [Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts) and [Hook debugging and plugin conflicts](Academy-L091-Hook-debugging-and-plugin-conflicts). Do not use these names, which do not exist: `OnBuildingBlockUpgrade` (use `OnStructureUpgrade`), `OnCropGather` (use `OnGrowableGather`).

## Safe patterns

| Do | Why |
| --- | --- |
| Return `null` unless you mean to decide | A non-null return from a cancelling hook overrides other plugins and logs a conflict if values differ |
| Check that the entity and player are not null at the top | Many hooks fire for server-created entities and NPCs |
| Keep `OnEntityTakeDamage`, `OnEntityKill`, `OnEntitySpawned` and `CanNetworkTo` bodies tiny | They run extremely often (Academy inference from injection points) |
| Resolve a placed entity from the `GameObject` through `ToBaseEntity()` | That is what the hook data names |
| Re-check permissions inside every callback you register | Academy security rule (inferred) |

## How to confirm in your IDE

1. Reference your server's `Assembly-CSharp.dll`, `UnityEngine*.dll`, `Oxide.Core.dll` and `Oxide.Rust.dll`; never redistribute them. See [Assemblies and project references](Academy-L023-Assemblies-and-project-references).
2. Use **Go to Definition** on `BaseEntity` and read its base class chain and members. Search the members for the word owner or a similar term, and read the decompiled code to learn what it stores and when it is set.
3. Open `BuildingPrivlidge` the same way and read how authorization is stored.
4. Place an entity in a throwaway test world and print what the member you found returns with `Puts`, on a development server only. See [Creating a development server](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer).
5. Compare your hook signatures with the table above. A wrong parameter list silently never fires.
6. After each Rust update, repeat steps 2 and 3.


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
