---
id: P15
title: Kill and death tracking
summary: Count player kills and deaths with the OnPlayerDeath hook while ignoring suicides, NPCs and repeat kills, and show them with /kd and /kdtop.
level: i
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /kd
  - /kdtop
  - /kdreset
permissions:
  - killdeathtracker.use
  - killdeathtracker.admin
dependencies:
  - None
lessons:
  - L038
  - L039
  - L044
  - L045
  - L054
  - L059
  - L091
  - L104
---

## Overview

KillDeathTracker listens to `OnPlayerDeath(BasePlayer instance, HitInfo info)` and updates a record for the victim and, when there is a real human killer, for the killer. It keeps kills, deaths, the current kill streak and the best streak. Players read their numbers with `/kd`; `/kdtop` shows the leaders.

The project is mostly about edge cases: suicide is not a kill, an NPC is not a player, nature is not a killer, and the same pair farming each other should not inflate scores.

## Features

- Kills, deaths, streak and best streak per SteamID.
- Suicide handling: never a kill; a death only if configured.
- Deaths without a human killer counted only if configured.
- NPC-style victims and killers ignored (test isolated in one method).
- Repeat-kill window to discourage farming.
- The hook always returns `null`, so it never cancels a death.
- Saves on `OnServerSave`, on a timer and in `Unload`; a damaged data file is never overwritten.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/kd` | Players with `killdeathtracker.use` | Shows your kills, deaths, ratio and streaks. |
| `/kdtop` | Players with `killdeathtracker.use` | Shows the players with the most kills. |
| `/kdreset <SteamID>` | Players with `killdeathtracker.admin` | Removes that player's record. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `killdeathtracker.use` | Allows `/kd` and `/kdtop`. Tracking itself needs no permission. |
| `killdeathtracker.admin` | Allows `/kdreset`. |

## Configuration

File: `oxide/config/KillDeathTracker.json` (Carbon: `carbon/configs/KillDeathTracker.json`). Generated defaults:

```json
{
  "Count suicides as deaths": true,
  "Count deaths without a player killer": true,
  "Repeat kill window (seconds, 0 = off)": 60,
  "Top list size": 5,
  "Autosave interval (minutes)": 10
}
```

| Setting | Meaning |
| --- | --- |
| `Count suicides as deaths` | When the killer is the victim, add a death (never a kill). |
| `Count deaths without a player killer` | Add a death when the killer is missing, an NPC or an animal. |
| `Repeat kill window (seconds, 0 = off)` | The same killer killing the same victim again inside this window gives no extra kill (the victim still gets the death). |
| `Top list size` | Rows shown by `/kdtop`, 1 to 20. |
| `Autosave interval (minutes)` | How often changes are written. Minimum 1. |

Data file: `oxide/data/KillDeathTracker.json` (Carbon: `carbon/data/`). See `KillDeathTracker.data.example.json`.

## Dependencies

None.

## Installation

1. Copy `KillDeathTracker.cs` to `oxide/plugins` (Carbon: `carbon/plugins`). Windows example: `C:\rustserver\oxide\plugins`; Ubuntu example: `/home/rust/server/oxide/plugins`.
2. Wait for the automatic load or run `oxide.reload KillDeathTracker` (Carbon: `c.reload KillDeathTracker`).
3. Grant permissions: `oxide.grant group default killdeathtracker.use` and `oxide.grant user <SteamID> killdeathtracker.admin` (Carbon: `c.grant ...`).
4. Check the console for compile errors, then test with two accounts on a development server.

## Customization

- Switch the two `Count ...` settings to match your scoreboard rules.
- Credit a trap owner or an explosive's owner by changing `GetKillerPlayer` (the one method that reads the damage information).
- Ignore team kills by comparing team membership before step 4 of `OnPlayerDeath` (needs a team API not covered by the sources used for this project).
- Announce kills by calling `Reply` for the killer.
- Reset every record at wipe by deleting the data file while the plugin is unloaded (lesson L104).

## Expected behavior

If the plugin loads you should see no compile errors. When one human player kills another, the killer should gain a kill and a streak point and the victim a death and a reset streak. A suicide should add only a death, and only if enabled. A death to an animal or the environment should add a death only if enabled. Two quick kills of the same victim by the same killer should count once.

## Known limitations

- The hook does not fire when a player is wounded instead of dying (Oxide hook documentation). A player who is downed and then bleeds out may later die with no attacker information and be counted as an environmental death.
- Another plugin that cancels `OnPlayerDeath` may do so after this plugin has already counted the death; plugin order is not known.
- Whether sleeping players and players killed by traps, turrets, explosives, vehicles or helicopters are reported with a human initiator is not confirmed.
- The NPC test is a heuristic on the player id, not a game flag.
- Team kills are counted like any other kill.
- The anti-farming table is memory-only and is cleared when it reaches 2000 entries.
- Storing SteamIDs and names is personal data; remove records on request.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here (isolated in the region `Game-member isolation` of the code):

- `HitInfo.InitiatorPlayer` exists and returns the human attacker or `null`.
- Human players have `userID` at or above `76561197960265728` and NPC-style players do not.
- `BasePlayer.userID`, `displayName`, `UserIDString`, `IsConnected` and `ChatMessage` come from the game assemblies, not from Oxide or Carbon documentation.
- The `OnPlayerDeath` signature and its return behaviour come from the Oxide hook documentation (verified there for Oxide); Carbon behaviour is not verified.
