---
id: P28
title: Custom event scheduling
summary: Announces configured events by time of day or interval, with warnings, cleaned-up timers and no catch-up flood after a reload.
level: a
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /schedule
permissions:
  - eventscheduler.admin
dependencies:
  - None
lessons:
  - L033
  - L037
  - L045
  - L054
  - L055
  - L057
  - L083
---

## Overview

EventScheduler turns a list in the configuration file into chat announcements. An entry is either a daily time (for example 20:00) with an optional warning some minutes before, or an interval (for example every 30 minutes). It is a worked example of timers, validation of configuration text, and of one hard scheduling problem: what to do after a reload so that old announcements do not all fire at once. See [lesson L083](lesson:L083) and [lesson L037](lesson:L037).

## Features

- Time-of-day entries with an optional warning before the event.
- Interval entries whose first announcement comes after one full interval.
- No catch-up: at start, every timed event whose time has already begun today is marked as done.
- A two-minute window: an event that was missed by more than that (for example because the server was frozen) is skipped for the day instead of announced late.
- Invalid times or types are reported and skipped; the rest keep working.
- All timers are destroyed on unload.
- An admin command to list and to fire an event manually.
- Raises a hook `OnScheduledEventStarted(string eventName)` that other plugins may implement.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/schedule list` | `eventscheduler.admin` | Shows active events and when they run. |
| `/schedule fire <name>` | `eventscheduler.admin` | Announces the event with that exact (case-insensitive) configured name now. It does not alter the schedule. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `eventscheduler.admin` | Use `/schedule`. |

## Configuration

The file is `oxide/config/EventScheduler.json` (Carbon: `carbon/configs/EventScheduler.json`).

```json
{
  "Use UTC instead of the server clock": false,
  "Events": [
    {
      "Name": "Respect reminder",
      "Enabled": true,
      "Type (time or interval)": "interval",
      "Time of day (HH:mm)": "20:00",
      "Interval minutes": 30,
      "Warning minutes before (time type only, 0 = none)": 0,
      "Announcement text": "Reminder: please be respectful to other players.",
      "Warning text ({0} = minutes)": "An event starts in {0} minutes."
    },
    {
      "Name": "Evening event",
      "Enabled": true,
      "Type (time or interval)": "time",
      "Time of day (HH:mm)": "20:00",
      "Interval minutes": 30,
      "Warning minutes before (time type only, 0 = none)": 10,
      "Announcement text": "The evening event starts now!",
      "Warning text ({0} = minutes)": "The evening event starts in {0} minutes."
    }
  ]
}
```

| Setting | Meaning |
| --- | --- |
| `Use UTC instead of the server clock` | `false` uses the clock of the machine running the server. |
| `Name` | Identifier used by `/schedule fire`. Must not be empty. |
| `Enabled` | Switch an entry off without deleting it. |
| `Type (time or interval)` | `time` or `interval`; anything else is skipped with a warning. |
| `Time of day (HH:mm)` | 24-hour time such as `07:05`; used by `time` entries only. |
| `Interval minutes` | 1 to 1440; used by `interval` entries only. |
| `Warning minutes before` | 0 to 120 for `time` entries. A warning that would fall before midnight is not sent. |
| `Announcement text` / `Warning text` | Chat text. `{0}` in the warning becomes the minutes. |

If the file contains malformed JSON the plugin logs a warning, runs with the built-in defaults in memory and does not overwrite your file, so you can fix it.

## Dependencies

None.

## Installation

1. Copy `EventScheduler.cs` into the plugins folder. Oxide: `oxide/plugins` (Windows `<server>\oxide\plugins`, Ubuntu `<server>/oxide/plugins`). Carbon: `carbon/plugins` (Windows `<server>\carbon\plugins`, Ubuntu `<server>/carbon/plugins`).
2. Let the server load it; the configuration file is created on first start.
3. Edit the events, then reload. Oxide: `oxide.reload EventScheduler`. Carbon: `c.reload EventScheduler`.
4. To use `/schedule`, grant the permission. Oxide: `oxide.grant user <name or id> eventscheduler.admin`. Carbon: `c.grant user <name or id> eventscheduler.admin`.

## Customization

- Add entries to `Events`; names should be unique.
- Change the window length (`Window`) or the check rate (`CheckSeconds`) in the constants.
- Replace `Announce` with a different delivery method.
- Implement `OnScheduledEventStarted(string eventName)` in another plugin to start a real event when an announcement fires.

## Expected behavior

If the plugin loads you should see one console line with the number of active events. An interval entry should announce after its first full interval and then repeat. A timed entry should announce once per day within about 15 seconds of its time, preceded by its warning if configured. Reloading at 20:30 should announce nothing about the 20:00 event. Announcements are skipped when nobody is online.

## Known limitations

- Events are in memory only. A restart in the middle of the two-minute window around an event can skip it or, if the server starts inside the window, treat it as already done.
- Daylight-saving changes of the server clock can repeat or skip an hour of local-time events; use UTC to avoid this.
- Only chat announcements are built in. Running console commands on a schedule was left out deliberately for safety.
- Warnings cannot cross midnight.
- The check runs every 15 seconds, so timing is accurate to roughly that.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here:

- `timer.Every` returns a timer object with `Destroy()`, and the plugin's timers end on unload; for Carbon, whether timers are destroyed on unload is not verified (the code destroys them itself).
- `Interface.CallHook` spelling for plugins (isolated in `NotifyOtherPlugins`).
- `BasePlayer.activePlayerList`, `IsConnected` and `ChatMessage` come from the game's assemblies.
- `TimeSpan.TryParseExact` with a custom format behaves as in .NET Framework 4.x on the server's Mono runtime.
