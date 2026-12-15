---
id: P25
title: Custom player HUD
summary: A small CUI heads-up line showing online players, health and a clock, refreshed by a timer and cleaned up on disconnect and unload.
level: a
framework: Oxide/uMod RustPlugin (Carbon reuses the Oxide CUI namespace; not verified by this project)
commands:
  - /hud
permissions:
  - playerhud.use
dependencies:
  - None
lessons:
  - L038
  - L073
  - L074
  - L075
  - L078
  - L083
  - L094
---

## Overview

PlayerHud draws a small panel near the top-left of each allowed player's screen with one line of configurable information, for example `Online: 12 | HP: 87 | Time: 14:32`. A single repeating timer refreshes it. The plugin only re-sends the UI for a player when the text has changed, and it removes the UI when a player disconnects, opts out, loses the permission, sleeps, dies or when the plugin unloads.

## Features

- Three optional items: online player count, the player's own health, the server clock (with a configurable .NET time format).
- Configurable position, colors, font size, separator and update interval (1 to 60 seconds).
- `/hud`, `/hud on` and `/hud off` let a player hide or show their HUD (kept in memory).
- One timer for all players; the online count is computed once per tick.
- The HUD appears quickly after a player wakes up (`OnPlayerSleepEnded`) and for players who are online when the plugin is loaded.
- Cleanup in `OnPlayerDisconnected` and `Unload`; the timer is destroyed on unload.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/hud` | Players with `playerhud.use` | Toggles your HUD. |
| `/hud on` | Players with `playerhud.use` | Shows your HUD. |
| `/hud off` | Players with `playerhud.use` | Hides your HUD until you show it again or reconnect. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `playerhud.use` | Required to see the HUD and to use `/hud`. It is re-checked on every refresh. |

## Configuration

The file `oxide/config/PlayerHud.json` (Carbon: `carbon/configs/PlayerHud.json`) is created on first load. Invalid colors, anchors, intervals and clock formats are replaced with safe values when the plugin loads.

| Setting | Meaning |
| --- | --- |
| `Show online player count`, `Show health`, `Show server clock` | Choose the items. |
| `Clock format` | A .NET date and time format such as `HH:mm`. An invalid value is replaced with `HH:mm`. |
| `Update interval (seconds)` | Refresh period from 1 to 60. Longer is cheaper. |
| `Separator` | Text placed between items (up to 10 characters). |
| `Anchor min (x y)` / `Anchor max (x y)` | Corners of the panel as fractions of the screen. |
| `Background color (r g b a)` / `Text color (r g b a)` | Four numbers from 0 to 1. |
| `Font size` | 8 to 30. |

Default file:

```json file=PlayerHud.config.json
{
  "Show online player count": true,
  "Show health": true,
  "Show server clock": true,
  "Clock format": "HH:mm",
  "Update interval (seconds)": 2.0,
  "Separator": " | ",
  "Anchor min (x y)": "0.01 0.95",
  "Anchor max (x y)": "0.30 0.99",
  "Background color (r g b a)": "0 0 0 0.45",
  "Text color (r g b a)": "1 1 1 1",
  "Font size": 14
}
```

## Dependencies

None.

## Installation

1. Copy `PlayerHud.cs` into the plugin folder (plugins hot-load).
   - Oxide, Windows: `<server>\oxide\plugins\`
   - Oxide, Ubuntu: `<server>/oxide/plugins/`
   - Carbon, Windows: `<server>\carbon\plugins\`
   - Carbon, Ubuntu: `<server>/carbon/plugins/`
2. Check the console for compile errors.
3. Grant the permission. Oxide: `oxide.grant group default playerhud.use`. Carbon: `c.grant group default playerhud.use`.
4. Reload after code or config edits: Oxide `oxide.reload PlayerHud`, Carbon `c.reload PlayerHud`.

## Customization

- Change which items show and the clock format in the config.
- Move the panel by editing the anchors, for example `0.40 0.95` and `0.60 0.99` for top centre.
- Add another item by adding a lang key, a config switch and one line in `BuildText`.
- Change the `Layer` constant to `"Overlay"` to draw the HUD in front of more UI (see [First interface panel](lesson:L074)).
- Raise the update interval on busy servers.

## Expected behavior

If the plugin loads and `playerhud.use` is granted, an awake, alive player should see a small dark panel with the configured items within one update interval. The health number should change after damage at the next refresh. `/hud off` should remove the panel and `/hud` should bring it back. Reloading or unloading the plugin should remove all panels.

## Known limitations

- Opt-out choices are not saved; they reset on reconnect and on reload.
- The panel is destroyed and re-added when the text changes. The notes record an `Update` flag on `CuiElement`, but its behaviour was not read, so it is not used.
- The health value is read from the server, so it can lag by up to one update interval.
- The clock is the server's local time, not the player's.
- A very large server sends many small UI updates every interval; use a longer interval (see [Performance and memory management](lesson:L094)).
- Other plugins that draw in the same screen area can overlap; change the anchors.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here:

- `player.health`, `IsSleeping()`, `IsConnected` and `ChatMessage(...)` come from the game assemblies; `IsAlive()` and `health` appear in the notes (R-D-48), the others were not read.
- `BasePlayer.activePlayerList` enumeration is used as in the notes (R-D-46); the online count is counted in a loop instead of relying on a `Count` member.
- `CuiPanel`, `CuiLabel` and `CuiElementContainer.Add(element, parent, name)` follow the notes (R-F-5 to R-F-8); `"Hud"` as parent is the default recorded in the notes, not tested.
- Whether Carbon destroys timers on unload is unverified, so the plugin destroys its own timer.
- `OnServerInitialized` firing on a runtime reload is from the notes for Oxide; Carbon was not checked.
- `ObjectCreationHandling`, JSON formatting of `2.0` and other serialization details were not run.

> **Unverified:** Game members such as `BasePlayer` members come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.
