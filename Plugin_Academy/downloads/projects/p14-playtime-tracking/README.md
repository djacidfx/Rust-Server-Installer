---
id: P14
title: Playtime tracking
summary: Add up each player's connected time using connect and disconnect events and periodic checkpoints, saved on server save and on unload.
level: i
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /playtime
  - /playtimetop
permissions:
  - playtimetracker.use
  - playtimetracker.admin
dependencies:
  - None
lessons:
  - L037
  - L038
  - L045
  - L054
  - L059
  - L060
  - L083
---

## Overview

PlaytimeTracker measures how long each player has been connected, across sessions and restarts. Instead of storing only a session start time, it stores a running total and a checkpoint (the moment up to which time has been counted). Counting is brought up to date on disconnect, on every server save, on a timer and in `Unload`. If the server crashes, at most one checkpoint interval of time is lost, and a stale session is never counted as hours of play.

## Features

- Total playtime per SteamID in a data file.
- `/playtime` for yourself, `/playtime <SteamID>` for staff, `/playtimetop` for a leaderboard.
- Configurable checkpoint interval, list size and name storage.
- Players already online when the plugin loads are timed from that moment.
- A damaged data file is never overwritten.
- English messages through the Lang API.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/playtime` | Players with `playtimetracker.use` | Shows your total playtime. |
| `/playtime <SteamID>` | Players with `playtimetracker.use` and `playtimetracker.admin` | Shows another player's total. |
| `/playtimetop` | Players with `playtimetracker.use` | Shows the players with the most playtime. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `playtimetracker.use` | Allows the commands for your own data and the leaderboard. |
| `playtimetracker.admin` | Allows looking up another player by SteamID. |

Time is tracked for every player whether or not they hold a permission; permissions only control who may read it.

## Configuration

File: `oxide/config/PlaytimeTracker.json` (Carbon: `carbon/configs/PlaytimeTracker.json`). Generated defaults:

```json
{
  "Checkpoint interval (seconds)": 300,
  "Top list size": 5,
  "Store display names": true
}
```

| Setting | Meaning |
| --- | --- |
| `Checkpoint interval (seconds)` | How often online time is added up and the file is written. Minimum 30. |
| `Top list size` | Names shown by `/playtimetop`, from 1 to 20. |
| `Store display names` | When `false`, names are not stored and the leaderboard shows `Player 1`, `Player 2` and so on. |

Data file: `oxide/data/PlaytimeTracker.json` (Carbon: `carbon/data/`). See `PlaytimeTracker.data.example.json`.

## Dependencies

None.

## Installation

1. Copy `PlaytimeTracker.cs` to `oxide/plugins` (Carbon: `carbon/plugins`). Windows example: `C:\rustserver\oxide\plugins`; Ubuntu example: `/home/rust/server/oxide/plugins`.
2. Wait for the automatic load or run `oxide.reload PlaytimeTracker` (Carbon: `c.reload PlaytimeTracker`).
3. Grant permissions: `oxide.grant group default playtimetracker.use` and `oxide.grant user <SteamID> playtimetracker.admin` (Carbon: `c.grant ...`).
4. Play for a few minutes and type `/playtime`.

## Customization

- Change `Checkpoint interval (seconds)` to trade crash safety against disk writes.
- Change `FormatDuration` to show seconds or only hours.
- Add a reward when a player passes a number of hours by checking the total in the checkpoint timer.
- Reset playtime at wipe by deleting the data file while the plugin is unloaded.

## Expected behavior

If the plugin loads you should see no errors and a data file after the first checkpoint or server save. `/playtime` should show a value that grows while you stay connected. After you disconnect and rejoin the total should include the earlier session. After `oxide.reload PlaytimeTracker` the total should not reset and online players should keep being timed.

## Known limitations

- Time is measured with the server clock; a large clock change can add or drop time (a backwards change adds nothing).
- After a crash up to one checkpoint interval per online player is lost.
- Sleeping, idle and AFK time counts as playtime.
- The leaderboard sorts every record each time it is requested; very large data files (tens of thousands of players) would make it slow.
- There is no wipe handling and no data expiry.
- Storing SteamIDs and names is personal data; let players know and remove records on request.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here:

- `BasePlayer.activePlayerList` (named in the sources used for this project) contains exactly the connected players when the plugin loads.
- `OnPlayerConnected` and `OnPlayerDisconnected` signatures are from the Oxide hook documentation; a player who disconnects while the plugin is reloading is covered only by the checkpoint logic.
- `OnServerSave` runs on Oxide per the Oxide hook documentation; whether Carbon calls it is not verified, so the timer is the fallback.
- `BasePlayer.displayName`, `UserIDString`, `IsConnected` and `ChatMessage` come from the game assemblies.
- Carbon behaviour of timers across unload is not verified.
