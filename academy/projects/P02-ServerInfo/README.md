---
id: P02
title: Server information
summary: /info shows the server name, current player count and uptime, using confirmed APIs and two clearly isolated unverified lines.
level: b
framework: Oxide/uMod RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /info
permissions: []
dependencies:
  - None
lessons:
  - L028
  - L030
  - L013
  - L015
  - L017
---

## Overview

ServerInfo answers one question for players: "what is this server and how busy is it?" A player types `/info` and sees the server name, how many players are online and how long the server has been running.

The project also teaches an honest habit. Some game members are not confirmed by the research behind this course, so the plugin keeps them in two tiny methods marked `UNVERIFIED:`. If one of them fails to compile on your server, you change one line and the rest keeps working.

## Features

- `/info` for every player, with a three-line reply.
- Player count from `BasePlayer.activePlayerList` (used by Oxide's own Rust code).
- Uptime from `Time.realtimeSinceStartup`, formatted as days, hours and minutes.
- Server name and maximum players isolated in `GetServerName` and `GetMaxPlayers`.
- Colour tags are stripped from the name before it is shown.
- No configuration, no data file, no permission.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/info` | Every player | Shows the server name, players online (with the maximum if known) and uptime. Extra words are ignored. |

## Permissions

None. The command only reads public information. If you want to restrict it, follow the permission pattern in [Hello World](project:P01).

## Configuration

There is no configuration file. Edit these constants at the top of `ServerInfo.cs`:

| Setting | Default | Meaning |
| --- | --- | --- |
| `FallbackServerName` | `My Rust Server` | Shown if the real name is empty. |
| `FallbackMaxPlayers` | `0` | Used only if you replace `GetMaxPlayers` with `return FallbackMaxPlayers;`. A value of 0 hides the maximum. |

No `ServerInfo.config.example.json` is provided because the plugin writes no configuration.

## Dependencies

None.

## Installation

1. Install Oxide/uMod or Carbon on your Rust server (never both).
2. Copy `ServerInfo.cs` into the plugins folder, keeping the exact file name.
   - Oxide: `oxide/plugins`
   - Carbon: `carbon/plugins`
3. Windows (PowerShell), Oxide example:

```powershell
Copy-Item .\ServerInfo.cs C:\RustServer\oxide\plugins\ServerInfo.cs
```

4. Ubuntu (bash), Oxide example. For Carbon use `carbon/plugins`:

```bash
cp ./ServerInfo.cs /home/rust/server/oxide/plugins/ServerInfo.cs
```

5. Watch the console for a compile error. If the error names `ConVar.Server.hostname` or `ConVar.Server.maxplayers`, follow the comment above that method in the source and replace the body with the fixed value.
6. No permission needs to be granted. To reload after editing, save the file, or run `oxide.reload ServerInfo` (Oxide) or `c.reload ServerInfo` (Carbon).

## Customization

- Change the labels ("Server:", "Players:", "Uptime:") in `InfoCommand`.
- Replace `GetServerName` with `return "Your Server Name";` to show a fixed name.
- Add a line with your wipe day or website as another `message.AppendLine(...)`.
- Change the command word in `[ChatCommand("info")]`; keep it lower case and avoid words other plugins use.

## Expected behavior

If the plugin compiles and loads, typing `/info` should show something like:

```text
Server: My Rust Server
Players: 12 / 100
Uptime: 1d 4h 20m
```

Without a known maximum the players line shows only the count. Uptime counts from when the server program started, so it resets on every restart.

## Known limitations

- Player count includes connected players only; sleeping players are not counted.
- A player who is still connecting may or may not be in the list; the number can be off by one for a moment.
- `Time.realtimeSinceStartup` is a single-precision number, so after very long uptimes the seconds are approximate. The display only shows minutes for long runs.
- Uptime is the server program's uptime, not the time since the map was wiped.
- If the unverified members have a different name or type in your Rust version, the plugin will not compile until you apply the documented one-line replacement.
- A compile error cannot be caught at runtime; there is no try and catch for a missing member.

## Qualification status

- Source-reviewed only.
- Not compiled.
- Not executed on a Rust server.
- Oxide status: source-level compatible in intent, not run.
- Carbon status: not run.
- Unverified assumptions that matter here: `ConVar.Server.hostname` (a string) and `ConVar.Server.maxplayers` (an int) exist and are readable; `BasePlayer.activePlayerList` exposes a `Count` property; `Time.realtimeSinceStartup` is available in the plugin's references; `BasePlayer.ChatMessage` exists; Carbon exposes the same members.

> **Unverified:** Game members such as `BasePlayer.activePlayerList` and `ConVar.Server` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.
