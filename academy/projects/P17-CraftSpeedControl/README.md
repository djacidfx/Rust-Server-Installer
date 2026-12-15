---
id: P17
title: Crafting speed control
summary: Controls crafting with a blocked-item list and per-tier order limits; it cannot change craft time, which the sources used for this project do not confirm.
level: i
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /craftrules
permissions:
  - craftspeedcontrol.bypass
  - craftspeedcontrol.vip
dependencies:
  - None
lessons:
  - L043
  - L044
  - L045
  - L054
  - L057
  - L062
  - L068
---

## Overview

CraftSpeedControl was planned as a crafting-time plugin. The sources used for this course confirm the crafting hooks but no game member that holds how long an order takes, so changing crafting time cannot be done safely from verified hooks. This project therefore implements the closest verified behaviour: it decides which items may be crafted and how many per order, with permission tiers. It is honest about the gap rather than guessing at members.

## Features

- Blocks crafting of configured item shortnames.
- Limits the amount in a single craft order, with a separate higher limit for VIP players.
- A bypass permission for administrators.
- Refusal messages to the player, rate limited per player so repeated clicks do not spam chat.
- Shortnames are validated at load and unknown ones are reported.
- Counters for refused crafts, printed on unload.
- Translatable messages through the lang file.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/craftrules` | Any player | Shows the largest order the player may queue and the blocked items. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `craftspeedcontrol.bypass` | Skips all rules (blocked list and order limit). |
| `craftspeedcontrol.vip` | Uses the VIP order limit instead of the default one. |

## Configuration

File: `oxide/config/CraftSpeedControl.json` (Carbon: `carbon/configs/CraftSpeedControl.json`).

- **Blocked item shortnames**: lower-cased and trimmed at load; unknown names give a warning but stay in the set.
- **Maximum amount per craft order**: 0 means no limit; clamped to 0 to 10000.
- **Maximum amount per craft order for VIP**: same, for holders of the VIP permission.
- **Tell the player when a craft is refused**: send a chat message.
- **Seconds between refusal messages**: 1 to 600, per player.
- **Log every refused craft to the console**: off by default to keep the log quiet.

```json file=CraftSpeedControl.config.example.json
{
  "Blocked item shortnames": [
    "rocket.launcher"
  ],
  "Maximum amount per craft order (0 means no limit)": 10,
  "Maximum amount per craft order for VIP (0 means no limit)": 50,
  "Tell the player when a craft is refused": true,
  "Seconds between refusal messages": 5,
  "Log every refused craft to the console": false
}
```

## Dependencies

None.

## Installation

1. Copy `CraftSpeedControl.cs` into `oxide/plugins` (Carbon: `carbon/plugins`).
   - Windows (PowerShell): `Copy-Item .\CraftSpeedControl.cs "C:\rustserver\oxide\plugins\CraftSpeedControl.cs"`
   - Ubuntu (bash): `cp ./CraftSpeedControl.cs ~/rustserver/oxide/plugins/CraftSpeedControl.cs`
2. Check the console for the load message or a compiler error. If the compiler names `owner` or `targetItem`, see Known limitations.
3. Edit the generated configuration and reload.
4. Grant permissions: `oxide.grant group admin craftspeedcontrol.bypass` and `oxide.grant group vip craftspeedcontrol.vip` (Carbon: `c.grant group ...`).
5. Reload after changes: `oxide.reload CraftSpeedControl` (Carbon: `c.reload CraftSpeedControl`).

Replace the example paths with your own server folder.

## Customization

- Edit the blocked list, or empty it to use only order limits.
- Set an order limit to 0 for no limit at that tier.
- Rename the permissions by changing the two constants (keep the `craftspeedcontrol.` prefix).
- Extend `CmdRules` to show remaining quotas if you add counting.
- If you confirm a time member on `ItemCraftTask` in your IDE, add it in a separate, well-labelled method and test on a private server first. Do not publish before confirming.

## Expected behavior

If the plugin loads you should see a configuration file. Crafting a blocked item should be refused with a chat message and the item should not enter the queue. Ordering more than 10 of an item as a normal player should be refused; a player with the VIP permission should be allowed up to 50. A player with bypass should be refused nothing. Crafting time is unchanged.

## Known limitations

- It does not change crafting time. This is the main limitation and is deliberate.
- The player behind the crafter is found with `crafter.owner`, a guess not confirmed by the sources used for this project. If that member is wrong the plugin will not compile; fix `ResolvePlayer`. If it returned null, rules still apply but bypass, VIP and messages would not work.
- Only the first documented `CanCraft` form is handled. The second form (`PlayerBlueprints, ItemDefinition, int`) is not, because it carries no crafter, so a blocked item reached through that path may not be refused.
- Other plugins that return a bool from `CanCraft` can override this one; last non-null wins.
- How Oxide delivers the three-argument `CanCraft` call to a four-parameter method like this one is not confirmed. Check the console for hook errors after crafting on a test server.
- `ItemBlueprint.targetItem.shortname` is unconfirmed.

## Qualification status

- Source-reviewed only; not compiled; not executed on a Rust server.
- Oxide status: source-level compatible in intent, not run.
- Carbon status: not run.
- Unverified assumptions that matter here: `ItemCrafter.owner`; `ItemBlueprint.targetItem.shortname`; `ItemManager.FindItemDefinition`; `BasePlayer.ChatMessage`, `IsConnected` and `userID`; which `CanCraft` form fires for which kind of craft; and that Carbon calls `CanCraft` identically (Oxide docs do not mark Carbon equivalents).
