[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Hook reference

Signatures and return semantics as documented by the sources named in each entry. Confidence is stated for each hook.

## Crafting

### CanCraft

```csharp
object CanCraft(ItemCrafter crafter, ItemBlueprint bp, int amount, bool free); object CanCraft(PlayerBlueprints, ItemDefinition, int skinItemId)
```

- **Returns:** A bool overrides the default result.
- **When it runs:** Decides whether a craft is allowed.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)


## Entity

### OnContainerDropItems

```csharp
object OnContainerDropItems(ItemContainer container)
```

- **Returns:** Non-null cancels the drop (items are not dropped).
- **When it runs:** A container is about to drop its items.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnCupboardAssign

```csharp
object OnCupboardAssign(BuildingPrivlidge, ulong userID, BasePlayer player)
```

- **Returns:** Non-null cancels the assignment.
- **When it runs:** Called when someone else is assigned to a cupboard. Only the call arguments were recorded, not the full declaration, so the exact parameter names and return type are inferred.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (inferred)

### OnEntityDeath

```csharp
void OnEntityDeath(BaseCombatEntity instance, HitInfo info)
```

- **Returns:** No effect: the return value is ignored. It cannot cancel death.
- **When it runs:** Fires after health reaches 0 and lifestate is dead.
- **Frameworks:** oxide
- **Performance:** medium
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnEntityKill

```csharp
object OnEntityKill(BaseNetworkable instance)
```

- **Returns:** Non-null cancels removal of the entity (Kill does nothing).
- **When it runs:** Fires for every entity removal, including ones already dying.
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnEntitySaved

```csharp
void OnEntitySaved(BaseNetworkable baseNetworkable, BaseNetworkable.SaveInfo saveInfo)
```

- **Returns:** No effect: the return value is ignored. Forwarded only after serverInitialized and when saveInfo.forConnection is not null.
- **When it runs:** An entity was serialized for a connection (network save, not a disk save).
- **Frameworks:** oxide
- **Performance:** very hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnEntitySpawned

```csharp
void OnEntitySpawned(BaseNetworkable instance)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Fires for every spawn, including each entity at server load.
- **Frameworks:** oxide
- **Performance:** hot at load
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnEntityTakeDamage

```csharp
object OnEntityTakeDamage(BaseCombatEntity entity, HitInfo hitInfo)
```

- **Returns:** Non-null blocks the damage (the Facepunch wiki example returns false). You may instead modify HitInfo; zero damage is allowed, but without a non-null return players still get a damage indicator.
- **When it runs:** An entity is taking damage. Called for players only after serverInitialized and not for dead players or NPCPlayer.
- **Frameworks:** oxide
- **Performance:** very hot
- **Source:** https://wiki.facepunch.com/rust/Hooks (verified)


## Item

### CanAcceptItem

```csharp
object CanAcceptItem(ItemContainer container, Item item, int targetPos, BasePlayer player)
```

- **Returns:** Return an ItemContainer.CanAcceptResult (CanAccept, CannotAccept, CannotAcceptRightNow); other types are ignored.
- **When it runs:** Decides whether a container accepts an item.
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### CanEquipItem

```csharp
object CanEquipItem(PlayerInventory instance, Item item, int targetSlot, BasePlayer player)
```

- **Returns:** A bool is honoured.
- **When it runs:** Decides whether a player may equip an item.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### CanMoveItem

```csharp
object CanMoveItem(Item item, PlayerInventory playerLoot, ItemContainerId targetContainer, int targetSlot, int amount, ItemMoveModifier modifier)
```

- **Returns:** Non-null cancels the move. The hook page names two parameters num and num2.
- **When it runs:** A player tries to move an item.
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### CanWearItem

```csharp
object CanWearItem(PlayerInventory inventory, Item item, int targetSlot, BasePlayer player)
```

- **Returns:** A bool is honoured.
- **When it runs:** Decides whether a player may wear an item.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnHealingItemUse

```csharp
object OnHealingItemUse(MedicalTool tool, BasePlayer player, IMedicalToolTarget target)
```

- **Returns:** Non-null cancels the effects.
- **When it runs:** A healing item is used.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnItemAction

```csharp
object OnItemAction(Item item, string action, BasePlayer player)
```

- **Returns:** Non-null cancels the item action. action is the client command text.
- **When it runs:** A player performed an item action (drop, consume and so on).
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnItemAddedToContainer

```csharp
void OnItemAddedToContainer(ItemContainer container, Item item, BasePlayer sourcePlayer)
```

- **Returns:** No effect: the return value is ignored. sourcePlayer may be null.
- **When it runs:** After an item is inserted. Includes server-created items.
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnItemCraft

```csharp
object OnItemCraft(ItemCraftTask task, BasePlayer owner, Item fromTempBlueprint); object OnItemCraft(IndustrialCrafter, ItemBlueprint)
```

- **Returns:** Player-craft patch: checks for a bool and changes flow, but the effect of true versus false was not read. Industrial patch: non-null cancels.
- **When it runs:** A craft is starting.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (inferred)

### OnItemCraftCancelled

```csharp
void OnItemCraftCancelled(ItemCraftTask task, ItemCrafter crafter)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Fires after queue removal, before the refund.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnItemCraftFinished

```csharp
void OnItemCraftFinished(ItemCraftTask task, Item item, ItemCrafter crafter)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** A craft finished.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnItemDropped

```csharp
void OnItemDropped(Item item, BaseEntity entity)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** After an item is dropped.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnItemPickup

```csharp
object OnItemPickup(Item item, BasePlayer player, WorldItem instance)
```

- **Returns:** Non-null cancels picking up the dropped item.
- **When it runs:** A player picks up a dropped item.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnItemRemovedFromContainer

```csharp
void OnItemRemovedFromContainer(ItemContainer container, Item item, BasePlayer sourcePlayer)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** After an item is removed from a container.
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnItemUse

```csharp
object OnItemUse(Item item, int amountToConsume)
```

- **Returns:** Return an int to REPLACE the consume amount (not a cancel). 0 consumes nothing.
- **When it runs:** An item is being used up.
- **Frameworks:** oxide
- **Performance:** medium
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnLoseCondition

```csharp
void OnLoseCondition(Item item, ref float amount)
```

- **Returns:** No effect: the return value is ignored. Modify amount (by ref) to change the durability loss.
- **When it runs:** An item is losing condition.
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnMaxStackable

```csharp
object OnMaxStackable(Item item)
```

- **Returns:** Return an int as the maximum stack size; any other type is ignored.
- **When it runs:** Called whenever stack size is evaluated.
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)


## Network

### CanNetworkTo

```csharp
object CanNetworkTo(BaseNetworkable instance, BasePlayer player); object CanNetworkTo(BasePlayer instance, BasePlayer player)
```

- **Returns:** A bool is honoured: false hides the entity from that player, true forces it visible. A non-bool is ignored.
- **When it runs:** Runs once per entity per player on network update.
- **Frameworks:** oxide
- **Performance:** very hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)


## Permission

### OnGroupCreated

```csharp
void OnGroupCreated(string name)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** A permission group was created.
- **Frameworks:** oxide, carbon
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnGroupDeleted

```csharp
void OnGroupDeleted(string name)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** A permission group was deleted.
- **Frameworks:** oxide, carbon
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnGroupPermissionGranted

```csharp
void OnGroupPermissionGranted(string groupName, string permission)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** A permission was granted to a group.
- **Frameworks:** oxide, carbon
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnUserGroupAdded

```csharp
void OnUserGroupAdded(string playerId, string groupName)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** A user was added to a group.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnUserGroupRemoved

```csharp
void OnUserGroupRemoved(string playerId, string groupName)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** A user was removed from a group.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnUserPermissionGranted

```csharp
void OnUserPermissionGranted(string playerId, string permission)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** A permission was granted to a user.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnUserPermissionRevoked

```csharp
void OnUserPermissionRevoked(string playerId, string permission)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** A permission was revoked from a user.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)


## Player

### CanBeWounded

```csharp
object CanBeWounded(BasePlayer instance, HitInfo info)
```

- **Returns:** A bool is honoured: true = eligible for wounding, false = not (overrides the woundingenabled logic). A non-bool is ignored.
- **When it runs:** Decides whether a player can be wounded.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### CanDismountEntity

```csharp
object CanDismountEntity(BasePlayer player, BaseMountable entity)
```

- **Returns:** Non-null cancels dismounting.
- **When it runs:** A player tries to dismount.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### CanLootEntity

```csharp
object CanLootEntity(BasePlayer player, BaseEntity entity)
```

- **Returns:** Non-null denies in every patch read. The second parameter type varies by patch (LootableCorpse, ResourceContainer, DroppedItemContainer, RidableHorse, StorageContainer, ContainerIOEntity, IndustrialCrafter, WorldItem); the base or concrete type both bind.
- **When it runs:** A player tries to loot an entity. The second parameter type varies by patch.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### CanLootPlayer

```csharp
object CanLootPlayer(BasePlayer target, BasePlayer looter)
```

- **Returns:** A bool is honoured; overrides CanBeLooted.
- **When it runs:** Decides whether one player may loot another. First argument is the looted player.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### CanMountEntity

```csharp
object CanMountEntity(BasePlayer player, BaseMountable entity)
```

- **Returns:** Non-null cancels mounting.
- **When it runs:** A player tries to mount an entity.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### CanPickupEntity

```csharp
object CanPickupEntity(BasePlayer player, BaseCombatEntity entity)
```

- **Returns:** A bool: false denies, true allows. For DoorCloser and RFTimedExplosive only false has an effect.
- **When it runs:** A player tries to pick up an entity.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### CanUnlock

```csharp
object CanUnlock(BasePlayer player, CodeLock instance); object CanUnlock(BasePlayer player, KeyLock instance); ModularCarCodeLock overload (player, lock, string codeEntered)
```

- **Returns:** CodeLock and KeyLock: non-null cancels the unlock RPC. ModularCarCodeLock: a bool result is used.
- **When it runs:** A player tries to unlock a lock.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### CanUseLockedEntity

```csharp
object CanUseLockedEntity(BasePlayer player, BaseLock lockEntity)
```

- **Returns:** A bool: true allows, false denies (overrides the lock check). CodeLock and KeyLock overloads exist.
- **When it runs:** A player tries to use a locked entity.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnActiveItemChange

```csharp
object OnActiveItemChange(BasePlayer player, Item oldItem, ItemId newItemId)
```

- **Returns:** Non-null cancels the change. The hook page names the parameters activeItem and itemID.
- **When it runs:** A player is switching the held item.
- **Frameworks:** oxide
- **Performance:** medium
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnActiveItemChanged

```csharp
void OnActiveItemChanged(BasePlayer player, Item oldItem, Item newItem)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** After the held item changed.
- **Frameworks:** oxide
- **Performance:** medium
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnClientAuth

```csharp
void OnClientAuth(Connection connection)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Oxide's own handler strips <...> tags from the username.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnLootEntity

```csharp
void OnLootEntity(BasePlayer player, BaseEntity entity)
```

- **Returns:** No effect: the return value is ignored. The hook page lists PlayerLoot instance, but the real call passes the BasePlayer.
- **When it runs:** Fires after looting an entity starts.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnLootItem

```csharp
void OnLootItem(BasePlayer player, Item item)
```

- **Returns:** No effect: the return value is ignored. The hook page lists PlayerLoot; the real call passes the BasePlayer.
- **When it runs:** A player looted an item.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnLootPlayer

```csharp
void OnLootPlayer(BasePlayer instance, BasePlayer player)
```

- **Returns:** No effect: the return value is ignored. First argument is the looted player, second the looter (inferred from this/RPC player).
- **When it runs:** Fires after looting a player starts.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (inferred)

### OnPlayerAttack

```csharp
object OnPlayerAttack(BasePlayer attacker, HitInfo info)
```

- **Returns:** Non-null cancels attack processing (melee: before GetAttackStats; projectile: only when a hit entity exists). The melee patch passes the owner player, not the BaseMelee the hook page lists.
- **When it runs:** A player attacked.
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerBanned

```csharp
void OnPlayerBanned(string playerName, ulong steamId, string Address, string reason, long expiry)
```

- **Returns:** No effect: the return value is ignored. Overloads: (Connection connection, string status) for publisher/VAC bans and (Network.Connection connection, string toString) for EAC; chosen by argument types.
- **When it runs:** A player was banned.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerChat

```csharp
object OnPlayerChat(BasePlayer player, string message, Chat.ChatChannel channel)
```

- **Returns:** Conventionally non-null cancels the chat. A returned bool is passed through to the stock result variable, but the polarity of that variable was not read. Slash commands are intercepted before the hook.
- **When it runs:** A player sent a chat message. OnUserChat is used only if this returned null.
- **Frameworks:** oxide
- **Performance:** medium
- **Source:** https://docs.oxidemod.com/hooks/ (inferred)

### OnPlayerCommand

```csharp
object OnPlayerCommand(BasePlayer player, string cmd, string[] args)
```

- **Returns:** Non-null blocks the chat command.
- **When it runs:** A player ran a chat command.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerConnected

```csharp
void OnPlayerConnected(BasePlayer player)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Fires after OnUserConnected. The player is connected but may still be loading; sleeper or respawn state varies.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerCorpseSpawn

```csharp
object OnPlayerCorpseSpawn(BasePlayer instance)
```

- **Returns:** Non-null makes the method return null, so no corpse is created. It does not accept a BaseCorpse.
- **When it runs:** A player corpse is about to spawn.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerCorpseSpawned

```csharp
void OnPlayerCorpseSpawned(...)  [signature not read; check the hook page]
```

- **Returns:** Not read.
- **When it runs:** Listed in the hook index; the signature was not read.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (unverified)

### OnPlayerDeath

```csharp
object OnPlayerDeath(BasePlayer instance, HitInfo info)
```

- **Returns:** Non-null cancels death processing (base Die and SleepingBag.OnPlayerDeath do not run, so no corpse). Not fired when the player is wounded instead.
- **When it runs:** A player is dying.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerDisconnected

```csharp
void OnPlayerDisconnected(BasePlayer basePlayer, string strReason)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Injected before basePlayer.OnDisconnected().
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerHealthChange

```csharp
object OnPlayerHealthChange(BasePlayer instance, float oldvalue, float newvalue)
```

- **Returns:** Non-null skips the base OnHealthChanged logic.
- **When it runs:** A player's health is changing.
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerInput

```csharp
object OnPlayerInput(BasePlayer instance, InputState serverInput)
```

- **Returns:** Non-null skips the rest of the tick processing (also skips spectating handling).
- **When it runs:** Fired inside OnReceiveTick, many times per second per player.
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerKicked

```csharp
void OnPlayerKicked(BasePlayer instance, string reason, bool reserveSlot)
```

- **Returns:** No effect: the return value is ignored. A second overload (Connection connection, string toString) fires from an EAC action.
- **When it runs:** A player was kicked.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerMetabolize

```csharp
void OnPlayerMetabolize(PlayerMetabolism instance, BaseCombatEntity ownerEntity, float delta)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Runs after ServerUpdate of the metabolism.
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerOfflineChat

```csharp
object OnPlayerOfflineChat(ulong playerId, string playerName, string message, Chat.ChatChannel channel)
```

- **Returns:** The result is returned to the caller (Rust+ app chat); exact effect not read.
- **When it runs:** Chat from the Rust+ app for an offline player.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerRecover

```csharp
object OnPlayerRecover(BasePlayer instance)
```

- **Returns:** Non-null prevents recovery (default health restore skipped).
- **When it runs:** Fires from RecoverFromWounded.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerRecovered

```csharp
void OnPlayerRecovered(BasePlayer instance)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** A player recovered from wounded.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerRespawn

```csharp
object OnPlayerRespawn(BasePlayer instance, BasePlayer.SpawnPoint spawnPoint); object OnPlayerRespawn(BasePlayer player, SleepingBag sleepingBag2)
```

- **Returns:** Return a BasePlayer.SpawnPoint (or SleepingBag, matching the overload) to replace where the player spawns; any other value is ignored.
- **When it runs:** A player is about to respawn.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerRespawned

```csharp
void OnPlayerRespawned(BasePlayer instance)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Injected in RespawnAt.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerSetInfo

```csharp
void OnPlayerSetInfo(Connection connection, string key, string val)
```

- **Returns:** No effect: the return value is ignored. A ServerMgr.ClientReady overload (Connection, string name, string value) also exists.
- **When it runs:** A client set an info key.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerSleep

```csharp
void OnPlayerSleep(BasePlayer instance)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Injected after the IsSleeping() early-out.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerSleepEnd

```csharp
object OnPlayerSleepEnd(BasePlayer instance)
```

- **Returns:** Documented as cancellable (runs before EndSleeping); the exact effect of the return was not read.
- **When it runs:** A player is about to wake from sleep.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (inferred)

### OnPlayerSleepEnded

```csharp
void OnPlayerSleepEnded(BasePlayer instance)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** A player finished waking from sleep.
- **Frameworks:** oxide, carbon
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerTick

```csharp
object OnPlayerTick(BasePlayer instance, PlayerTick msg, bool wasPlayerStalled)
```

- **Returns:** Non-null skips the whole tick handling (movement). Can freeze or rubber-band the player.
- **When it runs:** Client tick received.
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerUnbanned

```csharp
void OnPlayerUnbanned(string playerName, ulong steamId, string address)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Fires only for entries whose group was Banned and only after server init.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPlayerWound

```csharp
object OnPlayerWound(BasePlayer instance, HitInfo info)
```

- **Returns:** Non-null cancels wounding. Skipped if already wounded. OnPlayerWounded does not exist.
- **When it runs:** A player is about to be wounded.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnRunPlayerMetabolism

```csharp
object OnRunPlayerMetabolism(PlayerMetabolism instance, BaseCombatEntity ownerEntity, float delta)
```

- **Returns:** Non-null skips the metabolism run.
- **When it runs:** Metabolism update for a player.
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnUserChat

```csharp
object OnUserChat(IPlayer iplayer, string message)
```

- **Returns:** Covalence twin; its result is used only if OnPlayerChat returned null.
- **When it runs:** Covalence chat hook.
- **Frameworks:** oxide
- **Performance:** medium
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnUserCommand

```csharp
object OnUserCommand(IPlayer, string, string[])
```

- **Returns:** Covalence twin of OnPlayerCommand. The return type is inferred to match (non-null blocks); this was not read directly. Parameter names were not recorded.
- **When it runs:** Covalence chat command hook.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (inferred)

### OnUserConnected

```csharp
void OnUserConnected(IPlayer iplayer)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Covalence connect hook. Fires first, before OnPlayerConnected.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnUserDisconnected

```csharp
void OnUserDisconnected(IPlayer iplayer, string reason)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Covalence disconnect hook. Fires before Covalence removes the player.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)


## Resource

### OnCollectiblePickup

```csharp
object OnCollectiblePickup(CollectibleEntity entity, BasePlayer player, bool eat)
```

- **Returns:** Non-null cancels. Older docs listed a 3-argument form with Item.
- **When it runs:** A player picks up a collectible.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnDispenserBonus

```csharp
object OnDispenserBonus(ResourceDispenser dispenser, BasePlayer player, Item item)
```

- **Returns:** Return an Item to replace the bonus item.
- **When it runs:** Bonus item from a dispenser.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnDispenserGather

```csharp
object OnDispenserGather(ResourceDispenser dispenser, BasePlayer player, Item item)
```

- **Returns:** Non-null stops the default ownership/giving. The item is already created, so you must hand it out.
- **When it runs:** A player gathers from a resource dispenser, once per hit.
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnGrowableGather

```csharp
object OnGrowableGather(GrowableEntity plant, BasePlayer player, bool eat)
```

- **Returns:** Non-null cancels picking.
- **When it runs:** A player gathers from a growable plant. OnCropGather does not exist.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)


## Server

### CanClientLogin

```csharp
object CanClientLogin(Connection connection)
```

- **Returns:** A string rejects with that string as the reason; false rejects with the ConnectionRejected message; null or true allows. A non-null result masks CanUserLogin, but both hooks are still called.
- **When it runs:** Login check with the Connection object.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### CanUserLogin

```csharp
object CanUserLogin(string playerName, string connectionId, string connectionIp)
```

- **Returns:** A string or false rejects; true does NOT reject; null allows. The IP has the port stripped. Fires before a BasePlayer exists.
- **When it runs:** Covalence login check.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### Init

```csharp
void Init()
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Earliest plugin hook. Runs before dependencies are available. An exception aborts the load.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### LoadDefaultConfig

```csharp
void LoadDefaultConfig()
```

- **Returns:** Not examined; the Plugin base method is overridden to write default config.
- **When it runs:** Override to create the default configuration. Listed under Server; not examined further.
- **Frameworks:** oxide, carbon
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (unverified)

### LoadDefaultMessages

```csharp
void LoadDefaultMessages()
```

- **Returns:** Not examined; override to register default lang messages.
- **When it runs:** Override to register default messages. Listed under Server; not examined further.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (unverified)

### Loaded

```csharp
void Loaded()
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Runs after Init, just before the plugin is registered. An exception rolls the load back.
- **Frameworks:** oxide, carbon
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnFrame

```csharp
void OnFrame(float delta)
```

- **Returns:** No effect: the return value is ignored. Hook page lists object[] args; the plugin method takes float delta.
- **When it runs:** Called each frame.
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnNewSave

```csharp
void OnNewSave(string strFilename)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Fires when the save file does not exist (new map or wipe).
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPluginLoaded

```csharp
void OnPluginLoaded(Plugin plugin)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Any plugin finished loading. Not the same as Loaded.
- **Frameworks:** oxide, carbon
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnPluginUnloaded

```csharp
void OnPluginUnloaded(Plugin plugin)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Any plugin was unloaded.
- **Frameworks:** oxide, carbon
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnRconCommand

```csharp
object OnRconCommand(IPAddress ipAddress, string command, string[] args)
```

- **Returns:** Non-null blocks the command. A second overload with IPEndPoint UserEndPoint is documented on RemoteConsole.OnMessage (inferred).
- **When it runs:** An RCON command arrived.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnRconMessage

```csharp
object OnRconMessage(IPAddress ipAddress, RemoteMessage message)
```

- **Returns:** Non-null blocks the message.
- **When it runs:** An RCON message arrived.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnServerCommand

```csharp
object OnServerCommand(ConsoleSystem.Arg arg); object OnServerCommand(string cmd, string[] args)
```

- **Returns:** Non-null blocks the command. chat.say, teamsay and localsay are not passed to this hook.
- **When it runs:** A server console command ran. Two forms exist (game and Covalence).
- **Frameworks:** oxide
- **Performance:** medium
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnServerInitialized

```csharp
void OnServerInitialized(bool serverInitialized)
```

- **Returns:** No effect: the return value is ignored. Oxide also accepts the parameterless form (inferred).
- **When it runs:** Server finished starting. For a plugin loaded after boot, Oxide calls it with false on load.
- **Frameworks:** oxide, carbon
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnServerMessage

```csharp
object OnServerMessage(string message, string username, string color, ulong userid)
```

- **Returns:** Documented as returning a value to override; the exact effect of the return value was not read.
- **When it runs:** Patched on ConVar.Chat.Broadcast.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (inferred)

### OnServerSave

```csharp
void OnServerSave()
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Fires at the start of the automated server save.
- **Frameworks:** oxide
- **Performance:** low
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnServerShutdown

```csharp
void OnServerShutdown()
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** The server is shutting down.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnTick

```csharp
void OnTick()
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Runs every server tick (injected into ServerMgr.DoTick).
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnUserApprove

```csharp
object OnUserApprove(Connection connection)
```

- **Returns:** A non-null result is returned to the game as the patch result; the exact stock effect of a non-null return was not read.
- **When it runs:** Called after login checks during approval.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (inferred)

### OnUserApproved

```csharp
object OnUserApproved(string username, string userid, string ipaddr)
```

- **Returns:** Same result path as OnUserApprove (specific result, else Covalence result). The docs say object, the lifecycle guide says void; use the patched call.
- **When it runs:** Covalence twin of OnUserApprove.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnUserBanned

```csharp
void OnUserBanned(string playerName, string steamId, string Address, string reason, long expiry)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Covalence ban hook (string ids).
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnUserKicked

```csharp
void OnUserKicked(IPlayer iplayer, string reason)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Covalence kick hook.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnUserUnbanned

```csharp
void OnUserUnbanned(string playerName, string steamId, string address)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Covalence unban hook. Same conditions as OnPlayerUnbanned.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### Unload

```csharp
void Unload()
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Runs when the plugin is unloaded, after hook routing is disabled. Clean up timers and UI here.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)


## Structure

### CanBuild

```csharp
object CanBuild(Planner planner, Construction construction, Construction.Target target)
```

- **Returns:** Non-null cancels placement, silently (no client message).
- **When it runs:** A player is trying to place a building part.
- **Frameworks:** oxide
- **Performance:** medium
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### CanChangeGrade

```csharp
object CanChangeGrade(BasePlayer player, BuildingBlock instance, BuildingGrade.Enum iGrade, ulong iSkin)
```

- **Returns:** A bool is honoured and overrides the permission check.
- **When it runs:** Decides whether a player may change a block's grade.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnCupboardAuthorize

```csharp
object OnCupboardAuthorize(BuildingPrivlidge privlidge, BasePlayer player)
```

- **Returns:** Non-null cancels the authorize. A VehiclePrivilege overload also exists. The game class is spelled BuildingPrivlidge.
- **When it runs:** A player is authorizing on a tool cupboard.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnDoorOpened

```csharp
void OnDoorOpened(Door instance, BasePlayer player)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** A door was opened.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnEntityBuilt

```csharp
void OnEntityBuilt(Planner instance, UnityEngine.GameObject gameObject)
```

- **Returns:** No effect: the return value is ignored. Use gameObject.ToBaseEntity() to get the entity.
- **When it runs:** Called after placement with the placed GameObject.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnStructureUpgrade

```csharp
object OnStructureUpgrade(BuildingBlock instance, BasePlayer player, BuildingGrade.Enum type, ulong skin)
```

- **Returns:** Non-null cancels the upgrade, before the affordability check.
- **When it runs:** A building block is about to be upgraded.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnStructureUpgraded

```csharp
void OnStructureUpgraded(BuildingBlock instance, BasePlayer player, BuildingGrade.Enum type, ulong skin)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** Fires after the upgrade (same parameters as OnStructureUpgrade).
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)


## Team

### OnTeamAcceptInvite

```csharp
object OnTeamAcceptInvite(RelationshipManager.PlayerTeam team, BasePlayer player)
```

- **Returns:** Non-null cancels.
- **When it runs:** A player accepts a team invite.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnTeamCreate

```csharp
object OnTeamCreate(BasePlayer player)
```

- **Returns:** Non-null cancels creation.
- **When it runs:** A player is creating a team.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnTeamLeave

```csharp
object OnTeamLeave(RelationshipManager.PlayerTeam team, BasePlayer player)
```

- **Returns:** Non-null cancels.
- **When it runs:** A player leaves a team.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnTeamMemberInvite

```csharp
object OnTeamMemberInvite(RelationshipManager.PlayerTeam team, BasePlayer inviter, ulong targetUserId, bool offline)
```

- **Returns:** Non-null cancels the invite. The last argument is the literal true (offline invite) or false (online invite).
- **When it runs:** A player is inviting someone to a team. OnTeamInvite does not exist.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)


## Weapon

### OnRocketLaunched

```csharp
void OnRocketLaunched(BasePlayer player, BaseEntity entity)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** A player launched a rocket.
- **Frameworks:** oxide
- **Performance:** not noted
- **Source:** https://docs.oxidemod.com/hooks/ (verified)

### OnWeaponFired

```csharp
void OnWeaponFired(BaseProjectile projectile, BasePlayer player, ItemModProjectile mod, ProtoBuf.ProjectileShoot projectileShoot)
```

- **Returns:** No effect: the return value is ignored.
- **When it runs:** A projectile weapon was fired.
- **Frameworks:** oxide
- **Performance:** hot
- **Source:** https://docs.oxidemod.com/hooks/ (verified)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
