---
id: P19
title: Item blacklists
summary: Blocks configured items from being crafted or moved through verified hooks, with shortname validation and an admin bypass permission.
level: i
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /blacklist
permissions:
  - itemblacklist.bypass
  - itemblacklist.admin
dependencies:
  - None
lessons:
  - L041
  - L044
  - L045
  - L050
  - L054
  - L057
  - L062
  - L065
  - L066
  - L068
  - L094
---

## Overview

ItemBlacklist keeps chosen items out of play by refusing to craft them and refusing to move them between inventory slots and containers. Administrators manage the list in game or in the configuration file. A bypass permission lets staff handle blacklisted items.

## Features

- Blocks crafting through `CanCraft` and moving through `CanMoveItem`; each can be turned off.
- Shortnames are validated for characters and length, and checked against the game's item list.
- `/blacklist list | add | remove` for administrators; changes are saved to the configuration.
- Messages to the player, rate limited per player.
- A bypass permission and a separate admin permission.
- Cheap hot path: the move hook returns immediately when nothing is listed or the item is not listed.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/blacklist list` | `itemblacklist.admin` | Lists blacklisted shortnames. |
| `/blacklist add <shortname>` | `itemblacklist.admin` | Adds a known item shortname and saves the configuration. |
| `/blacklist remove <shortname>` | `itemblacklist.admin` | Removes a shortname and saves the configuration. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `itemblacklist.bypass` | Ignored by both the craft and the move rules. |
| `itemblacklist.admin` | May use `/blacklist`. |

## Configuration

File: `oxide/config/ItemBlacklist.json` (Carbon: `carbon/configs/ItemBlacklist.json`).

- **Blacklisted item shortnames**: internal names such as `rocket.launcher`, not display names. Lower-cased and trimmed; malformed entries are ignored with a warning; unknown names are kept but warned about. At most 200 entries are used.
- **Block crafting** and **Block moving**: switch each rule.
- **Seconds between messages**: 1 to 600.

```json file=ItemBlacklist.config.example.json
{
  "Blacklisted item shortnames": [
    "rocket.launcher",
    "explosive.timed"
  ],
  "Block crafting": true,
  "Block moving": true,
  "Seconds between messages": 5
}
```

## Dependencies

None.

## Installation

1. Copy `ItemBlacklist.cs` into `oxide/plugins` (Carbon: `carbon/plugins`).
   - Windows (PowerShell): `Copy-Item .\ItemBlacklist.cs "C:\rustserver\oxide\plugins\ItemBlacklist.cs"`
   - Ubuntu (bash): `cp ./ItemBlacklist.cs ~/rustserver/oxide/plugins/ItemBlacklist.cs`
2. Check the console for the load message or a compiler error.
3. Edit the generated configuration if you like.
4. Grant permissions: `oxide.grant group admin itemblacklist.admin` and `oxide.grant group admin itemblacklist.bypass` (Carbon: `c.grant group ...`).
5. Reload after file edits: `oxide.reload ItemBlacklist` (Carbon: `c.reload ItemBlacklist`).

Replace the example paths with your own server folder.

## Customization

- Fill the list with your own shortnames, or switch off moving to block crafting only.
- Change the message texts in `oxide/lang/en/ItemBlacklist.json`.
- Change `MaxListed` or the message interval.
- Add rules per container type once you have confirmed the container members in your IDE.

## Expected behavior

If the plugin loads you should see a configuration file. A normal player trying to craft a blacklisted item should be refused with a message; trying to drag a blacklisted item to another slot should snap back with a message. A holder of the bypass permission should be unaffected. `/blacklist add foo` should answer that the item is unknown; `/blacklist add wood` should add it and write the file.

## Known limitations

- Moving blocks every move of a listed item, including organising the inventory and dropping through the move route; items already owned stay in place but cannot be rearranged. Items can still enter inventories by other routes (looting without the move path, admin spawns, other plugins).
- Only the first documented `CanCraft` form is handled; the `(PlayerBlueprints, ItemDefinition, int)` form carries no crafter and is not implemented. How Oxide delivers that three-argument call to this four-parameter method is not confirmed; check the console for hook errors after crafting on a test server.
- `CanMoveItem` is a hot hook; keep the list short.
- The player is found with `ItemCrafter.owner` and `PlayerInventory.baseEntity`, both unconfirmed. If they are wrong the plugin will not compile or will treat the player as unknown; the blacklist still applies but bypass and messages do not.
- `/blacklist add` writes the whole configuration file, so comments added by hand are lost (JSON has none anyway).

## Qualification status

- Source-reviewed only; not compiled; not executed on a Rust server.
- Oxide status: source-level compatible in intent, not run.
- Carbon status: not run.
- Unverified assumptions that matter here: `ItemCrafter.owner`; `PlayerInventory.baseEntity`; `ItemBlueprint.targetItem.shortname`; `Item.info.shortname`; `ItemManager.FindItemDefinition`; `BasePlayer.ChatMessage` and `IsConnected`; the exact `CanMoveItem` parameter types on your Rust build; and that Carbon fires `CanCraft` and `CanMoveItem` identically.
