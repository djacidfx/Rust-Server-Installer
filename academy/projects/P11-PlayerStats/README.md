---
id: P11
title: Player statistics
summary: Keep per-player counters for joins, chat messages and respawns in a data file and show them with a permission-gated /stats command.
level: i
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /stats
  - /statsreset
permissions:
  - playerstats.use
  - playerstats.admin
dependencies:
  - None
lessons:
  - L028
  - L045
  - L050
  - L054
  - L055
  - L056
  - L059
  - L061
  - L104
---

## Overview

PlayerStats stores a small record for every player who joins: when they were first and last seen, how many times they joined, how many chat messages they sent and how many times they respawned. A player reads their own record with `/stats`. Staff can read or delete any record by SteamID.

The project teaches a typed data class, a typed configuration class, safe loading of both, the dirty-flag save pattern and permission checks on every command.

## Features

- Counters for joins, chat messages and respawns, each switchable in the configuration.
- Data file keyed by SteamID string, saved on `OnServerSave`, on a timer and in `Unload`.
- A damaged data file is never overwritten: the plugin keeps working in memory and logs an error.
- Optional storage of display names (privacy switch).
- English messages through the Lang API.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/stats` | Players with `playerstats.use` | Shows your own counters. |
| `/stats <SteamID>` | Players with `playerstats.use` and `playerstats.admin` | Shows another player's record. The id must be 17 digits. |
| `/statsreset <SteamID>` | Players with `playerstats.admin` | Removes that player's record. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `playerstats.use` | Allows `/stats` for the player's own record. |
| `playerstats.admin` | Allows reading and resetting other players' records. |

## Configuration

The file is `oxide/config/PlayerStats.json` (Carbon: `carbon/configs/PlayerStats.json`). Defaults the plugin generates:

```json
{
  "Autosave interval (minutes)": 10,
  "Count joins": true,
  "Count chat messages": true,
  "Count respawns": true,
  "Store display names": true
}
```

| Setting | Meaning |
| --- | --- |
| `Autosave interval (minutes)` | How often changed data is written. Values below 1 are raised to 1. |
| `Count joins` | Increase `Joins` each time the player connects. |
| `Count chat messages` | Increase `ChatMessages` for each chat message. The message text is never stored. |
| `Count respawns` | Increase `Respawns` each time the player respawns. |
| `Store display names` | When `false`, the name field stays empty and `/stats` shows the SteamID instead. |

The data file is `oxide/data/PlayerStats.json` (Carbon: `carbon/data/`). See `PlayerStats.data.example.json`.

## Dependencies

None. Only Oxide's own libraries (`permission`, `lang`, `timer`, `Interface.Oxide.DataFileSystem`) are used.

## Installation

1. Copy `PlayerStats.cs` into the plugins folder. Oxide: `oxide/plugins` (Windows `...\oxide\plugins`, Ubuntu `.../oxide/plugins`). Carbon: `carbon/plugins`.
2. The file watcher should load it on its own. To reload by hand use `oxide.reload PlayerStats` (Carbon: `c.reload PlayerStats`).
3. Grant the permissions from the server console: `oxide.grant group default playerstats.use` and `oxide.grant user <SteamID> playerstats.admin` (Carbon: `c.grant group default playerstats.use`, `c.grant user <SteamID> playerstats.admin`).
4. Join the server and type `/stats`.

## Customization

- Add a counter: add a field to `PlayerRecord`, a switch to `Configuration` and a hook that increases it. Old data files still load; the new field starts at zero.
- Keep names off disk: set `Store display names` to `false`.
- Change the date format in `CmdStats` (marked in the code by the format string).
- Add a second language by adding a `lang` file after the plugin has generated `en`.

## Expected behavior

If the plugin loads you should see no error in the console and a `PlayerStats` configuration and data file appear after the first run. A permitted player typing `/stats` should see a header and the enabled counters. Counters should grow as the player rejoins, chats and respawns. After a reload the numbers should still be there.

## Known limitations

- A record only exists once the player has connected or chatted after the plugin loaded; players already online at load get a record on their next counted event.
- There is no wipe handling: records survive map wipes. Decide your own policy (lesson L104).
- Counters are plain integers with no overflow protection; this is not a concern for realistic servers.
- `/stats <SteamID>` does not look players up by name.
- The data file grows with every player ever seen; there is no expiry.
- Storing SteamIDs and names is personal data. Tell players and delete records on request with `/statsreset`.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here:

- The `ConVar.Chat.ChatChannel` type name in the `OnPlayerChat` signature (hook name and parameters come from the Oxide hook documentation; the namespace is an assumption).
- `BasePlayer.displayName`, `UserIDString`, `IsConnected` and `ChatMessage` come from the game assemblies, not from Oxide or Carbon documentation.
- `OnPlayerChat` counts messages from every channel, including team chat; this has not been checked.
- `OnPlayerRespawned` also fires for the first spawn after a wipe; not confirmed.
- Whether Carbon calls all four hooks identically is not verified.
