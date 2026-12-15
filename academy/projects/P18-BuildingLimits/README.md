---
id: P18
title: Building restrictions
summary: Limits how many pieces each player may place, with per-permission limits, a bypass and clear messages, using the CanBuild hook.
level: i
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /buildcount
  - /buildlimit_reset
permissions:
  - buildinglimits.bypass
  - buildinglimits.admin
  - buildinglimits.tier1
  - buildinglimits.tier2
dependencies:
  - None
lessons:
  - L042
  - L044
  - L045
  - L048
  - L050
  - L054
  - L059
  - L062
  - L070
---

## Overview

BuildingLimits stops a player from placing more than a set number of pieces. The limit depends on permissions: a default, and two higher tiers. It uses the `CanBuild` hook, which cancels placement silently, so the plugin tells the player why. It counts placements made, not pieces currently standing; see Known limitations.

## Features

- A default limit and two tier limits; the highest limit the player holds applies.
- A bypass permission for administrators.
- A message when the limit is reached, rate limited per player.
- Counts stored in a data file, saved on server save and on unload, and reset on wipe (optional).
- An admin command to reset one player's count, with safe partial-name matching.
- All settings clamped. A malformed configuration file falls back to defaults with a warning. A malformed data file is never overwritten: counts then stay in memory only and an error is logged.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/buildcount` | Any player | Shows how many pieces you have placed and your limit. |
| `/buildlimit_reset <name or id>` | Holders of `buildinglimits.admin` | Resets one player's count. Accepts an online player's name (exact or partial) or an id that has a stored count. If several names match, nothing is reset and up to five matches are listed. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `buildinglimits.bypass` | No limit. |
| `buildinglimits.admin` | May use `/buildlimit_reset`. |
| `buildinglimits.tier1` | Uses the tier 1 limit. |
| `buildinglimits.tier2` | Uses the tier 2 limit. |

## Configuration

File: `oxide/config/BuildingLimits.json` (Carbon: `carbon/configs/BuildingLimits.json`).

- **Default placement limit**: for players with no tier permission; clamped 1 to 100000.
- **Limit for buildinglimits.tier1** and **tier2**: same clamp. The highest applicable value wins, never lower than the default.
- **Seconds between limit messages**: 1 to 600.
- **Reset counts on wipe**: clear all counts when the `OnNewSave` hook fires.

```json file=BuildingLimits.config.example.json
{
  "Default placement limit": 200,
  "Limit for buildinglimits.tier1": 400,
  "Limit for buildinglimits.tier2": 800,
  "Seconds between limit messages": 5,
  "Reset counts on wipe": true
}
```

Data file `oxide/data/BuildingLimits.json` (Carbon: `carbon/data/BuildingLimits.json`); example in `BuildingLimits.data.example.json`:

```json file=BuildingLimits.data.example.json
{
  "Counts": {
    "76561198000000001": 42,
    "76561198000000002": 200
  }
}
```

## Dependencies

None.

## Installation

1. Copy `BuildingLimits.cs` into `oxide/plugins` (Carbon: `carbon/plugins`).
   - Windows (PowerShell): `Copy-Item .\BuildingLimits.cs "C:\rustserver\oxide\plugins\BuildingLimits.cs"`
   - Ubuntu (bash): `cp ./BuildingLimits.cs ~/rustserver/oxide/plugins/BuildingLimits.cs`
2. Check the console for the load message or a compiler error.
3. Edit the generated configuration. For a first test set the default limit to a small number such as 3.
4. Grant permissions: `oxide.grant group admin buildinglimits.admin`, `oxide.grant group admin buildinglimits.bypass`, `oxide.grant group vip buildinglimits.tier1` (Carbon: `c.grant group ...`).
5. Reload: `oxide.reload BuildingLimits` (Carbon: `c.reload BuildingLimits`).

Replace the example paths with your own server folder.

## Customization

- Change the three limits, or add a tier by following the `PermTier1` pattern in `Init` and `LimitFor`.
- Turn off **Reset counts on wipe** if you manage wipes yourself.
- Change message texts in the lang file `oxide/lang/en/BuildingLimits.json`.
- Add decrementing counts if you confirm a way to detect removed pieces (see limitations).

## Expected behavior

If the plugin loads you should see a configuration file. With the limit at 3, the fourth placement by a normal player should be refused, with a chat message saying the limit was reached, and `/buildcount` should show 3 of 3. A player with the bypass permission should place freely. An admin using `/buildlimit_reset` with a partial name matching exactly one player should clear that player's count. After a server save or unload the data file should contain the counts.

## Known limitations

- It counts pieces placed, not pieces standing. Destroying or demolishing something does not give the slot back. Resetting is done by wipe or by the admin command. A standing-pieces count would need an owner field on entities or an expensive scan; the sources used for this course confirm neither.
- Every placement counts, walls and deployables alike.
- `CanBuild` cancels silently, so the plugin's message is the only feedback.
- Placement by something other than a player (for example another plugin spawning entities) is not counted.
- Finding the player from the `Planner` uses `GetOwnerPlayer()`, unconfirmed by the sources used for this project.
- `OnNewSave` timing at boot is unconfirmed.
- Players who leave keep their count in the data file indefinitely until reset or wipe.

## Qualification status

- Source-reviewed only; not compiled; not executed on a Rust server.
- Oxide status: source-level compatible in intent, not run.
- Carbon status: not run.
- Unverified assumptions that matter here: `Planner.GetOwnerPlayer()`; `BasePlayer.ChatMessage`, `userID`, `UserIDString`, `displayName`; that `OnEntityBuilt` fires once per placed piece; when `OnNewSave` fires relative to plugin load; and that Carbon fires `CanBuild`, `OnEntityBuilt` and `OnNewSave` with the same arguments (Oxide docs do not mark Carbon equivalents).
