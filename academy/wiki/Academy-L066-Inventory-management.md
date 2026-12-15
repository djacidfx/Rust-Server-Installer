[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L066 Inventory management

| | |
| --- | --- |
| Module | 8 · Gameplay modifications |
| Level | Intermediate |
| Time | About 45 minutes |
| Framework | Oxide |

**What you will learn**

- Name the main, belt and wear containers of a player's inventory and say what each holds
- Count items with GetAmount and remove them with Take only after checking the player has enough
- Move an item between containers with MoveToContainer and explain the allowStack argument
- Use the item and container hooks with the correct return rules and avoid hook loops
- Build a two-step confirmation for a destructive inventory command

**Before you start**

- [L041 Items and inventory events](Academy-L041-Items-and-inventory-events)
- [L063 Player objects](Academy-L063-Player-objects)
- [L065 Item creation and distribution](Academy-L065-Item-creation-and-distribution)
- [L050 Arguments and input validation](Academy-L050-Arguments-and-input-validation)


## In plain English

A player's **inventory** is the set of places where their items live. Rust splits it into separate **containers**. A container is a numbered list of slots that each hold at most one item stack (a **stack** is several identical items shown as one slot, such as 300 wood). A player has three main containers:

- **Main**: the large grid of slots the player sees when they open the inventory.
- **Belt**: the small row of slots at the bottom of the screen, used for tools and weapons you want to switch to quickly.
- **Wear**: the clothing and armour slots.

In plugin code the player's inventory object is `player.inventory`, and its three containers are `containerMain`, `containerBelt` and `containerWear`. A published plugin (linked under Further reading) uses those names, along with several actions: moving an item to a container, counting how many of one item type a player holds, taking a number of items away, stripping an inventory completely, and dropping an item into the world.

This lesson teaches how to use those actions without breaking the game or opening a duplication hole. It builds a plugin with three commands:

- `/itemcount <shortname>` tells a player how many of that item they carry in total.
- `/discard <shortname> <amount>` destroys that many of the player's own items, after checking they really have them. It is the opposite of [L065](Academy-L065-Item-creation-and-distribution): instead of creating items it removes them.
- `/clearinv <player>` for administrators, which strips a player's inventory but only after a second confirming command.

You also learn about the item hooks. A **hook** is a method the server calls when something happens. Inventory hooks run for every item change on the server, so they are the most performance-sensitive hooks in this course, and the lesson shows how to use them without creating endless loops.

## Compatibility and framework notes

This lesson targets **Oxide** in the Oxide-style dialect and is expected to load on **Carbon**, source-reviewed only. Nothing here was compiled or run.

- Folders: `oxide/plugins` (Carbon: `carbon/plugins`). Permission commands: `oxide.grant` (Carbon: `c.grant`).
- Hook signatures below are from the Oxide hook data. Oxide's documentation does not mark which hooks exist in Carbon, so Carbon parity is **unverified**; check Carbon's own hook reference.

| Hook | Signature | Return rule |
| --- | --- | --- |
| `OnItemAddedToContainer` | `void (ItemContainer container, Item item, BasePlayer sourcePlayer)` | none; runs after the item is inserted; `sourcePlayer` may be null |
| `OnItemRemovedFromContainer` | `void (ItemContainer container, Item item, BasePlayer sourcePlayer)` | none; runs after removal |
| `CanMoveItem` | `object (Item item, PlayerInventory playerLoot, ItemContainerId targetContainer, int targetSlot, int amount, ItemMoveModifier modifier)` | any non-null cancels the move |
| `CanAcceptItem` | `object (ItemContainer container, Item item, int targetPos, BasePlayer player)` | return an `ItemContainer.CanAcceptResult` (`CanAccept`, `CannotAccept`, `CannotAcceptRightNow`); other types are ignored |
| `OnItemAction` | `object (Item item, string action, BasePlayer player)` | any non-null cancels the action; `action` is the command text sent by the client |
| `OnMaxStackable` | `object (Item item)` | return an `int` to set the maximum stack size; other types are ignored |

> **Unverified:** Game members such as `PlayerInventory`, `ItemContainer`, `Item`, `containerMain`, `containerBelt`, `containerWear`, `MoveToContainer`, `Strip`, `GetAmount` and `Take` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** A published plugin uses these expressions: `player.inventory.containerMain`, `containerBelt`, `containerWear`, `item.MoveToContainer(container, position, allowStack)`, `player.inventory.Strip()`, `inventory.GetAmount(id)`, `inventory.Take(null, id, amount)`, `ItemManager.FindItemDefinition(...)`, and `item.Drop(player.GetDropPosition(), player.GetDropVelocity())`. The sources used for this course do not confirm: the return types of `MoveToContainer`, `Take` and `Strip`; the parameter types of `FindItemDefinition` (this lesson passes a shortname string); the meaning of the position `-1`; and members such as an item's `amount`, its definition's `shortname`, or a container's item list and capacity. The complete example keeps its unconfirmed assumptions to the ones named here: `FindItemDefinition` taking a shortname, and `itemid` on the result.

## Step by step

### Part A: install and grant permissions

1. Create `InventoryTools.cs` (exact capitalisation) and paste in the code from "Complete example".
2. Copy it into the plugin folder.

   Windows (PowerShell), Oxide:

   ```powershell
   Copy-Item .\InventoryTools.cs "C:\rustserver\oxide\plugins\InventoryTools.cs"
   ```

   Ubuntu (bash), Oxide:

   ```bash
   cp ./InventoryTools.cs ~/rustserver/oxide/plugins/InventoryTools.cs
   ```

   On Carbon use `carbon/plugins`.
3. Grant the player permission and, for yourself, the administrator permission:

   ```text
   oxide.grant user 76561198000000000 inventorytools.use
   oxide.grant user 76561198000000000 inventorytools.admin
   ```

   On Carbon: `c.grant ...`. Replace the id with your SteamID64.

### Part B: try the commands

4. Collect a few stones, then type `/itemcount stones`. The reply should show the number you hold across all your containers (the game decides whether the count includes all three; see Expected behavior).
5. Type `/discard stones 3`. You should lose three stones. Type `/discard stones 99999` and expect a refusal.
6. As administrator, type `/clearinv <part of a name>`. The first time you should be told to repeat the command to confirm. Repeat it within fifteen seconds to run it. Use a test account, not a real player.

### Part C: look at the container members in your editor

7. With your server's assemblies referenced, type `player.inventory.` in a command handler and read the member list. Open `ItemContainer` and `Item` with "Go to definition" and write down the names of two members you find (for example how to list the items in a container). Mark them unverified until you have tested them on a development server. Do not copy assemblies or decompiled text anywhere public.

## Complete example

**InventoryTools.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("Inventory Tools", "WildCat Studio", "1.0.0")]
    [Description("Safe inventory commands: count, discard and a confirmed admin clear.")]
    public class InventoryTools : RustPlugin
    {
        private const string PermUse = "inventorytools.use";
        private const string PermAdmin = "inventorytools.admin";
        private const int MaxDiscardPerCommand = 1000;
        private const double ConfirmSeconds = 15.0;

        // Pending admin confirmations: admin id -> (target id, time asked)
        private readonly Dictionary<ulong, PendingClear> pending = new Dictionary<ulong, PendingClear>();

        private class PendingClear
        {
            public ulong TargetId;
            public DateTime AskedAt;
        }

        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
            permission.RegisterPermission(PermAdmin, this);
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            pending.Remove(player.userID);
        }

        private void Unload()
        {
            pending.Clear();
        }

        [ChatCommand("itemcount")]
        private void CmdItemCount(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use /itemcount.");
                return;
            }

            if (args == null || args.Length != 1)
            {
                player.ChatMessage("Usage: /itemcount <shortname>");
                return;
            }

            ItemDefinition definition = ItemManager.FindItemDefinition(args[0].ToLowerInvariant());
            if (definition == null)
            {
                player.ChatMessage("Unknown item shortname.");
                return;
            }

            int owned = player.inventory.GetAmount(definition.itemid);
            player.ChatMessage("You carry " + owned + " x " + args[0].ToLowerInvariant() + ".");
        }

        [ChatCommand("discard")]
        private void CmdDiscard(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use /discard.");
                return;
            }

            if (args == null || args.Length != 2)
            {
                player.ChatMessage("Usage: /discard <shortname> <amount>");
                return;
            }

            int amount;
            if (!int.TryParse(args[1], out amount) || amount < 1 || amount > MaxDiscardPerCommand)
            {
                player.ChatMessage("The amount must be a whole number from 1 to " + MaxDiscardPerCommand + ".");
                return;
            }

            ItemDefinition definition = ItemManager.FindItemDefinition(args[0].ToLowerInvariant());
            if (definition == null)
            {
                player.ChatMessage("Unknown item shortname.");
                return;
            }

            // Check first, then take. Never take more than the player really has.
            int owned = player.inventory.GetAmount(definition.itemid);
            if (owned < amount)
            {
                player.ChatMessage("You only carry " + owned + " of that item.");
                return;
            }

            player.inventory.Take(null, definition.itemid, amount);

            Puts(player.displayName + " (" + player.UserIDString + ") discarded " + amount + " x " + args[0].ToLowerInvariant());
            player.ChatMessage("Discarded " + amount + " x " + args[0].ToLowerInvariant() + ".");
        }

        [ChatCommand("clearinv")]
        private void CmdClearInv(BasePlayer admin, string command, string[] args)
        {
            if (admin == null) return;

            if (!permission.UserHasPermission(admin.UserIDString, PermAdmin))
            {
                admin.ChatMessage("You do not have permission to use /clearinv.");
                return;
            }

            if (args == null || args.Length == 0)
            {
                admin.ChatMessage("Usage: /clearinv <player name or id>");
                return;
            }

            BasePlayer target = FindSingleOnline(string.Join(" ", args).Trim());
            if (target == null)
            {
                admin.ChatMessage("Exactly one online player must match that text.");
                return;
            }

            if (!target.IsConnected || !target.IsAlive())
            {
                admin.ChatMessage("That player is not connected and alive.");
                return;
            }

            PendingClear request;
            bool confirmed = pending.TryGetValue(admin.userID, out request)
                && request.TargetId == target.userID
                && (DateTime.UtcNow - request.AskedAt).TotalSeconds <= ConfirmSeconds;

            if (!confirmed)
            {
                pending[admin.userID] = new PendingClear { TargetId = target.userID, AskedAt = DateTime.UtcNow };
                admin.ChatMessage("This will remove ALL items from " + target.displayName + ". Repeat the same command within " + (int)ConfirmSeconds + " seconds to confirm.");
                return;
            }

            pending.Remove(admin.userID);
            target.inventory.Strip();

            Puts(admin.displayName + " (" + admin.UserIDString + ") cleared the inventory of " + target.displayName + " (" + target.UserIDString + ")");
            admin.ChatMessage("Inventory cleared for " + target.displayName + ".");
        }

        private BasePlayer FindSingleOnline(string search)
        {
            if (string.IsNullOrWhiteSpace(search) || search.Length > 64) return null;

            BasePlayer found = null;
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate == null) continue;
                if (candidate.UserIDString == search) return candidate;

                string name = candidate.displayName;
                if (name != null && name.IndexOf(search, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    if (found != null) return null;
                    found = candidate;
                }
            }

            return found;
        }
    }
}
```

The next fragments show other inventory actions and hooks. They use only expressions seen in a published plugin or signatures from the hook data, but are not complete files.

*Fragment, not a complete file:*

```csharp
// Move an item into the player's belt. The call shape is confirmed from a published plugin;
// what it returns, and what a position of -1 means, are not confirmed. Check in your IDE.
item.MoveToContainer(player.inventory.containerBelt, 0, true);
```

*Fragment, not a complete file:*

```csharp
// A hook that runs after EVERY item is added to ANY container on the server.
// Keep it tiny and never create or move items from inside it without a guard.
private void OnItemAddedToContainer(ItemContainer container, Item item, BasePlayer sourcePlayer)
{
    if (sourcePlayer == null) return;
    // count or note something cheap here, or better: do not subscribe at all
}
```

*Fragment, not a complete file:*

```csharp
// Cancel a move by returning any non-null value. Be precise about WHEN you cancel.
private object CanMoveItem(Item item, PlayerInventory playerLoot, ItemContainerId targetContainer, int targetSlot, int amount, ItemMoveModifier modifier)
{
    return null; // null lets the move happen
}
```

## How the code works

### Constants and the pending requests

The constants name the two permissions and two limits so that no number appears unexplained in the code. `MaxDiscardPerCommand` caps one command at 1,000 items. `ConfirmSeconds` is how long an administrator has to repeat `/clearinv`.

`pending` is a dictionary that remembers, for each administrator id, which target they asked about and when. We store plain ids and a time, never player objects, as taught in [L063](Academy-L063-Player-objects).

### `/itemcount`

The command checks the caller and the permission, requires exactly one argument and finds the **item definition** for that shortname with `ItemManager.FindItemDefinition`. If the definition is missing, the shortname is unknown and the command stops. Otherwise `player.inventory.GetAmount(definition.itemid)` returns how many of that type the player holds. `itemid` is the number the game uses to identify the item type. The published plugin shows `GetAmount` taking such an id and `ItemManager.itemDictionaryByName[shortname].itemid` as a way to reach it; this lesson passes a shortname to `FindItemDefinition` and reads `.itemid`, which you should confirm in your editor.

### `/discard`

This command parses the amount with `int.TryParse` and refuses values below 1 or above the cap, finds the definition, and then does the step that matters most: it **counts first and takes second**. If the player holds fewer than they asked to discard, the command refuses. Only then does `player.inventory.Take(null, definition.itemid, amount)` remove the items. The first argument `null` is the form the confirmed expression uses. Checking before taking means the plugin never asks the game to remove more than exists, and it never relies on the behaviour of an over-large request.

The command writes a console line. If a player later claims an item was "lost", the log is the evidence.

### `/clearinv`

An inventory clear is destructive, so the command asks for confirmation. On the first use for a given target, the plugin stores a pending request and prints a warning. Only a second identical command from the same administrator for the same target, within 15 seconds, runs `target.inventory.Strip()`. A mistyped name therefore does not clear the wrong player on the first try, because the warning shows the name that was matched. The administrator, the target and the time are logged.

### The fragments

`MoveToContainer(container, position, allowStack)` is the confirmed shape for moving an item. The third argument says whether the item may be merged into an existing stack. If it is false, a stack of 50 wood moved onto another stack of wood may refuse to combine, depending on the game's rules.

`OnItemAddedToContainer` and `OnItemRemovedFromContainer` run **after** the change and cannot cancel it. They also run for items that your own plugin adds. If your handler creates or moves an item, that action triggers the same hook again, so a handler without a guard can loop without end.

`CanMoveItem` runs **before** a move and cancels it when you return any non-null value. `CanAcceptItem` is different: it expects an `ItemContainer.CanAcceptResult` (`CanAccept`, `CannotAccept` or `CannotAcceptRightNow`), and a value of any other type is ignored. Returning `false` from `CanAcceptItem` therefore does nothing. This is the kind of rule that differs per hook and that [L044](Academy-L044-Hook-return-values-and-plugin-conflicts) warns about.

## Expected behavior

If the plugin loads, three chat commands are expected to be available. `/itemcount stones` is expected to answer with a number, and the number is expected to change after you pick up or drop stones. Whether the count covers items in all three containers depends on how the game implements `GetAmount`; this is not stated in the sources used, so verify it by moving stones between containers and counting again.

`/discard stones 3` is expected to reduce your stones by three and write one console line. Asking for more than you carry is expected to be refused with the number you hold. `/clearinv` is expected to warn first and only act on the repeat. After the clear, the target's items are expected to be gone. What the game does with worn items in that case follows the game's own `Strip()` behaviour, which was not confirmed here.

## Common mistakes

| Mistake | Symptom | Fix |
| --- | --- | --- |
| Using the display name in `/itemcount` (for example `Stone`) | "Unknown item shortname" | Use the lower-case shortname |
| Calling `Take` without checking `GetAmount` first | Unclear result or lost items | Count first, take second |
| Creating or moving items inside `OnItemAddedToContainer` | The server lags or the console fills with repeated activity | Add a guard (a flag or a check that the item is yours), or avoid the hook |
| Returning `false` from `CanAcceptItem` | Nothing is blocked | Return a `CanAcceptResult` value |
| Using `CanMoveItem` and returning `true` to "allow" | The move is cancelled | Return null to allow; any non-null cancels |
| Storing `Item` or `BasePlayer` objects for later | Null errors when they disappear | Store ids or shortnames and look up again |
| Clearing without confirming | An administrator's typo strips a real player | Use a two-step confirmation and log it |
| Treating `Strip()` as reversible | Items are lost forever | Warn, confirm and consider saving a backup list first |

## Troubleshooting

- **"Unknown item shortname" for an item that exists.** Check the spelling and use lower case. If it is right, your build of the game may have renamed the item; check its shortname in your editor or on a current community list.
- **`/itemcount` shows 0 although you hold the item.** The count may not include every container. Test by moving the item between belt and main inventory.
- **Compile error on `Take` or `GetAmount`.** The parameters may have changed in an update. Open the type in your editor.
- **A hook method never runs.** Check the exact signature against the hook table; a wrong parameter list means the method is not matched. A private method is fine.
- **Server lag after adding an inventory hook.** Remove the hook, or reduce its body to a single early return, and measure again.

## Security considerations

### The naive version

*Fragment, not a complete file:*

```csharp
// UNSAFE: do not use.
[ChatCommand("discard")]
private void CmdDiscard(BasePlayer player, string command, string[] args)
{
    int id = ItemManager.FindItemDefinition(args[0]).itemid;
    player.inventory.Take(null, id, int.Parse(args[1]));
}
```

This is unsafe because it has no permission check, assumes both arguments exist, assumes the item name is valid (an unknown name makes the first call return nothing and the next line fail), uses `int.Parse` on text so a negative or non-numeric value misbehaves, and never checks how many items the player actually has. A negative amount in code like this is the classic way to turn a "remove" command into an unexpected "add" or a crash, depending on how the called method treats it. The safe version validates the range first, counts first and takes after.

### Duplication and other abuse

- **Hook loops and double actions.** A hook that reacts to item changes can duplicate or delete items if it acts on its own changes. Use a guard, and prefer commands over hooks for rewards.
- **Moving items during a state change.** Players can change inventories while your code is about to act. Re-check immediately before acting, and keep the check and the action in the same method with no waiting between them.
- **Callbacks and buttons.** If a menu offers "take all" or "withdraw", the command behind it is an ordinary command that a player can type directly. Check permission, state and arguments in the handler, not only in the menu.
- **Administrator tools are targets.** Anything that strips, gives or moves items for other players must require a permission, confirm, and log both ids.
- **Do not copy decompiled game code** into public repositories or support threads. Reference your own server's assemblies and describe members in your own words.
- **Official paid items.** Facepunch's server guidelines forbid giving paid DLC items to players who do not own them. Do not use inventory tools to move such items around in a way that bypasses ownership. Read the guidelines yourself; this is not legal advice.

## Performance considerations

- `OnItemAddedToContainer`, `OnItemRemovedFromContainer`, `CanMoveItem`, `CanAcceptItem` and `OnMaxStackable` are called for every item operation on the server, including items created by the server itself. `OnMaxStackable` is called whenever a stack size is evaluated. Implement only what you need, return as early as possible, and do not allocate, log or look up in files inside them.
- In a hot hook, do the cheapest test first (for example `sourcePlayer == null`), then the more expensive ones.
- `GetAmount` and `Take` walk the player's containers. For a human command this is fine. Do not call them for every player every second.
- `Strip()` on a very full inventory is a heavy single action. It is acceptable as a rare administrator command.
- Remove entries from `pending` on disconnect and in `Unload`, or the dictionary grows with every administrator who ever asked.
- Plugins that react to every inventory change can become the source of the "hook took N ms" warnings that Oxide logs. If you see them, look at your hooks first.

## Practice exercises

1. Add `/itemcount` support for the shortname `all` that is refused with a helpful message, so players learn that only single items are counted.
2. Change `ConfirmSeconds` to a configuration setting that is clamped between 5 and 60.
3. Add a `/trash` command that works like `/discard` but with a smaller cap of 100 and a cooldown of 3 seconds per player.
4. Add a log line to `/clearinv` that records the confirmation time in seconds between the first and second command.
5. Write a plan, in prose, for a plugin that stops players moving a specific item to the wear container. Name the hook, the return rule, what you would check first for speed, and what you must confirm in your editor.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Before calling `FindItemDefinition`, add `if (args[0].Equals("all", StringComparison.OrdinalIgnoreCase)) { player.ChatMessage("Count one item type at a time, for example /itemcount wood."); return; }`. The plugin would reject it anyway as an unknown shortname, but a clear message teaches the user.

</details>


<details>
<summary>Solution 2</summary>

Add a `Settings` class and configuration loading as in [L064](Academy-L064-Health-hunger-and-hydration) or [L065](Academy-L065-Item-creation-and-distribution), with `public int ConfirmSeconds = 15;`, clamp it in `Loaded` (`if (value < 5) value = 5; if (value > 60) value = 60;`), and replace the constant in the comparison. The message that shows the number of seconds should use the same setting.

</details>


<details>
<summary>Solution 3</summary>

Create a dictionary of last-use times keyed by `userID`, check `(DateTime.UtcNow - last).TotalSeconds < 3` before the rest, record the time before calling `Take`, and remove the entry in `OnPlayerDisconnected`. Reuse the cap-and-count logic from `/discard` with the cap set to 100.

</details>


<details>
<summary>Solution 4</summary>

Read `request.AskedAt` into a `double seconds = (DateTime.UtcNow - request.AskedAt).TotalSeconds;` before removing the pending entry, and include `seconds.ToString("0.0")` in the `Puts` line. The point of the exercise is that the log can show whether a clear was confirmed in a reasonable time.

</details>


<details>
<summary>Solution 5</summary>

Use `CanMoveItem`, which runs before the move and cancels it when you return any non-null value. Check cheaply first (for example whether the item is the type you care about), then whether the target container is the wear container, and only then return a non-null value; otherwise return null. In your editor you must confirm how to identify the item type, how to identify that the target is the wear container from the `ItemContainerId` and slot, and the exact parameter types. Because this hook is hot, do the cheapest test first and avoid allocating.

</details>


## Knowledge check

**Question:** Why does `/discard` count with `GetAmount` before it calls `Take`?

- Because `Take` does not work without counting
- So it never asks the game to remove more items than the player really has
- Because it makes the command faster
- Because Oxide requires it

<details>
<summary>Show the answer</summary>

**Answer:** So it never asks the game to remove more items than the player really has

Validating first avoids over-large or unexpected requests and gives the player a clear message.

</details>


**Question:** What should a `CanAcceptItem` method return to refuse an item?

- `false`
- `true`
- An `ItemContainer.CanAcceptResult` value such as `CannotAccept`
- The item itself

<details>
<summary>Show the answer</summary>

**Answer:** An `ItemContainer.CanAcceptResult` value such as `CannotAccept`

The hook honours only a `CanAcceptResult`; other types are ignored.

</details>


**Question:** What is the main danger of creating an item inside `OnItemAddedToContainer`?

- The item will be invisible
- The new item triggers the same hook again, which can loop and duplicate items
- Oxide forbids it with an error
- The container will be deleted

<details>
<summary>Show the answer</summary>

**Answer:** The new item triggers the same hook again, which can loop and duplicate items

The hook also fires for items your own plugin adds, so changes made inside it need a guard.

</details>


**Question:** Why does `/clearinv` require the command to be repeated?

- To make the server do more work
- To give the administrator a chance to notice they matched the wrong player before something destructive happens
- Because `Strip()` needs two calls
- Because the permission is checked twice

<details>
<summary>Show the answer</summary>

**Answer:** To give the administrator a chance to notice they matched the wrong player before something destructive happens

Confirmation for destructive actions turns a typo into a harmless warning.

</details>


## Further reading

- [Oxide hook index](https://docs.oxidemod.com/hooks/index): find every item and container hook and read its page.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): the game developer's introduction to hooks that block or follow an action.
- [Published Kits plugin on uMod](https://umod.org/plugins/Kits.cs): a real plugin that moves items between the three containers; read it for ideas and never copy it.
- [Oxide development environment guide](https://docs.oxidemod.com/guides/developers/development-environment): how to reference game assemblies so your editor can show `PlayerInventory` and `ItemContainer`.
- [Oxide forum thread "Reference for BasePlayer"](https://oxidemod.org/threads/reference-for-baseplayer.7800/): community explanation of why game types are read from the game's assemblies.


---

← [L065 Item creation and distribution](Academy-L065-Item-creation-and-distribution) | [L067 Resource multipliers](Academy-L067-Resource-multipliers) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
