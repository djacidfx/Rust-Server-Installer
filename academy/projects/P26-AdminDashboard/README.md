---
id: P26
title: Administrative dashboard
summary: A permission-gated panel listing online players with notice, heal and kick buttons that re-check permissions and write an audit log.
level: a
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /admindash
  - admindash_close
  - admindash_page
  - admindash_notice
  - admindash_heal
  - admindash_kick
permissions:
  - admindashboard.use
  - admindashboard.kick
  - admindashboard.heal
dependencies:
  - None
lessons:
  - L045
  - L048
  - L050
  - L054
  - L059
  - L062
  - L076
  - L078
  - L092
  - L093
---

## Overview

AdminDashboard opens a small panel on an administrator's screen. The panel lists the players who are online, a page at a time, and offers three actions per player: send a fixed notice, heal, and kick. Everything a button does is also protected on the server side: each press checks the permissions again, validates the target and writes an audit entry. The project teaches why hiding a button is not access control (see [lesson L078](lesson:L078) and [lesson L092](lesson:L092)).

## Features

- Panel opened with `/admindash`, closed with a button or on plugin unload.
- Paging through online players, with a configurable page size.
- Three actions, each with its own permission rules: notice (needs `admindashboard.use`), heal (`admindashboard.heal`), kick (`admindashboard.kick`).
- Targets are validated: a numeric id, a player who is still online, not yourself, and not another dashboard user.
- A short delay between actions per administrator to ignore button spam.
- An audit log kept in a data file, limited to a configurable number of entries and mirrored to the server console.
- Player-facing text through the Lang API.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/admindash` | Players with `admindashboard.use` | Opens the dashboard on page 1. |
| `admindash_close` | Players with the panel open | Closes the panel. Used by the Close button. |
| `admindash_page <number>` | `admindashboard.use` | Shows another page. Used by Previous and Next. |
| `admindash_notice <steamid>` | `admindashboard.use` | Sends the configured notice to that player. |
| `admindash_heal <steamid>` | `admindashboard.heal` (and `use`) | Adds the configured health amount. |
| `admindash_kick <steamid>` | `admindashboard.kick` (and `use`) | Kicks the player with the configured reason. |

The `admindash_*` commands are what the buttons run. They are ordinary console commands, so a client can type them without seeing a button; the handlers therefore perform the checks themselves.

## Permissions

| Permission | Purpose |
| --- | --- |
| `admindashboard.use` | Open the dashboard, change pages, send notices. Holders cannot be targeted by actions. |
| `admindashboard.heal` | Use the Heal action. |
| `admindashboard.kick` | Use the Kick action. |

## Configuration

The file is `oxide/config/AdminDashboard.json` (Carbon: `carbon/configs/AdminDashboard.json`).

```json
{
  "Players per page": 8,
  "Seconds between actions": 1.0,
  "Heal amount": 25.0,
  "Kick reason": "Removed by an administrator",
  "Notice text": "An administrator would like your attention. Please check the server rules.",
  "Audit entries to keep": 200
}
```

| Setting | Meaning |
| --- | --- |
| `Players per page` | Rows shown at once. Values outside 1 to 12 are corrected when loaded. |
| `Seconds between actions` | Minimum wait between two actions by the same administrator. |
| `Heal amount` | Health added by Heal, corrected to 1 to 100. The result never exceeds maximum health. |
| `Kick reason` | Text the kicked player sees. |
| `Notice text` | Fixed message sent by Notice. A fixed text avoids free-text input and its validation. |
| `Audit entries to keep` | Oldest entries are dropped beyond this number (10 to 1000). |

If the configuration file contains malformed JSON the plugin logs a warning, runs with defaults in memory and does not overwrite the file. If the audit file cannot be read, the three actions are refused (and the file is left untouched) until you fix or move it and reload, so that no action goes unrecorded.

The audit file is `oxide/data/AdminDashboard_Audit.json` (Carbon: `carbon/data/`). It stores administrator and target names and Steam ids, which is personal data: keep it private and delete it when you no longer need it (see [lesson L093](lesson:L093)). A sample is in `AdminDashboard.data.example.json`.

## Dependencies

None.

## Installation

1. Copy `AdminDashboard.cs` into the plugins folder. Oxide: `oxide/plugins` (Windows `<server>\oxide\plugins`, Ubuntu `<server>/oxide/plugins`). Carbon: `carbon/plugins` (Windows `<server>\carbon\plugins`, Ubuntu `<server>/carbon/plugins`).
2. The server compiles the file and loads it. Watch the console for errors; the first start writes the configuration file.
3. Grant permissions. Oxide: `oxide.grant user <name or id> admindashboard.use`, and `admindashboard.kick` or `admindashboard.heal` as wanted (or `oxide.grant group admin ...`). Carbon: the same with `c.grant`.
4. Reload after editing the configuration. Oxide: `oxide.reload AdminDashboard`. Carbon: `c.reload AdminDashboard`.
5. In game, type `/admindash`.

## Customization

- Change `Players per page` for a taller or shorter list.
- Rewrite `Notice text` for your server.
- Add a language by creating `oxide/lang/<code>/AdminDashboard.json` with the same keys.
- Add an action: copy the `CcHeal` pattern (a new permission, a console command, a case in `RunAction`, a button in `ShowPanel`).
- Change panel colors and anchors in `ShowPanel`.

## Expected behavior

If the plugin loads, a player holding `admindashboard.use` who types `/admindash` should see a dark panel with the online players. Pressing Notice should send the fixed text to that player and add an audit entry. Heal and Kick buttons appear only when you hold their permissions, and pressing them without the permission (for example by typing the command in the F1 console) should show a refusal. Reloading the plugin should remove an open panel.

## Known limitations

- The list is a snapshot when the panel is built. It does not refresh by itself; use the page buttons or perform an action.
- The audit file is rewritten on every action, which is fine for a few actions per minute but is not a database.
- Other administrators holding `admindashboard.use` cannot be targeted. This is deliberate and cannot be configured without editing the code.
- Offline and sleeping players are not listed.
- Panel layout is fixed fractions of the screen; it has not been checked on every resolution.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here:

- `arg.Player()`, `arg.Args` and `arg.ReplyWith(...)` on `ConsoleSystem.Arg` are not confirmed by the Oxide or Carbon documentation; the first two are isolated in `GetCaller` and `FirstArg`.
- `BasePlayer.Kick(string)`, `health` and `MaxHealth()` exist as used (isolated in `RunAction` and `HealPlayer`).
- Nested initialisers such as `Image = { Color = ... }` and `CuiPanel.CursorEnabled` behave as in the Oxide guide.
- Carbon timer and CUI behaviour on unload is not verified; `Unload` destroys the panel explicitly.
