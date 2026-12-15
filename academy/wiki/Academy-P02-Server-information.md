[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P02 Server information

Level: Beginner · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

ServerInfo answers one question for players: "what is this server and how busy is it?" A player types `/info` and sees the server name, how many players are online and how long the server has been running.

The project also teaches an honest habit. Some game members are not confirmed by the sources used for this course, so the plugin keeps them in two tiny methods marked `UNVERIFIED:`. If one of them fails to compile on your server, you change one line and the rest keeps working.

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

None. The command only reads public information. If you want to restrict it, follow the permission pattern in [Hello World](Academy-P01-Hello-World).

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

1. Install Oxide or Carbon on your Rust server (never both).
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


## Source files

### ServerInfo.cs

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// ServerInfo - shows the server name, how many players are online and how long the server has been running.
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an unofficial community project and is not affiliated with Facepunch Studios.
//
// Players type /info. Everyone may use it, so there is no permission.
//
// Which parts are confirmed and which are not:
//   - Player count:  BasePlayer.activePlayerList is used by Oxide's own Rust code (confirmed in research).
//   - Uptime:        UnityEngine.Time.realtimeSinceStartup is documented by Unity (confirmed).
//   - Server name and maximum players: these come from game settings (ConVars). The names used below
//     are NOT confirmed by this project, so they are isolated in two small methods marked "UNVERIFIED:".
//     If either line does not compile on your server, replace it with the fixed text shown in the comment.

using System;
using System.Text;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("Server Info", "WildCat Studio", "1.0.0")]
    [Description("Shows the server name, player count and uptime with /info.")]
    public class ServerInfo : RustPlugin
    {
        // CUSTOMIZE: the name shown if the game setting cannot be read.
        private const string FallbackServerName = "My Rust Server";

        // CUSTOMIZE: shown when the maximum player count cannot be read. Use 0 to hide the maximum.
        private const int FallbackMaxPlayers = 0;

        // ---------------------------------------------------------------
        // The chat command
        // ---------------------------------------------------------------

        [ChatCommand("info")]
        private void InfoCommand(BasePlayer player, string command, string[] args)
        {
            // Always check for null before using a player.
            if (player == null)
            {
                return;
            }

            // The command takes no arguments; anything typed after /info is ignored on purpose.
            string name = CleanText(GetServerName());
            int online = GetPlayerCount();
            int max = GetMaxPlayers();
            string uptime = FormatUptime(GetUptimeSeconds());

            StringBuilder message = new StringBuilder();
            message.AppendLine("Server: " + name);

            if (max > 0)
            {
                message.AppendLine("Players: " + online + " / " + max);
            }
            else
            {
                message.AppendLine("Players: " + online);
            }

            message.Append("Uptime: " + uptime);

            player.ChatMessage(message.ToString());
        }

        // ---------------------------------------------------------------
        // Confirmed pieces
        // ---------------------------------------------------------------

        // Counts the players who are connected and awake right now.
        // BasePlayer.activePlayerList is a list of connected players (sleepers are not in it).
        private int GetPlayerCount()
        {
            return BasePlayer.activePlayerList.Count;
        }

        // Seconds since the server program started. Time.realtimeSinceStartup is a float,
        // so it loses precision after many days; that is fine for a friendly display.
        private double GetUptimeSeconds()
        {
            return UnityEngine.Time.realtimeSinceStartup;
        }

        // Turns a number of seconds into text such as "2d 3h 15m". Pure arithmetic, nothing game-specific.
        private string FormatUptime(double seconds)
        {
            if (seconds < 0)
            {
                seconds = 0;
            }

            TimeSpan span = TimeSpan.FromSeconds(seconds);

            if (span.TotalDays >= 1)
            {
                return span.Days + "d " + span.Hours + "h " + span.Minutes + "m";
            }

            if (span.TotalHours >= 1)
            {
                return span.Hours + "h " + span.Minutes + "m";
            }

            return span.Minutes + "m " + span.Seconds + "s";
        }

        // Removes angle brackets so a server name containing colour tags cannot break the chat line.
        private string CleanText(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return FallbackServerName;
            }

            return text.Replace("<", string.Empty).Replace(">", string.Empty);
        }

        // ---------------------------------------------------------------
        // Unverified pieces: the only two places that use game settings
        // ---------------------------------------------------------------

        // UNVERIFIED: ConVar.Server.hostname is believed to hold the server name set with +server.hostname,
        // but it is not confirmed in this project's research. In your IDE, check that ConVar.Server exists
        // and that "hostname" is a string. If it does not compile, replace the body with:
        //     return FallbackServerName;
        private string GetServerName()
        {
            return ConVar.Server.hostname;
        }

        // UNVERIFIED: ConVar.Server.maxplayers is believed to hold the value set with +server.maxplayers,
        // but it is not confirmed in this project's research. Confirm the name and the type (int) in your IDE.
        // If it does not compile, replace the body with:
        //     return FallbackMaxPlayers;
        private int GetMaxPlayers()
        {
            return ConVar.Server.maxplayers;
        }
    }
}
```

Repository folder: [academy/projects/P02-ServerInfo](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P02-ServerInfo)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
