---
id: P16
title: Resource multipliers
summary: Multiplies what players gather per resource and per permission tier, using the gather hooks and clamped, validated settings.
level: i
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /rates
permissions:
  - resourcemultipliers.vip
  - resourcemultipliers.elite
dependencies:
  - None
lessons:
  - L043
  - L044
  - L045
  - L054
  - L057
  - L062
  - L067
  - L094
---

## Overview

ResourceMultipliers changes how much a player receives when hitting trees, rocks and ore nodes. Each resource has its own multiplier, and players with a tier permission get an extra factor on top. Every number is clamped so a typing mistake in the configuration cannot hand out absurd stacks.

## Features

- A multiplier per item shortname (for example `wood`, `stones`) and a default for everything else.
- Two permission tiers, `vip` and `elite`; the highest tier a player holds applies.
- Optional multiplication of the bonus item a node gives at the end.
- A combined ceiling, clamped settings, and a hard stack ceiling of 100000.
- Shortnames in the configuration are checked against the game's item list at load; unknown names are ignored with a console warning.
- A short permission cache, cleared whenever a user permission or a user's group membership changes, so the hot gather hook stays cheap. (Changes to a group's own permissions are not detected; see Known limitations.)
- Messages are in the lang file, so owners can translate them.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/rates` | Any player | Shows the player's tier factor, each configured resource multiplier and the default. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `resourcemultipliers.vip` | Applies the `vip` tier multiplier from the configuration. |
| `resourcemultipliers.elite` | Applies the `elite` tier multiplier. If a player holds both, the higher value wins. |

## Configuration

The file is `oxide/config/ResourceMultipliers.json` (Carbon: `carbon/configs/ResourceMultipliers.json`). Settings:

- **Default multiplier**: used for any gathered item not listed. Clamped to 0.1 to 50.
- **Resource multipliers (item shortname)**: item shortname to multiplier, each clamped to 0.1 to 50. Names are lower-cased; unknown names are dropped with a warning.
- **Permission tier multipliers**: only the keys `vip` and `elite` are read. Clamped to 0.1 to 50.
- **Apply to bonus items**: whether `OnDispenserBonus` items are multiplied too.
- **Maximum combined multiplier**: ceiling for resource rate times tier rate (1 to 100).
- **Permission cache seconds**: how long a player's tier is remembered (5 to 3600).

Default file as the plugin generates it (also in `ResourceMultipliers.config.example.json`):

```json file=ResourceMultipliers.config.example.json
{
  "Default multiplier": 1.0,
  "Resource multipliers (item shortname)": {
    "wood": 2.0,
    "stones": 2.0,
    "metal.ore": 1.5,
    "sulfur.ore": 1.5
  },
  "Permission tier multipliers": {
    "vip": 1.5,
    "elite": 2.0
  },
  "Apply to bonus items": true,
  "Maximum combined multiplier": 20.0,
  "Permission cache seconds": 60
}
```

## Dependencies

None. The plugin uses only Oxide's own libraries (`permission`, `lang`, `Config`) and Newtonsoft.Json, which Oxide supplies.

## Installation

1. Copy `ResourceMultipliers.cs` into `oxide/plugins` (Carbon: `carbon/plugins`).
   - Windows (PowerShell): `Copy-Item .\ResourceMultipliers.cs "C:\rustserver\oxide\plugins\ResourceMultipliers.cs"`
   - Ubuntu (bash): `cp ./ResourceMultipliers.cs ~/rustserver/oxide/plugins/ResourceMultipliers.cs`
2. Watch the server console for the load message or a compiler error. The file name must stay `ResourceMultipliers.cs`.
3. Open the generated configuration file, adjust the numbers, and save it.
4. Grant tiers: `oxide.grant user <steamid> resourcemultipliers.vip` or `oxide.grant group vip resourcemultipliers.vip` (Carbon: `c.grant user ...` or `c.grant group ...`).
5. Reload after any change: `oxide.reload ResourceMultipliers` (Carbon: `c.reload ResourceMultipliers`).

Replace the example paths with your own server folder.

## Customization

- Change the numbers under **Resource multipliers**, or add more shortnames such as `hq.metal.ore`.
- Lower **Maximum combined multiplier** if VIP and resource rates stack too high.
- Turn off **Apply to bonus items** for a flat rate.
- Rename the tiers: change the two permission constants and the two dictionary keys in `TierRate`.
- Translate messages by adding `oxide/lang/<code>/ResourceMultipliers.json`.

## Expected behavior

If the plugin loads you should see a configuration file appear. Chopping a tree as an ordinary player should give about two times the normal wood with the defaults; a player with `resourcemultipliers.elite` should get roughly 4 times. `/rates` should print the tier factor and the list. A shortname that does not exist should produce a console warning at load, not an error.

## Known limitations

- Only gathering through `OnDispenserGather` and `OnDispenserBonus` is covered. Picking up collectibles, farming and mining quarry output use other hooks and are not multiplied.
- Amounts are whole numbers. The result is rounded and never below 1, so a small multiplier cannot reduce a hit to nothing.
- Another plugin that also edits gather amounts can stack with this one or fight it. Oxide logs conflicts only for returned values, and this plugin always returns null.
- The tier cache can be stale for up to the cache time after a permission is granted to or revoked from a whole group, because the plugin does not subscribe to a group-permission hook. Reloading the plugin clears the cache at once.
- Reading `item.info.shortname`, `item.amount` and writing `item.amount` rely on game members that Oxide does not document.

## Qualification status

- Source-reviewed only; not compiled; not executed on a Rust server.
- Oxide status: source-level compatible in intent, not run.
- Carbon status: not run.
- Unverified assumptions that matter here: that changing `item.amount` inside `OnDispenserGather` before returning null makes the game give the changed amount (the Oxide hook documentation say the item already exists); the members `Item.info.shortname` and `Item.amount`; `ItemManager.FindItemDefinition(string)`; `BasePlayer.ChatMessage` and `BasePlayer.userID`; that Carbon fires `OnDispenserGather` and `OnDispenserBonus` with the same arguments (the Oxide docs do not mark Carbon equivalents).
