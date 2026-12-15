---
id: P13
title: Starter kits
summary: Define item kits in the configuration, gate each with its own permission and let players claim them once per wipe or per cooldown.
level: i
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /kit
  - /kitreset
permissions:
  - starterkits.admin
  - "starterkits.kit.<name>"
dependencies:
  - None
lessons:
  - L028
  - L045
  - L050
  - L054
  - L059
  - L063
  - L064
  - L065
  - L066
  - L104
---

## Overview

StarterKits gives server owners named kits made of items. Each kit has its own permission, so you decide which groups may claim which kit. A kit with cooldown `0` can be claimed once per wipe; any other cooldown is in seconds.

The plugin checks permission, player state, cooldown and free inventory space before it records the claim. The claim is saved before the items are created, and handed back if nothing could be given.

## Features

- Any number of kits defined in the configuration, validated at start-up.
- One permission per kit: `starterkits.kit.<name>` (for example `starterkits.kit.starter`).
- Once-per-wipe or cooldown behaviour per kit.
- Inventory-space check so items are not lost.
- Claims cleared automatically by the `OnNewSave` hook and manually by `/kitreset`.
- English messages through the Lang API.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/kit` | Any player | Lists the kits the player has permission for. |
| `/kit <name>` | Players with `starterkits.kit.<name>` | Claims that kit if the claim rules allow it. |
| `/kitreset <SteamID>` | Players with `starterkits.admin` | Clears that player's claims. |
| `/kitreset all` | Players with `starterkits.admin` | Clears every claim (use after a wipe). |

## Permissions

| Permission | Purpose |
| --- | --- |
| `starterkits.kit.<name>` | Registered once for each valid kit in the configuration. Allows claiming that kit. |
| `starterkits.admin` | Allows `/kitreset`. |

## Configuration

File: `oxide/config/StarterKits.json` (Carbon: `carbon/configs/StarterKits.json`). Generated defaults:

```json
{
  "Kits": {
    "starter": {
      "Cooldown seconds (0 = once per wipe)": 0,
      "Items": [
        { "Item shortname": "wood", "Amount": 1000 },
        { "Item shortname": "stones", "Amount": 500 },
        { "Item shortname": "bandage", "Amount": 5 }
      ]
    },
    "daily_supplies": {
      "Cooldown seconds (0 = once per wipe)": 86400,
      "Items": [
        { "Item shortname": "scrap", "Amount": 50 }
      ]
    }
  }
}
```

| Setting | Meaning |
| --- | --- |
| Kit key (`starter`) | The kit name. Use only `a-z`, `0-9` and `_`, up to 24 characters. It becomes part of the permission. |
| `Cooldown seconds (0 = once per wipe)` | `0` for one claim per wipe, otherwise seconds between claims. Negative values reject the kit. |
| `Items` | 1 to 24 entries with `Item shortname` and `Amount` (1 to 100000). Shortnames are checked against the game's item list; one bad item rejects the whole kit and a warning names it. |

Data file: `oxide/data/StarterKits.json` (Carbon: `carbon/data/`). See `StarterKits.data.example.json`.

## Dependencies

None.

## Installation

1. Copy `StarterKits.cs` to `oxide/plugins` (Carbon: `carbon/plugins`). Windows example: `C:\rustserver\oxide\plugins`; Ubuntu example: `/home/rust/server/oxide/plugins`.
2. Wait for the automatic load or run `oxide.reload StarterKits` (Carbon: `c.reload StarterKits`).
3. Read the console line `Loaded N kit(s).` and fix any warnings in the configuration, then reload.
4. Grant kit permissions: `oxide.grant group default starterkits.kit.starter` and `oxide.grant group vip starterkits.kit.daily_supplies`; admins: `oxide.grant user <SteamID> starterkits.admin` (Carbon: `c.grant ...`).
5. In game, type `/kit` then `/kit starter`.

## Customization

- Add kits and items in the configuration; permissions appear after the next reload.
- Change a kit from once-per-wipe to hourly by setting `3600`.
- Give a kit automatically on first spawn: move the claim steps out of `CmdKit` into their own method, then call it from `OnPlayerRespawned` (a hook listed in the Oxide hook documentation). Check the timing of that hook on your build first.
- Add clothing or weapons by adding their shortnames. Equipping items into wear or belt slots is not implemented.
- Add a second language through the Lang API.

## Expected behavior

If the plugin loads you should see `Loaded N kit(s).`. A player with the right permission typing `/kit starter` should receive each item and a confirmation. A repeated claim of a once-per-wipe kit should say it was already claimed. A player without the permission should be refused before any claim is recorded. With a nearly full inventory the plugin should name how many free slots are needed and keep the claim unused.

## Known limitations

- Free-slot counting uses main and belt slots, one slot per item entry; it ignores stacking and the clothing slots.
- Items are given with the game's own add-to-inventory call; where an item lands (belt, main) is the game's choice.
- Wipe detection relies on `OnNewSave`; if the hook runs before the plugin is loaded, claims are not cleared and an admin must run `/kitreset all`.
- A kit with one invalid item is rejected completely.
- Weapons spawn without attachments or ammo; skins and condition are not set.
- Partial failure keeps the claim consumed.
- Permissions for removed kits stay registered until the plugin is reloaded or the server restarted.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here (isolated in the region `Game-member isolation` of the code):

- `ItemManager.FindItemDefinition(string)` returns `null` for unknown names.
- `ItemManager.CreateByName(string, int)` and `BasePlayer.GiveItem(Item)` exist and behave as assumed, including with a full inventory.
- `ItemContainer.capacity` and `ItemContainer.itemList` exist as used.
- `BasePlayer.IsAlive()`, `IsSleeping()`, `IsConnected` and `ChatMessage` come from the game assemblies.
- Timing of `OnNewSave` relative to plugin load after a wipe (hook name and parameter are from the Oxide hook documentation).
- Carbon behaviour of all of the above is not verified.
