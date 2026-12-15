---
id: P20
title: Player reports
summary: Players send /report <name> <reason>; reports are stored in a data file, rate limited and length limited, and admins list and close them.
level: i
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /report
  - /reports
permissions:
  - playerreports.use
  - playerreports.admin
dependencies:
  - None
lessons:
  - L048
  - L050
  - L051
  - L054
  - L059
  - L060
  - L062
  - L092
  - L093
---

## Overview

PlayerReports gives players a simple way to tell staff about another player. The report is stored in a data file with the reporter, the target, the reason and the time. Staff list open reports and close them. The plugin limits how often and how much a player can report so the feature cannot be used to flood the server or the data file.

## Features

- `/report <name> <reason>` with exact or partial name matching on online players.
- Ambiguity-safe matching: if several players match, nothing is stored and up to five names are shown.
- Reason length limits, control characters and angle brackets removed.
- A cooldown per player, a cap on open reports per reporter and a cap on open reports in total.
- Reports stored in `oxide/data/PlayerReports.json`, saved after each change, on server save and on unload; closed reports are pruned oldest first when the store grows too large.
- Admin commands to list (paged) and close reports.
- A malformed data file is never overwritten: reports then stay in memory only and an error is logged.
- Messages in the lang file.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/report <name> <reason>` | Holders of `playerreports.use` | Reports an online player. The name is the first word (no spaces); everything after it is the reason. |
| `/reports [page]` | Holders of `playerreports.admin` | Lists open reports, eight per page. |
| `/reports close <id>` | Holders of `playerreports.admin` | Marks a report closed. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `playerreports.use` | May send reports. Grant it to your default group. |
| `playerreports.admin` | May list and close reports. |

## Configuration

File: `oxide/config/PlayerReports.json` (Carbon: `carbon/configs/PlayerReports.json`). All numbers are clamped at load.

- **Seconds between reports per player**: 0 to 3600.
- **Minimum reason length** (1 to 100) and **Maximum reason length** (up to 500, never below the minimum).
- **Maximum open reports per reporter**: 1 to 100.
- **Maximum open reports in total**: 1 to 10000. When reached, new reports are refused.
- **Maximum stored reports**: 10 to 20000. Above this, the oldest closed reports are deleted.

```json file=PlayerReports.config.example.json
{
  "Seconds between reports per player": 60,
  "Minimum reason length": 5,
  "Maximum reason length": 200,
  "Maximum open reports per reporter": 5,
  "Maximum open reports in total": 500,
  "Maximum stored reports": 2000
}
```

Data file `oxide/data/PlayerReports.json` (Carbon: `carbon/data/PlayerReports.json`); see `PlayerReports.data.example.json`:

```json file=PlayerReports.data.example.json
{
  "NextId": 3,
  "Reports": [
    {
      "Id": 1,
      "ReporterId": "76561198000000001",
      "ReporterName": "Alice",
      "TargetId": "76561198000000002",
      "TargetName": "Bob",
      "Reason": "Used offensive language in global chat",
      "ClosedBy": "76561198000000009",
      "CreatedUtc": "2026-12-15T18:30:00Z",
      "Closed": true
    },
    {
      "Id": 2,
      "ReporterId": "76561198000000003",
      "ReporterName": "Carol",
      "TargetId": "76561198000000002",
      "TargetName": "Bob",
      "Reason": "Blocking my door with foundations",
      "ClosedBy": null,
      "CreatedUtc": "2026-12-15T19:05:00Z",
      "Closed": false
    }
  ]
}
```

The data file contains player ids and names. Treat it as personal data: keep it off public web servers and back-ups you share, and delete old reports when you no longer need them.

## Dependencies

None.

## Installation

1. Copy `PlayerReports.cs` into `oxide/plugins` (Carbon: `carbon/plugins`).
   - Windows (PowerShell): `Copy-Item .\PlayerReports.cs "C:\rustserver\oxide\plugins\PlayerReports.cs"`
   - Ubuntu (bash): `cp ./PlayerReports.cs ~/rustserver/oxide/plugins/PlayerReports.cs`
2. Check the console for the load message or a compiler error.
3. Grant permissions: `oxide.grant group default playerreports.use` and `oxide.grant group admin playerreports.admin` (Carbon: `c.grant group ...`).
4. Reload after configuration changes: `oxide.reload PlayerReports` (Carbon: `c.reload PlayerReports`).

Replace the example paths with your own server folder.

## Customization

- Raise or lower the cooldown and the caps in the configuration.
- Change message texts in `oxide/lang/en/PlayerReports.json`.
- Send new reports to a Discord webhook by combining this plugin with the webhook lessons; the webhook URL must stay a secret setting that does nothing when empty.
- Restrict `playerreports.use` to a group if you only want trusted players to report.

## Expected behavior

If the plugin loads you should see a configuration file. A player with `playerreports.use` typing `/report Bob he was teaming in solo` should see a thank-you with a report number if exactly one online player matches `Bob`. A second report within 60 seconds should be refused with the time left. If two players match a partial name, the player should be asked to type more and no report is stored. An admin typing `/reports` should see the open reports; `/reports close 2` should close report 2. The data file should appear after the first report.

## Known limitations

- Only online players can be reported, and the name cannot contain spaces (use a part of the name). Reporting by id works if the id is of an online player.
- Chat input is limited by the game; very long reasons may be cut before the plugin sees them.
- The data file grows until closed reports are pruned by the store cap; there is no export or search.
- There is no appeal, mute or ban action; staff act outside the plugin.
- Cooldowns reset on reload and when a player disconnects.
- Display names are cleaned of angle brackets, which may alter unusual names in the stored copy.

## Qualification status

- Source-reviewed only; not compiled; not executed on a Rust server.
- Oxide status: source-level compatible in intent, not run.
- Carbon status: not run.
- Unverified assumptions that matter here: `BasePlayer.ChatMessage`, `displayName`, `userID`, `UserIDString` and `IsConnected`; `BasePlayer.activePlayerList` enumeration (named in the sources used for this project); that chat command arguments arrive split on spaces as the lessons assume; the JSON serialization of `DateTime` and `null` by the data file system; and Carbon's `OnServerSave`, command and data behaviour.
