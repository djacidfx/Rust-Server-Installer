[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P30 Complete server essentials capstone

Level: Advanced · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

ServerEssentials is the capstone of the Academy. It does nothing new on its own: every feature appeared in an earlier project, and the lesson here is how to put six of them in one plugin without it turning into a mess. The file is organised in regions (constants and fields, configuration, data, localization, lifecycle, hooks, commands, helpers) in the order of the professional template. Read the code top to bottom after you have finished the other advanced projects. Related projects: [P03](Academy-P03-Welcome-messages), [P04](Academy-P04-Server-rules), [P06](Academy-P06-Automatic-announcements), [P11](Academy-P11-Player-statistics), [P20](Academy-P20-Player-reports), [P24](Academy-P24-In-game-help-menu).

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

Data is stored in `oxide/data/ServerEssentials.json` (Carbon: `carbon/data/`); see `ServerEssentials.data.example.json`. It contains Steam ids, display names and free text from players, which is personal data. Keep the file private, delete old reports with `/reports clear`, and tell your players what you keep (see [lesson L093](Academy-L093-Credentials-and-player-privacy)). Edit messages by creating `oxide/lang/<code>/ServerEssentials.json`.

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
- Statistics are never reset on wipe; delete the data file or add a wipe hook (see [lesson L104](Academy-L104-Wipes-and-data-lifetime)) if you want that.
- Staff are alerted only if online when the report arrives.
- The help list is written by hand and must be updated when commands change.
- The chat commands `/rules`, `/stats`, `/report` and `/reports` are also registered by the projects [P04](Academy-P04-Server-rules), [P11](Academy-P11-Player-statistics) and [P20](Academy-P20-Player-reports). Do not install those alongside this plugin.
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


## Source files

### ServerEssentials.config.example.json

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

### ServerEssentials.cs

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// ServerEssentials - Rust Plugin Academy capstone project P30 (advanced).
// One well-structured plugin that combines: a welcome message, /rules, rotating announcements,
// per-player statistics (/stats), player reports (/report, /reports) and a help command (/serverhelp).
// It follows the structure of the professional template: constants, permissions, configuration,
// data, localization, lifecycle, hooks, commands, helpers, cleanup.
//
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an unofficial community project and is not affiliated with Facepunch Studios.

using System;
using System.Collections.Generic;
using System.Text;
using Newtonsoft.Json;
using Oxide.Core;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("Server Essentials", "WildCat Studio", "1.0.0")]
    [Description("Welcome, rules, announcements, statistics, reports and help in one plugin.")]
    public class ServerEssentials : RustPlugin
    {
        #region Constants and fields
        private const string PermAdmin = "serveressentials.admin";
        private const string DataName = "ServerEssentials";
        private const int MaxReasonLength = 200;

        private Configuration config;
        private StoredData data;
        private Timer announceTimer;
        private int nextAnnouncement;
        private bool dataDirty;
        private bool dataReadable = true; // false when the data file could not be read: then nothing is written

        // In-memory only: when each connected player's session began, and report cooldowns.
        private readonly Dictionary<ulong, float> sessionStart = new Dictionary<ulong, float>();
        private readonly Dictionary<ulong, float> lastReport = new Dictionary<ulong, float>();
        #endregion

        #region Configuration
        private class Configuration
        {
            // CUSTOMIZE: shown a few seconds after a player connects. {0} is the player's name.
            [JsonProperty("Welcome message ({0} = name, empty = off)")]
            public string Welcome = "Welcome, {0}! Type /rules and /serverhelp to get started.";

            [JsonProperty("Seconds to wait before the welcome message")]
            public float WelcomeDelay = 5f;

            // CUSTOMIZE: your server rules, one per line.
            [JsonProperty("Rules", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> Rules = new List<string>
            {
                "1. Be respectful to other players.",
                "2. No cheating or exploiting bugs.",
                "3. Follow the instructions of the staff."
            };

            // CUSTOMIZE: messages sent in turn. Leave the list empty to turn announcements off.
            [JsonProperty("Announcements", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> Announcements = new List<string>
            {
                "Tip: type /rules to read the server rules.",
                "Tip: type /report <player> <reason> if someone breaks the rules."
            };

            [JsonProperty("Minutes between announcements")]
            public float AnnouncementMinutes = 10f;

            [JsonProperty("Seconds between reports from one player")]
            public float ReportCooldown = 60f;

            [JsonProperty("Maximum stored reports")]
            public int MaxReports = 100;
        }

        protected override void LoadDefaultConfig() => config = new Configuration();

        private void LoadConfiguration()
        {
            bool readable = true;
            try { config = Config.ReadObject<Configuration>(); }
            catch (Exception ex)
            {
                readable = false;
                config = null;
                PrintWarning($"Configuration unreadable, using defaults in memory and leaving the file as it is: {ex.GetType().Name}");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
            }
            if (config == null) { config = new Configuration(); readable = false; }
            if (config.Rules == null) config.Rules = new List<string>();
            if (config.Announcements == null) config.Announcements = new List<string>();
            config.WelcomeDelay = Mathf.Clamp(config.WelcomeDelay, 0f, 60f);
            config.AnnouncementMinutes = Mathf.Clamp(config.AnnouncementMinutes, 1f, 1440f);
            config.ReportCooldown = Mathf.Clamp(config.ReportCooldown, 5f, 3600f);
            config.MaxReports = Mathf.Clamp(config.MaxReports, 10, 1000);
            if (readable) SaveConfig(); // never overwrite a file we could not read
        }

        protected override void SaveConfig() => Config.WriteObject(config, true);
        #endregion

        #region Data
        private class StoredData
        {
            // Key: Steam id as text.
            public Dictionary<string, PlayerStats> Players = new Dictionary<string, PlayerStats>();
            public List<Report> Reports = new List<Report>();
        }

        private class PlayerStats
        {
            public string FirstSeenUtc;
            public string LastSeenUtc;
            public int Visits;
            public double MinutesPlayed;
        }

        private class Report
        {
            public string TimeUtc;
            public string ReporterId;
            public string ReporterName;
            public string TargetId;
            public string TargetName;
            public string Reason;
        }

        private void LoadData()
        {
            try { data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName); }
            catch (Exception ex)
            {
                dataReadable = false;
                data = null;
                PrintError($"Data file unreadable. Statistics and reports are kept in memory only and the file is left untouched; fix or move it, then reload: {ex.GetType().Name}");
            }
            if (data == null) data = new StoredData();
            if (data.Players == null) data.Players = new Dictionary<string, PlayerStats>();
            if (data.Reports == null) data.Reports = new List<Report>();
        }

        private void SaveData()
        {
            if (!dataReadable) return; // never replace a damaged file with an empty one
            Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
            dataDirty = false;
        }
        #endregion

        #region Localization
        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to do that.",
                ["RulesHeader"] = "Server rules:",
                ["NoRules"] = "No rules have been set.",
                ["Stats"] = "Visits: {0}. Time played: {1} minutes. First seen: {2}.",
                ["NoStats"] = "No statistics are recorded for you yet.",
                ["ReportUsage"] = "Usage: /report <player name> <reason>",
                ["NoSuchPlayer"] = "No online player matches '{0}'.",
                ["ManyPlayers"] = "More than one player matches '{0}'. Type more of the name.",
                ["CannotSelf"] = "You cannot report yourself.",
                ["TooFast"] = "Please wait {0} seconds before sending another report.",
                ["ReportSaved"] = "Thank you. Your report about {0} was recorded.",
                ["AdminAlert"] = "New report about {0}. Use /reports to read it.",
                ["ReportsHeader"] = "Reports ({0}):",
                ["ReportLine"] = "{0} | {1} reported {2}: {3}",
                ["NoReports"] = "There are no reports.",
                ["ReportsCleared"] = "All reports were deleted.",
                ["HelpHeader"] = "Available commands:",
                ["HelpRules"] = "/rules - read the server rules",
                ["HelpStats"] = "/stats - your own statistics",
                ["HelpReport"] = "/report <player> <reason> - report a player to the staff",
                ["HelpHelp"] = "/serverhelp - this list",
                ["HelpReports"] = "/reports [clear] - read or delete reports (staff)"
            }, this, "en");
        }

        private string Msg(string key, string userId, params object[] args)
        {
            string text = lang.GetMessage(key, this, userId);
            return args == null || args.Length == 0 ? text : string.Format(text, args);
        }

        private void Reply(BasePlayer player, string key, params object[] args)
        {
            if (player != null && player.IsConnected) player.ChatMessage(Msg(key, player.UserIDString, args));
        }
        #endregion

        #region Lifecycle
        private void Init()
        {
            permission.RegisterPermission(PermAdmin, this);
        }

        private void Loaded()
        {
            LoadConfiguration();
            LoadData();
        }

        private void OnServerInitialized(bool initial)
        {
            // Players who are already online (after a reload) get a session start now.
            foreach (BasePlayer player in BasePlayer.activePlayerList)
                if (player != null && player.IsConnected) StartSession(player);
            if (config.Announcements.Count > 0)
                announceTimer = timer.Every(config.AnnouncementMinutes * 60f, Announce);
        }

        private void OnServerSave()
        {
            // Add the time played so far, then write the data file.
            foreach (BasePlayer player in BasePlayer.activePlayerList)
                if (player != null) CloseSession(player, true);
            if (dataDirty) SaveData();
        }

        private void Unload()
        {
            if (announceTimer != null) timer.Destroy(ref announceTimer);
            foreach (BasePlayer player in BasePlayer.activePlayerList)
                if (player != null) CloseSession(player, false);
            if (data != null) SaveData();
            sessionStart.Clear();
            lastReport.Clear();
        }
        #endregion

        #region Hooks
        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null) return;
            StartSession(player);
            PlayerStats stats = GetStats(player.UserIDString, true);
            stats.Visits++;
            stats.LastSeenUtc = NowText();
            dataDirty = true;

            if (string.IsNullOrWhiteSpace(config.Welcome)) return;
            ulong id = player.userID;
            timer.Once(config.WelcomeDelay, () =>
            {
                // The player may have left during the delay: look them up again instead of keeping the object.
                BasePlayer still = FindOnlineById(id);
                if (still != null) still.ChatMessage(SafeFormat(config.Welcome, CleanName(still.displayName)));
            });
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            CloseSession(player, false);
            sessionStart.Remove(player.userID);
            lastReport.Remove(player.userID);
        }
        #endregion

        #region Commands
        [ChatCommand("rules")]
        private void CmdRules(BasePlayer player, string command, string[] args)
        {
            if (config.Rules.Count == 0) { Reply(player, "NoRules"); return; }
            Reply(player, "RulesHeader");
            foreach (string rule in config.Rules) player.ChatMessage(rule);
        }

        [ChatCommand("stats")]
        private void CmdStats(BasePlayer player, string command, string[] args)
        {
            CloseSession(player, true); // fold the current session into the totals first
            PlayerStats stats = GetStats(player.UserIDString, false);
            if (stats == null) { Reply(player, "NoStats"); return; }
            Reply(player, "Stats", stats.Visits, (int)stats.MinutesPlayed, stats.FirstSeenUtc ?? "?");
        }

        [ChatCommand("report")]
        private void CmdReport(BasePlayer player, string command, string[] args)
        {
            if (args == null || args.Length < 2) { Reply(player, "ReportUsage"); return; }

            float last, now = Time.realtimeSinceStartup;
            if (lastReport.TryGetValue(player.userID, out last) && now - last < config.ReportCooldown)
            {
                Reply(player, "TooFast", Mathf.CeilToInt(config.ReportCooldown - (now - last)));
                return;
            }

            BasePlayer target;
            string error = FindByName(args[0], out target);
            if (error != null) { Reply(player, error, args[0]); return; }
            if (target == player) { Reply(player, "CannotSelf"); return; }

            string reason = string.Join(" ", args, 1, args.Length - 1).Trim();
            if (reason.Length > MaxReasonLength) reason = reason.Substring(0, MaxReasonLength);
            if (reason.Length == 0) { Reply(player, "ReportUsage"); return; }

            data.Reports.Add(new Report
            {
                TimeUtc = NowText(),
                ReporterId = player.UserIDString,
                ReporterName = CleanName(player.displayName),
                TargetId = target.UserIDString,
                TargetName = CleanName(target.displayName),
                Reason = CleanText(reason)
            });
            int extra = data.Reports.Count - config.MaxReports;
            if (extra > 0) data.Reports.RemoveRange(0, extra);
            lastReport[player.userID] = now;
            SaveData();

            Reply(player, "ReportSaved", CleanName(target.displayName));
            foreach (BasePlayer p in BasePlayer.activePlayerList)
                if (p != null && p != player && permission.UserHasPermission(p.UserIDString, PermAdmin))
                    Reply(p, "AdminAlert", CleanName(target.displayName));
        }

        [ChatCommand("reports")]
        private void CmdReports(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin)) { Reply(player, "NoPermission"); return; }
            if (args != null && args.Length > 0 && args[0].ToLowerInvariant() == "clear")
            {
                data.Reports.Clear();
                SaveData();
                Reply(player, "ReportsCleared");
                return;
            }
            if (data.Reports.Count == 0) { Reply(player, "NoReports"); return; }
            Reply(player, "ReportsHeader", data.Reports.Count);
            // Show at most the newest ten so the chat is not flooded.
            for (int i = Math.Max(0, data.Reports.Count - 10); i < data.Reports.Count; i++)
            {
                Report r = data.Reports[i];
                Reply(player, "ReportLine", r.TimeUtc, r.ReporterName, r.TargetName, r.Reason);
            }
        }

        [ChatCommand("serverhelp")]
        private void CmdHelp(BasePlayer player, string command, string[] args)
        {
            Reply(player, "HelpHeader");
            Reply(player, "HelpRules");
            Reply(player, "HelpStats");
            Reply(player, "HelpReport");
            Reply(player, "HelpHelp");
            // Only list staff commands to staff. Hiding is a courtesy; the command itself checks permission.
            if (permission.UserHasPermission(player.UserIDString, PermAdmin)) Reply(player, "HelpReports");
        }
        #endregion

        #region Helpers
        private void Announce()
        {
            if (config.Announcements.Count == 0) return;
            if (nextAnnouncement >= config.Announcements.Count) nextAnnouncement = 0;
            string text = config.Announcements[nextAnnouncement++];
            if (string.IsNullOrWhiteSpace(text)) return;
            foreach (BasePlayer player in BasePlayer.activePlayerList)
                if (player != null && player.IsConnected) player.ChatMessage(text);
        }

        private PlayerStats GetStats(string id, bool create)
        {
            PlayerStats stats;
            if (data.Players.TryGetValue(id, out stats)) return stats;
            if (!create) return null;
            stats = new PlayerStats { FirstSeenUtc = NowText() };
            data.Players[id] = stats;
            return stats;
        }

        private void StartSession(BasePlayer player)
        {
            sessionStart[player.userID] = Time.realtimeSinceStartup;
        }

        // Adds the minutes played since the session started to the totals. When keepOpen is true the
        // session continues from now; otherwise it is closed.
        private void CloseSession(BasePlayer player, bool keepOpen)
        {
            float started;
            if (!sessionStart.TryGetValue(player.userID, out started)) return;
            float minutes = (Time.realtimeSinceStartup - started) / 60f;
            PlayerStats stats = GetStats(player.UserIDString, true);
            stats.MinutesPlayed += Math.Max(0f, minutes);
            stats.LastSeenUtc = NowText();
            dataDirty = true;
            if (keepOpen) sessionStart[player.userID] = Time.realtimeSinceStartup;
            else sessionStart.Remove(player.userID);
        }

        private BasePlayer FindOnlineById(ulong id)
        {
            foreach (BasePlayer p in BasePlayer.activePlayerList)
                if (p != null && p.userID == id && p.IsConnected) return p;
            return null;
        }

        // Returns null on success, or the lang key of the error. A full match wins over partial matches.
        private string FindByName(string text, out BasePlayer found)
        {
            found = null;
            if (string.IsNullOrWhiteSpace(text) || text.Length > 40) return "NoSuchPlayer";
            int partial = 0;
            foreach (BasePlayer p in BasePlayer.activePlayerList)
            {
                if (p == null || !p.IsConnected || p.displayName == null) continue;
                if (string.Equals(p.displayName, text, StringComparison.OrdinalIgnoreCase)) { found = p; return null; }
                if (p.displayName.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0) { found = p; partial++; }
            }
            if (partial == 1) return null;
            found = null;
            return partial == 0 ? "NoSuchPlayer" : "ManyPlayers";
        }

        private static string NowText() => DateTime.UtcNow.ToString("yyyy-MM-dd HH:mm", System.Globalization.CultureInfo.InvariantCulture) + "Z";

        private static string SafeFormat(string template, string name)
        {
            try { return string.Format(template, name); }
            catch (FormatException) { return template; } // a mistake in the config must not break the hook
        }

        // Player-supplied text is shown to staff in chat: strip rich-text brackets and control characters.
        private static string CleanText(string text)
        {
            var sb = new StringBuilder(text.Length);
            foreach (char ch in text)
                if (ch != '<' && ch != '>' && !char.IsControl(ch)) sb.Append(ch);
            return sb.ToString();
        }

        private static string CleanName(string name)
        {
            string cleaned = CleanText(name ?? "?");
            return cleaned.Length > 24 ? cleaned.Substring(0, 24) : cleaned;
        }
        #endregion
    }
}
```

### ServerEssentials.data.example.json

```json
{
  "Players": {
    "76561198000000001": {
      "FirstSeenUtc": "2026-12-01 18:00Z",
      "LastSeenUtc": "2026-12-15 20:30Z",
      "Visits": 7,
      "MinutesPlayed": 412.5
    }
  },
  "Reports": [
    {
      "TimeUtc": "2026-12-15 19:12Z",
      "ReporterId": "76561198000000001",
      "ReporterName": "ExampleReporter",
      "TargetId": "76561198000000002",
      "TargetName": "ExampleTarget",
      "Reason": "Example reason text."
    }
  ]
}
```

Repository folder: [academy/projects/P30-ServerEssentials](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P30-ServerEssentials)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
