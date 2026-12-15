[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P11 Player statistics

Level: Intermediate · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

PlayerStats stores a small record for every player who joins: when they were first and last seen, how many times they joined, how many chat messages they sent and how many times they respawned. A player reads their own record with `/stats`. Staff can read or delete any record by SteamID.

The project teaches a typed data class, a typed configuration class, safe loading of both, the dirty-flag save pattern and permission checks on every command.

## Features

- Counters for joins, chat messages and respawns, each switchable in the configuration.
- Data file keyed by SteamID string, saved on `OnServerSave`, on a timer and in `Unload`.
- A damaged data file is never overwritten: the plugin keeps working in memory and logs an error.
- Optional storage of display names (privacy switch).
- English messages through the Lang API.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/stats` | Players with `playerstats.use` | Shows your own counters. |
| `/stats <SteamID>` | Players with `playerstats.use` and `playerstats.admin` | Shows another player's record. The id must be 17 digits. |
| `/statsreset <SteamID>` | Players with `playerstats.admin` | Removes that player's record. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `playerstats.use` | Allows `/stats` for the player's own record. |
| `playerstats.admin` | Allows reading and resetting other players' records. |

## Configuration

The file is `oxide/config/PlayerStats.json` (Carbon: `carbon/configs/PlayerStats.json`). Defaults the plugin generates:

```json
{
  "Autosave interval (minutes)": 10,
  "Count joins": true,
  "Count chat messages": true,
  "Count respawns": true,
  "Store display names": true
}
```

| Setting | Meaning |
| --- | --- |
| `Autosave interval (minutes)` | How often changed data is written. Values below 1 are raised to 1. |
| `Count joins` | Increase `Joins` each time the player connects. |
| `Count chat messages` | Increase `ChatMessages` for each chat message. The message text is never stored. |
| `Count respawns` | Increase `Respawns` each time the player respawns. |
| `Store display names` | When `false`, the name field stays empty and `/stats` shows the SteamID instead. |

The data file is `oxide/data/PlayerStats.json` (Carbon: `carbon/data/`). See `PlayerStats.data.example.json`.

## Dependencies

None. Only Oxide's own libraries (`permission`, `lang`, `timer`, `Interface.Oxide.DataFileSystem`) are used.

## Installation

1. Copy `PlayerStats.cs` into the plugins folder. Oxide: `oxide/plugins` (Windows `...\oxide\plugins`, Ubuntu `.../oxide/plugins`). Carbon: `carbon/plugins`.
2. The file watcher should load it on its own. To reload by hand use `oxide.reload PlayerStats` (Carbon: `c.reload PlayerStats`).
3. Grant the permissions from the server console: `oxide.grant group default playerstats.use` and `oxide.grant user <SteamID> playerstats.admin` (Carbon: `c.grant group default playerstats.use`, `c.grant user <SteamID> playerstats.admin`).
4. Join the server and type `/stats`.

## Customization

- Add a counter: add a field to `PlayerRecord`, a switch to `Configuration` and a hook that increases it. Old data files still load; the new field starts at zero.
- Keep names off disk: set `Store display names` to `false`.
- Change the date format in `CmdStats` (marked in the code by the format string).
- Add a second language by adding a `lang` file after the plugin has generated `en`.

## Expected behavior

If the plugin loads you should see no error in the console and a `PlayerStats` configuration and data file appear after the first run. A permitted player typing `/stats` should see a header and the enabled counters. Counters should grow as the player rejoins, chats and respawns. After a reload the numbers should still be there.

## Known limitations

- A record only exists once the player has connected or chatted after the plugin loaded; players already online at load get a record on their next counted event.
- There is no wipe handling: records survive map wipes. Decide your own policy (lesson L104).
- Counters are plain integers with no overflow protection; this is not a concern for realistic servers.
- `/stats <SteamID>` does not look players up by name.
- The data file grows with every player ever seen; there is no expiry.
- Storing SteamIDs and names is personal data. Tell players and delete records on request with `/statsreset`.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here:

- The `ConVar.Chat.ChatChannel` type name in the `OnPlayerChat` signature (hook name and parameters come from the Oxide hook documentation; the namespace is an assumption).
- `BasePlayer.displayName`, `UserIDString`, `IsConnected` and `ChatMessage` come from the game assemblies, not from Oxide or Carbon documentation.
- `OnPlayerChat` counts messages from every channel, including team chat; this has not been checked.
- `OnPlayerRespawned` also fires for the first spawn after a wipe; not confirmed.
- Whether Carbon calls all four hooks identically is not verified.


## Source files

### PlayerStats.config.example.json

```json
{
  "Autosave interval (minutes)": 10,
  "Count joins": true,
  "Count chat messages": true,
  "Count respawns": true,
  "Store display names": true
}
```

### PlayerStats.cs

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// PlayerStats - P11 of the Rust Plugin Academy (WildCat Studio, unofficial).
// Framework: Oxide RustPlugin. Carbon runs Oxide-style plugins; this project has not verified that.
// Status: source-reviewed only. Not compiled, not executed on a Rust server, not runtime-qualified.
//
// What it does: keeps a few per-player counters (joins, chat messages, respawns) in a data file
// and lets a player read them with /stats. Staff with the admin permission can read or reset
// another player's record by SteamID.

using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("PlayerStats", "WildCat Studio", "1.0.0")]
    [Description("Per-player counters kept in a data file and shown with /stats.")]
    public class PlayerStats : RustPlugin
    {
        #region Constants and fields

        private const string PermUse = "playerstats.use";
        private const string PermAdmin = "playerstats.admin";
        private const string DataName = "PlayerStats";

        private Configuration config;
        private StoredData data;
        private bool dataSafeToSave = true; // false when the data file could not be read: never overwrite it
        private bool dirty;                 // true when memory differs from the file
        private Timer saveTimer;

        #endregion

        #region Configuration

        // Every setting here appears in oxide/config/PlayerStats.json (Carbon: carbon/configs).
        private class Configuration
        {
            // CUSTOMIZE: how often changed data is written to disk, in minutes.
            [JsonProperty("Autosave interval (minutes)")]
            public int AutosaveMinutes = 10;

            // CUSTOMIZE: switch a counter off if you do not want to store it.
            [JsonProperty("Count joins")]
            public bool CountJoins = true;

            [JsonProperty("Count chat messages")]
            public bool CountChat = true;

            [JsonProperty("Count respawns")]
            public bool CountRespawns = true;

            // CUSTOMIZE: privacy. When true the plugin stores the display name next to the SteamID.
            [JsonProperty("Store display names")]
            public bool StoreNames = true;
        }

        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();
            try
            {
                config = Config.ReadObject<Configuration>();
                if (config == null) throw new Exception("Configuration file was empty.");
            }
            catch (Exception ex)
            {
                PrintWarning("Configuration could not be read (" + ex.GetType().Name + "). Using defaults.");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                LoadDefaultConfig();
            }

            // Clamp values so a typo in the file cannot break the plugin.
            if (config.AutosaveMinutes < 1) config.AutosaveMinutes = 1;
            SaveConfig();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        #endregion

        #region Data

        private class PlayerRecord
        {
            public string Name = "";
            public long FirstSeen;   // Unix seconds, UTC
            public long LastSeen;    // Unix seconds, UTC
            public int Joins;
            public int ChatMessages;
            public int Respawns;
        }

        private class StoredData
        {
            public Dictionary<string, PlayerRecord> Players = new Dictionary<string, PlayerRecord>();
        }

        private void LoadData()
        {
            try
            {
                // ReadObject writes a default file when it is missing and throws on malformed JSON.
                data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
                if (data == null || data.Players == null) data = new StoredData();
            }
            catch (Exception ex)
            {
                PrintError("Data file could not be read: " + ex.GetType().Name + ". Stats are in memory only and the file will NOT be overwritten.");
                data = new StoredData();
                dataSafeToSave = false;
            }
        }

        private void SaveData()
        {
            if (!dirty || data == null) return;
            if (!dataSafeToSave) return;
            Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
            dirty = false;
        }

        private static long Now()
        {
            return DateTimeOffset.UtcNow.ToUnixTimeSeconds();
        }

        // Returns the record for an id, creating it when needed.
        private PlayerRecord GetOrCreate(BasePlayer player)
        {
            PlayerRecord record;
            if (!data.Players.TryGetValue(player.UserIDString, out record))
            {
                record = new PlayerRecord();
                record.FirstSeen = Now();
                data.Players[player.UserIDString] = record;
            }
            if (config.StoreNames) record.Name = player.displayName ?? "";
            record.LastSeen = Now();
            dirty = true;
            return record;
        }

        #endregion

        #region Localization

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to use this command.",
                ["Header"] = "Statistics for {0}",
                ["Joins"] = "Joins: {0}",
                ["Chat"] = "Chat messages: {0}",
                ["Respawns"] = "Respawns: {0}",
                ["FirstSeen"] = "First seen (UTC): {0}",
                ["NoRecord"] = "No record found.",
                ["BadId"] = "Usage: /stats [SteamID]. A SteamID is 17 digits.",
                ["ResetDone"] = "Record for {0} was removed.",
                ["ResetUsage"] = "Usage: /statsreset <SteamID>",
            }, this, "en");
        }

        private string Msg(string key, string userId, params object[] args)
        {
            string template = lang.GetMessage(key, this, userId);
            return args.Length == 0 ? template : string.Format(template, args);
        }

        private void Reply(BasePlayer player, string key, params object[] args)
        {
            if (player == null || !player.IsConnected) return;
            player.ChatMessage(Msg(key, player.UserIDString, args));
        }

        #endregion

        #region Lifecycle

        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
            permission.RegisterPermission(PermAdmin, this);
        }

        private void OnServerInitialized()
        {
            // Config is loaded by now. Read data here, then start the autosave timer.
            LoadData();
            saveTimer = timer.Every(config.AutosaveMinutes * 60f, SaveData);
        }

        private void OnServerSave()
        {
            SaveData();
        }

        private void Unload()
        {
            if (saveTimer != null) saveTimer.Destroy();
            SaveData();
        }

        #endregion

        #region Hooks

        // Signature as documented for Oxide: void OnPlayerConnected(BasePlayer player)
        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null || data == null) return;
            PlayerRecord record = GetOrCreate(player);
            if (config.CountJoins) record.Joins++;
        }

        // Signature as documented for Oxide: void OnPlayerDisconnected(BasePlayer basePlayer, string strReason)
        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null || data == null) return;
            PlayerRecord record;
            if (data.Players.TryGetValue(player.UserIDString, out record))
            {
                record.LastSeen = Now();
                dirty = true;
            }
        }

        // Signature as documented for Oxide: object OnPlayerChat(BasePlayer player, string message, Chat.ChatChannel channel)
        // UNVERIFIED: the namespace of ChatChannel. We write ConVar.Chat.ChatChannel; confirm in your IDE.
        // We only count; returning null never cancels the message.
        private object OnPlayerChat(BasePlayer player, string message, ConVar.Chat.ChatChannel channel)
        {
            if (player == null || data == null || !config.CountChat) return null;
            GetOrCreate(player).ChatMessages++;
            return null;
        }

        // Signature as documented for Oxide: void OnPlayerRespawned(BasePlayer instance)
        private void OnPlayerRespawned(BasePlayer player)
        {
            if (player == null || data == null || !config.CountRespawns) return;
            GetOrCreate(player).Respawns++;
        }

        #endregion

        #region Commands

        [ChatCommand("stats")]
        private void CmdStats(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                Reply(player, "NoPermission");
                return;
            }

            string targetId = player.UserIDString;
            if (args.Length > 0)
            {
                // Looking at someone else needs the admin permission.
                if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
                {
                    Reply(player, "NoPermission");
                    return;
                }
                if (!IsSteamId(args[0]))
                {
                    Reply(player, "BadId");
                    return;
                }
                targetId = args[0];
            }

            PlayerRecord record;
            if (data == null || !data.Players.TryGetValue(targetId, out record))
            {
                Reply(player, "NoRecord");
                return;
            }

            string name = string.IsNullOrEmpty(record.Name) ? targetId : record.Name;
            Reply(player, "Header", name);
            if (config.CountJoins) Reply(player, "Joins", record.Joins);
            if (config.CountChat) Reply(player, "Chat", record.ChatMessages);
            if (config.CountRespawns) Reply(player, "Respawns", record.Respawns);
            Reply(player, "FirstSeen", DateTimeOffset.FromUnixTimeSeconds(record.FirstSeen).ToString("yyyy-MM-dd HH:mm"));
        }

        [ChatCommand("statsreset")]
        private void CmdStatsReset(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                Reply(player, "NoPermission");
                return;
            }
            if (args.Length != 1 || !IsSteamId(args[0]))
            {
                Reply(player, "ResetUsage");
                return;
            }
            if (data != null && data.Players.Remove(args[0]))
            {
                dirty = true;
                Reply(player, "ResetDone", args[0]);
            }
            else
            {
                Reply(player, "NoRecord");
            }
        }

        #endregion

        #region Helpers

        // A SteamID64 is a number with 17 digits. Reject anything else before using it as a key.
        private static bool IsSteamId(string text)
        {
            ulong parsed;
            return !string.IsNullOrEmpty(text) && text.Length == 17 && ulong.TryParse(text, out parsed);
        }

        #endregion
    }
}
```

### PlayerStats.data.example.json

```json
{
  "Players": {
    "76561198000000001": {
      "Name": "ExamplePlayer",
      "FirstSeen": 1765800000,
      "LastSeen": 1765886400,
      "Joins": 4,
      "ChatMessages": 27,
      "Respawns": 3
    }
  }
}
```

Repository folder: [academy/projects/P11-PlayerStats](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P11-PlayerStats)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
