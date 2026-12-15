[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Items and inventories reference


**Applies to:** Oxide (member usage read from one published plugin and from hook data). Carbon is not verified here. Confidence is stated per row.

> **Unverified:** Game members such as `ItemManager`, `Item`, `ItemContainer` and `PlayerInventory` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

The member list below comes from expressions seen in one published plugin (Kits 4.4.10 by k1lly0u, read 2026-12-15) plus hook data. The Academy reads such plugins only to confirm that a member exists; the Academy's own examples are original. For teaching, see [Item creation and distribution](Academy-L065-Item-creation-and-distribution), [Inventory management](Academy-L066-Inventory-management) and [Items and inventory events](Academy-L041-Items-and-inventory-events).

## Confidence labels

| Label | Meaning |
| --- | --- |
| Seen in plugin | The expression appears in the plugin read. The name exists as of that plugin version. |
| Seen in hook data | The type or member appears in a hook signature or injected code. |
| Standard, not seen | Standard and widely documented, but not found in the sources the Academy reviewed. |
| Not confirmed | Commonly used elsewhere but not in the sources reviewed. Confirm before use. |

## Creating and finding items

| Member | What it is | Confidence | Notes |
| --- | --- | --- | --- |
| `ItemManager.CreateByItemID(itemId, amount, skin)` | Creates an item from a numeric id | Seen in plugin | Parameters in this order as used in the plugin; confirm the types |
| `ItemManager.FindItemDefinition(...)` | Finds an item definition | Seen in plugin | The argument type is not recorded (shortname or id) |
| `ItemManager.itemDictionaryByName[shortname].itemid` | Looks up an item id from a shortname | Seen in plugin | Throws if the shortname is unknown; use `TryGetValue` first |
| `ItemManager.CreateByName(shortname, amount)` | Creates an item from a shortname | Standard, not seen | Not found in the sources read; confirm before use |
| `player.GiveItem(item)` | Gives an item to a player | Standard, not seen | Not found in the sources read; confirm before use |

## Inventory and containers

| Member | What it is | Confidence | Notes |
| --- | --- | --- | --- |
| `player.inventory` | The player's `PlayerInventory` | Seen in plugin | |
| `player.inventory.containerMain` | Main inventory container | Seen in plugin | |
| `player.inventory.containerBelt` | Hotbar container | Seen in plugin | |
| `player.inventory.containerWear` | Clothing container | Seen in plugin | |
| `item.MoveToContainer(container, position, allowStack)` | Moves an item into a container | Seen in plugin | Check its return value in your IDE; a full container can refuse |
| `player.inventory.Strip()` | Removes everything from the player | Seen in plugin | Destructive; gate it behind a permission |
| `player.inventory.GetAmount(id)` | Counts items with an id | Seen in plugin | |
| `player.inventory.Take(null, id, amount)` | Removes an amount of an item | Seen in plugin | The first argument was `null` in the plugin; confirm its meaning |
| `item.Drop(position, velocity)` | Drops the item into the world | Seen in plugin | Used with the two methods below |
| `player.GetDropPosition()` | A position in front of the player | Seen in plugin | |
| `player.GetDropVelocity()` | A drop velocity | Seen in plugin | |

Common members such as an item's amount, its definition's shortname and a container's capacity or item list are **not** confirmed by the sources reviewed. Do not assume their names; find them in your IDE.

## Types that appear in hook signatures

| Type | Seen in | Confidence |
| --- | --- | --- |
| `Item` | Most item hooks | Seen in hook data |
| `ItemContainer` | `OnItemAddedToContainer`, `CanAcceptItem`, `OnContainerDropItems` | Seen in hook data |
| `PlayerInventory` | `CanMoveItem`, `CanWearItem`, `CanEquipItem` | Seen in hook data |
| `ItemContainerId`, `ItemId` | `CanMoveItem`, `OnActiveItemChange` | Seen in hook data |
| `ItemMoveModifier` | `CanMoveItem` | Seen in hook data |
| `ItemContainer.CanAcceptResult` | `CanAcceptItem` (values `CanAccept`, `CannotAccept`, `CannotAcceptRightNow`) | Seen in hook data |
| `ItemDefinition`, `ItemBlueprint` | `CanCraft`, `OnItemCraft` | Seen in hook data |
| `ItemCraftTask`, `ItemCrafter` | Crafting hooks | Seen in hook data |
| `ItemModProjectile`, `BaseProjectile` | `OnWeaponFired` | Seen in hook data |
| `MedicalTool`, `IMedicalToolTarget` | `OnHealingItemUse` | Seen in hook data |
| `WorldItem` | `OnItemPickup`, `CanLootEntity` | Seen in hook data |

## Item and inventory hooks

| Hook | Signature as recorded | Return behaviour | Perf | Confidence |
| --- | --- | --- | --- | --- |
| `OnItemAddedToContainer` | `void OnItemAddedToContainer(ItemContainer container, Item item, BasePlayer sourcePlayer)` | None; `sourcePlayer` may be null | Hot | Verified |
| `OnItemRemovedFromContainer` | `void OnItemRemovedFromContainer(ItemContainer container, Item item, BasePlayer sourcePlayer)` | None | Hot | Verified |
| `CanMoveItem` | `object CanMoveItem(Item item, PlayerInventory playerLoot, ItemContainerId targetContainer, int targetSlot, int amount, ItemMoveModifier modifier)` | Non-null cancels the move | Hot | Verified |
| `CanAcceptItem` | `object CanAcceptItem(ItemContainer container, Item item, int targetPos, BasePlayer player)` | Return an `ItemContainer.CanAcceptResult`; other types are ignored | Hot | Verified |
| `CanWearItem` | `object CanWearItem(PlayerInventory inventory, Item item, int targetSlot, BasePlayer player)` | `bool` | - | Verified |
| `CanEquipItem` | `object CanEquipItem(PlayerInventory instance, Item item, int targetSlot, BasePlayer player)` | `bool` | - | Verified |
| `OnItemAction` | `object OnItemAction(Item item, string action, BasePlayer player)` | Non-null cancels the action | - | Verified |
| `OnItemUse` | `object OnItemUse(Item item, int amountToConsume)` | Return an `int` to replace the amount consumed; it is not a cancel | Medium | Verified |
| `OnItemPickup` | `object OnItemPickup(Item item, BasePlayer player, WorldItem instance)` | Non-null cancels the pickup | - | Verified |
| `OnItemDropped` | `void OnItemDropped(Item item, BaseEntity entity)` | None | - | Verified |
| `OnMaxStackable` | `object OnMaxStackable(Item item)` | Return an `int` as the stack limit; other types are ignored | Hot | Verified |
| `OnLoseCondition` | `void OnLoseCondition(Item item, ref float amount)` | None; edit `amount` to change durability loss | Hot | Verified |
| `OnActiveItemChange` | `object OnActiveItemChange(BasePlayer player, Item oldItem, ItemId newItemId)` | Non-null cancels | Medium | Verified |
| `OnActiveItemChanged` | `void OnActiveItemChanged(BasePlayer player, Item oldItem, Item newItem)` | None | Medium | Verified |
| `OnItemCraft` | `object OnItemCraft(ItemCraftTask task, BasePlayer owner, Item fromTempBlueprint)` | Player craft path checks for a `bool`; the exact effect of true versus false was not read | - | Verified (arguments); inferred (effect) |
| `CanCraft` | `object CanCraft(ItemCrafter crafter, ItemBlueprint bp, int amount, bool free)` | `bool` overrides | - | Verified |
| `OnDispenserGather` | `object OnDispenserGather(ResourceDispenser dispenser, BasePlayer player, Item item)` | Non-null stops default giving; the item is already created, so you must hand it out | Per hit | Verified |
| `OnDispenserBonus` | `object OnDispenserBonus(ResourceDispenser dispenser, BasePlayer player, Item item)` | Return an `Item` to replace the bonus | - | Verified |
| `OnContainerDropItems` | `object OnContainerDropItems(ItemContainer container)` | Non-null cancels the drop | - | Verified |

Each hook decides its own return rule; none of the rows follow a single pattern. See [Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts), [Gathering and crafting events](Academy-L043-Gathering-and-crafting-events), [Resource multipliers](Academy-L067-Resource-multipliers), and the full entries in the [hook reference](Academy-Reference-Hooks).

## Safe patterns

| Do | Why |
| --- | --- |
| Check the item definition lookup for null or a missing key before creating | An unknown shortname is a common configuration mistake |
| Check the player's connection before giving items | The player may have disconnected |
| Handle a full inventory by dropping or refusing, never by losing the item | Players report lost items quickly |
| Keep `OnItemAddedToContainer`, `OnItemRemovedFromContainer`, `OnMaxStackable`, `CanAcceptItem` and `CanMoveItem` tiny | They run on nearly every inventory change (Academy inference) |
| Re-check permissions before giving or stripping items from a command or UI button | Academy security rule (inferred) |
| Read Facepunch's server guidelines before gating or granting official paid items | They restrict locking owned DLC items and handing them to non-owners |

## How to confirm in your IDE

1. Reference your server's `Assembly-CSharp.dll`, `UnityEngine*.dll`, `Oxide.Core.dll` and `Oxide.Rust.dll`; never redistribute them. See [Assemblies and project references](Academy-L023-Assemblies-and-project-references).
2. Type `ItemManager.` and read the suggestions for creating items. Confirm whether `CreateByName` and `CreateByItemID` exist and what their parameters are.
3. Type `player.` and look for `GiveItem` and `inventory`. Use **Go to Definition** on `PlayerInventory` and `ItemContainer` to read their fields.
4. Open `Item` and find the members for amount and definition before you write code that needs them.
5. Compare each hook above with the entry in the [hook reference](Academy-Reference-Hooks) and with your method's parameter list. A mismatch means the hook silently never fires.
6. Test on a development server with a throwaway character, then repeat after every Rust update.


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
