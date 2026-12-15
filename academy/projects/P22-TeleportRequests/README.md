---
id: P22
title: Teleport requests
summary: Players ask to teleport to each other with /tpr, answer with /tpa or /tpd, under timeouts, cooldowns, warmups and safety checks.
level: a
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /tpr
  - /tpa
  - /tpd
permissions:
  - teleportrequests.use
  - teleportrequests.bypass
dependencies:
  - None
lessons:
  - L028
  - L038
  - L045
  - L050
  - L051
  - L083
---

## Overview

TeleportRequests lets one player ask another to be teleported to them. The target must agree. A request expires after a timeout, a successful teleport starts a cooldown, a short warmup runs between agreeing and moving, and the state of both players is checked again at the moment of teleporting. The plugin is self-contained and uses no other plugin.

It is an advanced example because several timers, several lookup tables and a game action with side effects have to stay consistent when players disconnect, die or leave in the middle of a request.

## Features

- `/tpr <name>` sends a request; names are matched case-insensitively, exact match first, then a unique partial match. Ambiguous names are refused.
- The target answers with `/tpa` (accept) or `/tpd` (decline). The requester can also cancel with `/tpd`.
- One open request per requester and one per target, so players cannot be flooded.
- Configurable request timeout, warmup, post-teleport cooldown, minimum gap between requests and optional maximum distance.
- Safety checks: both players must be connected, alive and awake when the request is sent and again when the teleport happens.
- All timers are destroyed on unload; a disconnecting player's requests and warmups are cancelled.
- Messages are in the Oxide lang system (`oxide/lang/en/TeleportRequests.json`).

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/tpr <name>` | Players with `teleportrequests.use` | Sends a request to teleport to the named online player. |
| `/tpa` | Players with `teleportrequests.use` | Accepts the request waiting for you; the requester teleports after the warmup. |
| `/tpd` | Players with `teleportrequests.use` | Declines a request sent to you, or cancels your own request or warmup. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `teleportrequests.use` | Required for all three commands. |
| `teleportrequests.bypass` | Skips the post-teleport cooldown for the requester. Give it only to trusted ranks. |

## Configuration

The file `oxide/config/TeleportRequests.json` (Carbon: `carbon/configs/TeleportRequests.json`) is created on first load. Out-of-range values are clamped when the plugin loads.

| Setting | Meaning |
| --- | --- |
| `Request timeout (seconds)` | How long the target has to answer (5 to 600). |
| `Teleport warmup (seconds)` | Delay between `/tpa` and the move (0 to 60); 0 teleports at once. |
| `Cooldown after teleport (seconds)` | Wait before the same requester can ask again (0 to 86400). |
| `Minimum seconds between requests` | Anti-spam gap between two `/tpr` commands (0 to 600). |
| `Maximum distance in meters (0 = unlimited)` | Refuses requests when the players are farther apart. |
| `Arrival height offset (meters)` | Added to the target's height so the player does not arrive inside the ground (0 to 5). |

Default file:

```json file=TeleportRequests.config.json
{
  "Request timeout (seconds)": 30,
  "Teleport warmup (seconds)": 5,
  "Cooldown after teleport (seconds)": 300,
  "Minimum seconds between requests": 10,
  "Maximum distance in meters (0 = unlimited)": 0,
  "Arrival height offset (meters)": 0.5
}
```

If the file contains malformed JSON the plugin logs a warning and runs with defaults in memory without overwriting your file, so you can fix it.

## Dependencies

None. The plugin uses only Oxide libraries, Unity and game types.

## Installation

1. Copy `TeleportRequests.cs` into the plugin folder (plugins hot-load; no restart is needed).
   - Oxide, Windows: `<server>\oxide\plugins\`
   - Oxide, Ubuntu: `<server>/oxide/plugins/`
   - Carbon, Windows: `<server>\carbon\plugins\`
   - Carbon, Ubuntu: `<server>/carbon/plugins/`
2. Watch the server console for a compile message. Fix any error before continuing (see [Compiler errors](lesson:L089)).
3. Grant the permission to a group or user. Oxide: `oxide.grant group default teleportrequests.use`. Carbon: `c.grant group default teleportrequests.use`.
4. Optionally grant `teleportrequests.bypass` to a trusted group the same way.
5. Reload after changing the code or config: Oxide `oxide.reload TeleportRequests`, Carbon `c.reload TeleportRequests`.

## Customization

- Lengthen the warmup to 10 seconds and the cooldown to 900 to make teleporting costly.
- Set `Maximum distance in meters` to limit requests to a region.
- Edit the English messages in `oxide/lang/en/TeleportRequests.json` or add another language folder.
- Add a rule inside `IsEligible` to block teleporting in specific situations once you have confirmed the game members you need in your IDE.
- Add a combat check by recording the time of the last damage a player took and refusing in `IsEligible` (this is not included because it needs a damage hook).

## Expected behavior

If the plugin loads and the permission is granted, `/tpr Alex` should tell you the request was sent and tell Alex how to answer. If Alex types `/tpa`, both players should see a countdown message and, after the warmup, the requester should arrive near Alex. If nobody answers, both should see an expiry message after the timeout. Asking again during the cooldown should show the remaining seconds.

## Known limitations

- Requests are held in memory only. A reload, restart or wipe clears pending requests and cooldowns.
- Only the requester travels (to the target). There is no "teleport you to me" form and no home or warp system.
- There is no combat, building-privilege, monument or water check. Teleporting into the target's position plus the height offset can place a player inside an object on some terrain.
- Names are matched by display name; two players with similar names require typing more letters.
- Cooldown starts only after a successful teleport, so a player can repeatedly start requests (limited by the minimum gap).

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here:

- `TryTeleport` calls `Player.Teleport(player, destination)`. Oxide's player library has a Teleport method, but its exact signature is not confirmed here. Confirm in your IDE; only that method needs changing.
- `PositionOf` reads `player.transform.position`; confirm that `BasePlayer` exposes it.
- `Say` uses `player.ChatMessage(...)`, which is not confirmed by the Oxide or Carbon documentation.
- `IsSleeping()`, `IsConnected` and `IsAlive()` come from the game assemblies and can change with Rust updates.
- `BasePlayer.activePlayerList` is used to list online players; it comes from the game assemblies.
- Carbon behaviour for timers on unload was not verified; the plugin destroys its timers itself.

> **Unverified:** Game members such as `BasePlayer` members come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.
