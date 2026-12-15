---
id: P30
title: Complete server essentials capstone
summary: Capstone plugin combining welcome, rules, announcements, statistics, reports and help in one professionally structured file.
level: a
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /rules
  - /stats
  - /report
  - /reports
  - /serverhelp
permissions:
  - serveressentials.admin
dependencies:
  - None
lessons:
  - L032
  - L033
  - L037
  - L038
  - L045
  - L050
  - L054
  - L055
  - L059
  - L062
  - L083
  - L092
  - L093
  - L096
  - L098
---

## Overview

ServerEssentials is the capstone of the Academy. It does nothing new on its own: every feature appeared in an earlier project, and the lesson here is how to put six of them in one plugin without it turning into a mess. The file is organised in regions (constants and fields, configuration, data, localization, lifecycle, hooks, commands, helpers) in the order of the professional template. Read the code top to bottom after you have finished the other advanced projects. Related projects: [P03](project:P03), [P04](project:P04), [P06](project:P06), [P11](project:P11), [P20](project:P20), [P24](project:P24).

## Features

- Welcome message after a short delay, with the player's name, looked up again after the delay in case they left.
- `/rules` from a configurable list.
- Rotating announcements on an interval.
- Statistics per player: visits, minutes played, first seen, last seen.
- Reports: a player reports an online player with a reason; staff read and clear them. Cooldown, length limits, bounded storage, and staff are alerted when a report arrives.
- `/serverhelp` that lists the commands, showing staff commands only to staff.
- All player-facing text through the Lang API; configuration validated and clamped; a corrupted configuration or data file makes the plugin run with defaults in memory and leaves the file untouched so you can repair it.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/rules` | Everyone | Lists the configured rules. |
| `/stats` | Everyone | Shows your own visits, time played and first-seen date. |
| `/report <player> <reason>` | Everyone | Records a report about one online player. The name may be partial if only one player matches. |
| `/reports` | `serveressentials.admin` | Shows the newest ten reports. |
| `/reports clear` | `serveressentials.admin` | Deletes all reports. This cannot be undone. |
| `/serverhelp` | Everyone | Lists commands. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `serveressentials.admin` | Read and clear reports, and receive an alert when a report is filed. |

## Configuration

The file is `oxide/config/ServerEssentials.json` (Carbon: `carbon/configs/ServerEssentials.json`).

```json
{
  "Welcome message ({0} = name, empty = off)": "Welcome, {0}! Type /rules and /serverhelp to get started.",
  "Seconds to wait before the welcome message": 5.0,
  "Rules": [
    "1. Be respectful to other players.",
    "2. No cheating or exploiting bugs.",
    "3. Follow the instructions of the staff."
  ],
  "Announcements": [
    "Tip: type /rules to read the server rules.",
    "Tip: type /report <player> <reason> if someone breaks the rules."
  ],
  "Minutes between announcements": 10.0,
  "Seconds between reports from one player": 60.0,
  "Maximum stored reports": 100
}
```

| Setting | Meaning |
| --- | --- |
| `Welcome message` | Sent to a player after the delay. `{0}` becomes the player's name. Empty turns it off. A broken template is sent as plain text. |
| `Seconds to wait...` | 0 to 60. |
| `Rules` | One chat line per entry. |
| `Announcements` | Sent in turn. An empty list means no timer is created. Restart the cycle by reloading. |
| `Minutes between announcements` | 1 to 1440. |
| `Seconds between reports...` | 5 to 3600, per player. |
| `Maximum stored reports` | 10 to 1000; the oldest reports are dropped. |

Data is stored in `oxide/data/ServerEssentials.json` (Carbon: `carbon/data/`); see `ServerEssentials.data.example.json`. It contains Steam ids, display names and free text from players, which is personal data. Keep the file private, delete old reports with `/reports clear`, and tell your players what you keep (see [lesson L093](lesson:L093)). Edit messages by creating `oxide/lang/<code>/ServerEssentials.json`.

## Dependencies

None.

## Installation

1. Copy `ServerEssentials.cs` into the plugins folder. Oxide: `oxide/plugins` (Windows `<server>\oxide\plugins`, Ubuntu `<server>/oxide/plugins`). Carbon: `carbon/plugins` (Windows `<server>\carbon\plugins`, Ubuntu `<server>/carbon/plugins`).
2. Let the server compile it and write the configuration file.
3. Edit the welcome text, rules and announcements.
4. Grant the staff permission. Oxide: `oxide.grant group admin serveressentials.admin` (create the group first with `oxide.group add admin`, or grant to a user with `oxide.grant user <name or id> serveressentials.admin`). Carbon: the same with `c.grant`.
5. Reload after changing the configuration. Oxide: `oxide.reload ServerEssentials`. Carbon: `c.reload ServerEssentials`.

## Customization

- Add languages with lang files, or change the English texts.
- Turn the welcome off by emptying it; turn announcements off with an empty list.
- Add a feature as a new region with its own configuration, data and command, and a line in `/serverhelp`.
- Split the file into several plugins when it grows beyond a few hundred lines, or when two features need different permissions and update schedules.

## Expected behavior

If the plugin loads, joining players should receive the welcome after the configured delay. `/rules` should list the rules. `/report` with a missing reason should show the usage line; with a valid target it should confirm and alert staff. Announcements should rotate every interval. `/stats` should show a visit count of at least 1 for a connected player. Reloading the plugin should keep totals because sessions are saved on unload.

## Known limitations

- Reports work only for online players, by display name. Two players with the same name need a longer or exact match; there is no lookup by Steam id.
- Playtime is measured with the server's running clock, so it is approximate and is lost for the current session if the server crashes before the next save (it is written on server save and on unload).
- Statistics are never reset on wipe; delete the data file or add a wipe hook (see [lesson L104](lesson:L104)) if you want that.
- Staff are alerted only if online when the report arrives.
- The help list is written by hand and must be updated when commands change.
- The chat commands `/rules`, `/stats`, `/report` and `/reports` are also registered by the projects [P04](project:P04), [P11](project:P11) and [P20](project:P20). Do not install those alongside this plugin.
- If the data file is damaged, new statistics and reports are not saved (the damaged file is never overwritten); fix or move the file and reload.
- `/reports clear` deletes every report at once, without a confirmation step.
- Chat commands are available to everyone; the plugin does not limit `/stats` beyond what chat itself allows.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here:

- `OnServerSave` as a plugin hook is documented for Oxide but unconfirmed for Carbon, so the plugin also saves on unload and when a report is filed.
- `BasePlayer.activePlayerList`, `userID`, `UserIDString`, `displayName`, `IsConnected` and `ChatMessage` come from the game's assemblies.
- `OnPlayerConnected` can fire before a player has fully loaded; the welcome delay is a guess that has not been measured.
- Timer cleanup for `timer.Once` on unload is described for Oxide in its published source (timers owned by a plugin are destroyed when it unloads) but not confirmed for Carbon.
- Rust updates can change game members; recheck after each monthly update.
