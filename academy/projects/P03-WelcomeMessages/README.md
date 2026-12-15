---
id: P03
title: Welcome messages
summary: Sends a configurable welcome message to each player a few seconds after they connect, using the OnPlayerConnected hook.
level: b
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands: []
permissions: []
dependencies:
  - None
lessons:
  - L030
  - L032
  - L035
  - L038
  - L054
  - L055
  - L056
---

## Overview

WelcomeMessages greets players when they join. It uses the `OnPlayerConnected` hook (a hook is a method the framework calls when something happens), waits a few seconds so the player has finished loading, and then sends every line from a configuration file. The text is yours to edit; no code change is needed.

## Features

- Runs automatically on connect; no command to type.
- One or more welcome lines from the configuration file.
- `{player}` in a line is replaced with the player's name, with angle brackets removed.
- A delay (default 5 seconds) so the message is not lost while the player is loading.
- Checks again that the player is still connected before sending.
- An `Enabled` switch, limits on delay and line count, and recovery from a damaged config file (the file is left untouched).
- Pending timers are stopped in `Unload`.

## Commands

None. The plugin reacts to a hook, not to a command. Players do not type anything.

## Permissions

None. Every player who connects receives the message.

## Configuration

The first time the plugin loads it creates `oxide/config/WelcomeMessages.json` (Carbon: `carbon/configs/WelcomeMessages.json`). The default is shown in `WelcomeMessages.config.example.json`:

```json
{
  "Enabled": true,
  "Delay seconds": 5.0,
  "Welcome lines": [
    "Welcome to the server, {player}!",
    "Type /rules to read the rules."
  ]
}
```

| Setting | Default | Meaning |
| --- | --- | --- |
| `Enabled` | `true` | Set to `false` to stop sending messages without unloading the plugin. |
| `Delay seconds` | `5.0` | Seconds to wait after connecting. Negative values become 0; values over 60 become 60. |
| `Welcome lines` | two lines | Each entry is one chat message. `{player}` becomes the player's name. Only the first 10 lines are used. Empty lines are skipped. |

After editing the file, reload the plugin (see Installation). If the JSON is damaged, the plugin prints a warning and uses the defaults in memory for that run. It does not overwrite the damaged file, so you can fix it (a JSON checker helps) and reload.

## Dependencies

None.

## Installation

1. Install Oxide or Carbon (never both).
2. Copy `WelcomeMessages.cs` into the plugins folder with the exact file name.
   - Oxide: `oxide/plugins`
   - Carbon: `carbon/plugins`
3. Windows (PowerShell), Oxide example:

```powershell
Copy-Item .\WelcomeMessages.cs C:\RustServer\oxide\plugins\WelcomeMessages.cs
```

4. Ubuntu (bash), Oxide example. For Carbon use `carbon/plugins`:

```bash
cp ./WelcomeMessages.cs /home/rust/server/oxide/plugins/WelcomeMessages.cs
```

5. Watch the console. The plugin loads and writes its configuration file. No permission needs to be granted, so `oxide.grant` and `c.grant` are not needed for this plugin.
6. Edit the configuration file, then reload: `oxide.reload WelcomeMessages` on Oxide or `c.reload WelcomeMessages` on Carbon.

## Customization

- Replace the lines in `Welcome lines` with your own: server name, Discord, wipe schedule.
- Add or remove lines (up to 10).
- Set `Delay seconds` higher if players report missing the message, lower if it feels slow.
- Add other placeholders by adding another `.Replace("{something}", value)` next to `{player}` in `SendWelcome`.
- Set `Enabled` to `false` during events when you do not want greetings.

## Expected behavior

If the plugin loads, a player who connects should receive the configured lines in chat after about the configured delay. A player who disconnects during the delay should receive nothing and cause no error. Reloading the plugin while timers are waiting should cancel them.

## Known limitations

- Players see the message on every connect, including reconnects. There is no "first time only" memory (that needs a data file; see [Persistent player data](lesson:L059)).
- Messages are plain chat text; there is no per-language translation.
- The right delay depends on how fast clients load; five seconds is a starting guess, not a measured value.
- Players who are already online when the plugin is loaded or reloaded are not greeted by this code, because it reacts only to new connections. Whether the framework also calls the hook for them is not confirmed.
- Other plugins that also welcome players will add their own messages.

## Qualification status

- Source-reviewed only.
- Not compiled.
- Not executed on a Rust server.
- Oxide status: source-level compatible in intent, not run.
- Carbon status: not run.
- Unverified assumptions that matter here: `OnPlayerConnected(BasePlayer)` is documented for Oxide, but its firing time relative to the client finishing loading is not documented; `BasePlayer.IsConnected`, `displayName`, `UserIDString`, `ChatMessage` and `activePlayerList` are game members to confirm in your IDE; Carbon's behaviour for `Config.ReadObject`, `ObjectCreationHandling.Replace` and timers on unload is not verified by this project.

> **Unverified:** Game members such as `BasePlayer.IsConnected` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.
