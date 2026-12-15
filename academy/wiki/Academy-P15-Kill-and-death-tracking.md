[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P15 Kill and death tracking

Level: Intermediate · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

KillDeathTracker listens to `OnPlayerDeath(BasePlayer instance, HitInfo info)` and updates a record for the victim and, when there is a real human killer, for the killer. It keeps kills, deaths, the current kill streak and the best streak. Players read their numbers with `/kd`; `/kdtop` shows the leaders.

The project is mostly about edge cases: suicide is not a kill, an NPC is not a player, nature is not a killer, and the same pair farming each other should not inflate scores.

## Features

- Kills, deaths, streak and best streak per SteamID.
- Suicide handling: never a kill; a death only if configured.
- Deaths without a human killer counted only if configured.
- NPC-style victims and killers ignored (test isolated in one method).
- Repeat-kill window to discourage farming.
- The hook always returns `null`, so it never cancels a death.
- Saves on `OnServerSave`, on a timer and in `Unload`; a damaged data file is never overwritten.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/kd` | Players with `killdeathtracker.use` | Shows your kills, deaths, ratio and streaks. |
| `/kdtop` | Players with `killdeathtracker.use` | Shows the players with the most kills. |
| `/kdreset <SteamID>` | Players with `killdeathtracker.admin` | Removes that player's record. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `killdeathtracker.use` | Allows `/kd` and `/kdtop`. Tracking itself needs no permission. |
| `killdeathtracker.admin` | Allows `/kdreset`. |

## Configuration

File: `oxide/config/KillDeathTracker.json` (Carbon: `carbon/configs/KillDeathTracker.json`). Generated defaults:

```json
{
  "Count suicides as deaths": true,
  "Count deaths without a player killer": true,
  "Repeat kill window (seconds, 0 = off)": 60,
  "Top list size": 5,
  "Autosave interval (minutes)": 10
}
```

| Setting | Meaning |
| --- | --- |
| `Count suicides as deaths` | When the killer is the victim, add a death (never a kill). |
| `Count deaths without a player killer` | Add a death when the killer is missing, an NPC or an animal. |
| `Repeat kill window (seconds, 0 = off)` | The same killer killing the same victim again inside this window gives no extra kill (the victim still gets the death). |
| `Top list size` | Rows shown by `/kdtop`, 1 to 20. |
| `Autosave interval (minutes)` | How often changes are written. Minimum 1. |

Data file: `oxide/data/KillDeathTracker.json` (Carbon: `carbon/data/`). See `KillDeathTracker.data.example.json`.

## Dependencies

None.

## Installation

1. Copy `KillDeathTracker.cs` to `oxide/plugins` (Carbon: `carbon/plugins`). Windows example: `C:\rustserver\oxide\plugins`; Ubuntu example: `/home/rust/server/oxide/plugins`.
2. Wait for the automatic load or run `oxide.reload KillDeathTracker` (Carbon: `c.reload KillDeathTracker`).
3. Grant permissions: `oxide.grant group default killdeathtracker.use` and `oxide.grant user <SteamID> killdeathtracker.admin` (Carbon: `c.grant ...`).
4. Check the console for compile errors, then test with two accounts on a development server.

## Customization

- Switch the two `Count ...` settings to match your scoreboard rules.
- Credit a trap owner or an explosive's owner by changing `GetKillerPlayer` (the one method that reads the damage information).
- Ignore team kills by comparing team membership before step 4 of `OnPlayerDeath` (needs a team API not covered by the sources used for this project).
- Announce kills by calling `Reply` for the killer.
- Reset every record at wipe by deleting the data file while the plugin is unloaded (lesson L104).

## Expected behavior

If the plugin loads you should see no compile errors. When one human player kills another, the killer should gain a kill and a streak point and the victim a death and a reset streak. A suicide should add only a death, and only if enabled. A death to an animal or the environment should add a death only if enabled. Two quick kills of the same victim by the same killer should count once.

## Known limitations

- The hook does not fire when a player is wounded instead of dying (Oxide hook documentation). A player who is downed and then bleeds out may later die with no attacker information and be counted as an environmental death.
- Another plugin that cancels `OnPlayerDeath` may do so after this plugin has already counted the death; plugin order is not known.
- Whether sleeping players and players killed by traps, turrets, explosives, vehicles or helicopters are reported with a human initiator is not confirmed.
- The NPC test is a heuristic on the player id, not a game flag.
- Team kills are counted like any other kill.
- The anti-farming table is memory-only and is cleared when it reaches 2000 entries.
- Storing SteamIDs and names is personal data; remove records on request.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here (isolated in the region `Game-member isolation` of the code):

- `HitInfo.InitiatorPlayer` exists and returns the human attacker or `null`.
- Human players have `userID` at or above `76561197960265728` and NPC-style players do not.
- `BasePlayer.userID`, `displayName`, `UserIDString`, `IsConnected` and `ChatMessage` come from the game assemblies, not from Oxide or Carbon documentation.
- The `OnPlayerDeath` signature and its return behaviour come from the Oxide hook documentation (verified there for Oxide); Carbon behaviour is not verified.


## Source files

### KillDeathTracker.config.example.json

```json
{
  "Count suicides as deaths": true,
  "Count deaths without a player killer": true,
  "Repeat kill window (seconds, 0 = off)": 60,
  "Top list size": 5,
  "Autosave interval (minutes)": 10
}
```

### KillDeathTracker.cs

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// KillDeathTracker - P15 of the Rust Plugin Academy (WildCat Studio, unofficial).
// Framework: Oxide RustPlugin. Carbon runs Oxide-style plugins; this project has not verified that.
// Status: source-reviewed only. Not compiled, not executed on a Rust server, not runtime-qualified.
//
// What it does: counts player-versus-player kills and deaths using the OnPlayerDeath hook.
//   * A kill needs two different human players: a killer and a victim.
//   * Suicides (killer == victim) never give a kill. Whether they count as a death is a setting.
//   * Deaths with no human killer (fall, animal, NPC, cold...) count as a death only if enabled.
//   * Deaths of NPC-style players are ignored completely.
// The parts that depend on game members the sources used for this project do not confirm are isolated at the bottom of the file.

using System;
using System.Collections.Generic;
using System.Globalization;
using Newtonsoft.Json;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("KillDeathTracker", "WildCat Studio", "1.0.0")]
    [Description("Counts player kills and deaths, ignoring suicides and NPC cases carefully.")]
    public class KillDeathTracker : RustPlugin
    {
        #region Constants and fields

        private const string PermUse = "killdeathtracker.use";
        private const string PermAdmin = "killdeathtracker.admin";
        private const string DataName = "KillDeathTracker";

        private Configuration config;
        private StoredData data;
        private bool dataSafeToSave = true;
        private bool dirty;
        private Timer saveTimer;

        // "killerId:victimId" -> Unix seconds of the last counted kill (anti-farming window).
        private readonly Dictionary<string, long> lastPairKill = new Dictionary<string, long>();

        #endregion

        #region Configuration

        private class Configuration
        {
            // CUSTOMIZE: should dying to your own hand (suicide command, own explosive) add a death?
            [JsonProperty("Count suicides as deaths")]
            public bool CountSuicides = true;

            // CUSTOMIZE: should deaths with no human killer (fall, animals, NPCs, cold) add a death?
            [JsonProperty("Count deaths without a player killer")]
            public bool CountEnvironmentDeaths = true;

            // CUSTOMIZE: a second kill of the same victim by the same killer inside this window is not counted.
            // 0 turns the check off.
            [JsonProperty("Repeat kill window (seconds, 0 = off)")]
            public int RepeatKillWindowSeconds = 60;

            [JsonProperty("Top list size")]
            public int TopSize = 5;

            [JsonProperty("Autosave interval (minutes)")]
            public int AutosaveMinutes = 10;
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
            if (config.RepeatKillWindowSeconds < 0) config.RepeatKillWindowSeconds = 0;
            if (config.TopSize < 1) config.TopSize = 1;
            if (config.TopSize > 20) config.TopSize = 20;
            if (config.AutosaveMinutes < 1) config.AutosaveMinutes = 1;
            SaveConfig();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        #endregion

        #region Data

        private class KdRecord
        {
            public string Name = "";
            public int Kills;
            public int Deaths;
            public int Streak;       // kills since the last death
            public int BestStreak;
        }

        private class StoredData
        {
            public Dictionary<string, KdRecord> Players = new Dictionary<string, KdRecord>();
        }

        private void LoadData()
        {
            try
            {
                data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
                if (data == null || data.Players == null) data = new StoredData();
            }
            catch (Exception ex)
            {
                PrintError("Data file could not be read: " + ex.GetType().Name + ". Counting continues in memory and the file will NOT be overwritten.");
                data = new StoredData();
                dataSafeToSave = false;
            }
        }

        private void SaveData()
        {
            if (data == null || !dataSafeToSave || !dirty) return;
            Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
            dirty = false;
        }

        private static long Now()
        {
            return DateTimeOffset.UtcNow.ToUnixTimeSeconds();
        }

        private KdRecord GetRecord(BasePlayer player)
        {
            KdRecord record;
            if (!data.Players.TryGetValue(player.UserIDString, out record))
            {
                record = new KdRecord();
                data.Players[player.UserIDString] = record;
            }
            record.Name = player.displayName ?? record.Name;
            return record;
        }

        #endregion

        #region Localization

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to use this command.",
                ["Own"] = "Kills: {0}  Deaths: {1}  K/D: {2}  Streak: {3}  Best streak: {4}",
                ["NoRecord"] = "No kills or deaths recorded yet.",
                ["TopHeader"] = "Most kills:",
                ["TopLine"] = "{0}. {1} - {2} kills, {3} deaths",
                ["ResetUsage"] = "Usage: /kdreset <SteamID>",
                ["ResetDone"] = "Record for {0} was removed."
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
            lastPairKill.Clear();
            SaveData();
        }

        #endregion

        #region Hooks

        // Signature as documented for Oxide: object OnPlayerDeath(BasePlayer instance, HitInfo info)
        // Returning non-null would CANCEL the death, so this method always returns null.
        // Documented behaviour: the hook does not fire when the player is wounded instead of dying, and it
        // may run before or after other plugins that cancel it (order not known), so a death that another
        // plugin cancels can still be counted here.
        private object OnPlayerDeath(BasePlayer victim, HitInfo info)
        {
            if (data == null || victim == null) return null;

            // 1. NPC-style players are not tracked at all.
            if (!IsHumanPlayer(victim)) return null;

            BasePlayer killer = GetKillerPlayer(info);   // may be null, may be the victim, may be an NPC
            long now = Now();

            // 2. Suicide: killer is the victim. Never a kill; death only if the setting says so.
            if (killer != null && killer.userID == victim.userID)
            {
                if (config.CountSuicides) AddDeath(victim);
                return null;
            }

            // 3. No human killer (null, NPC, animal, fall, cold...): death only if enabled.
            if (killer == null || !IsHumanPlayer(killer))
            {
                if (config.CountEnvironmentDeaths) AddDeath(victim);
                return null;
            }

            // 4. Two different human players. The victim always gets a death.
            AddDeath(victim);

            // 5. Anti-farming window: skip the kill if the same pair repeated it too quickly.
            string pairKey = killer.UserIDString + ":" + victim.UserIDString;
            long lastTime;
            if (config.RepeatKillWindowSeconds > 0 &&
                lastPairKill.TryGetValue(pairKey, out lastTime) &&
                now - lastTime < config.RepeatKillWindowSeconds)
            {
                return null;
            }
            if (lastPairKill.Count > 2000) lastPairKill.Clear(); // keep the memory bounded
            lastPairKill[pairKey] = now;

            KdRecord record = GetRecord(killer);
            record.Kills++;
            record.Streak++;
            if (record.Streak > record.BestStreak) record.BestStreak = record.Streak;
            dirty = true;
            return null;
        }

        private void AddDeath(BasePlayer victim)
        {
            KdRecord record = GetRecord(victim);
            record.Deaths++;
            record.Streak = 0;
            dirty = true;
        }

        #endregion

        #region Commands

        [ChatCommand("kd")]
        private void CmdKd(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                Reply(player, "NoPermission");
                return;
            }
            KdRecord record;
            if (data == null || !data.Players.TryGetValue(player.UserIDString, out record))
            {
                Reply(player, "NoRecord");
                return;
            }
            Reply(player, "Own", record.Kills, record.Deaths, Ratio(record), record.Streak, record.BestStreak);
        }

        [ChatCommand("kdtop")]
        private void CmdKdTop(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                Reply(player, "NoPermission");
                return;
            }
            if (data == null || data.Players.Count == 0)
            {
                Reply(player, "NoRecord");
                return;
            }

            List<KdRecord> list = new List<KdRecord>(data.Players.Values);
            list.Sort((a, b) => b.Kills.CompareTo(a.Kills));
            Reply(player, "TopHeader");
            int shown = Math.Min(config.TopSize, list.Count);
            for (int i = 0; i < shown; i++)
            {
                string name = string.IsNullOrEmpty(list[i].Name) ? "Player " + (i + 1) : list[i].Name;
                Reply(player, "TopLine", i + 1, name, list[i].Kills, list[i].Deaths);
            }
        }

        [ChatCommand("kdreset")]
        private void CmdKdReset(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                Reply(player, "NoPermission");
                return;
            }
            ulong parsed;
            if (args.Length != 1 || args[0].Length != 17 || !ulong.TryParse(args[0], out parsed))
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

        // Kills divided by deaths. With no deaths the ratio is simply the kill count.
        private static string Ratio(KdRecord record)
        {
            double value = record.Deaths == 0 ? record.Kills : (double)record.Kills / record.Deaths;
            return value.ToString("0.00", CultureInfo.InvariantCulture);
        }

        #endregion

        #region Game-member isolation (everything below needs checking in your IDE)

        // UNVERIFIED: HitInfo.InitiatorPlayer. HitInfo is named in the Oxide hook documentation, but its members are not
        // listed there. InitiatorPlayer is assumed to return the BasePlayer that dealt the damage, or null
        // when the damage came from something else. Confirm the name and what it returns for sleepers,
        // traps, explosives, helicopters and NPCs. If your server wants to credit a trap owner or a thrown
        // explosive's owner, this is the one method to change.
        private BasePlayer GetKillerPlayer(HitInfo info)
        {
            if (info == null) return null;
            return info.InitiatorPlayer;
        }

        // UNVERIFIED: how to tell a human from an NPC-style BasePlayer. The sources used for this project confirm BasePlayer.userID
        // (ulong) but not an NPC flag. This method assumes human SteamID64 values are at or above
        // 76561197960265728 and that NPC-style players carry smaller ids. Confirm in your IDE; a member such
        // as an "is NPC" property, if your game build has one, is a clearer test.
        private const ulong FirstSteamId64 = 76561197960265728UL;

        private bool IsHumanPlayer(BasePlayer player)
        {
            return player != null && player.userID >= FirstSteamId64;
        }

        #endregion
    }
}
```

### KillDeathTracker.data.example.json

```json
{
  "Players": {
    "76561198000000001": {
      "Name": "ExamplePlayer",
      "Kills": 12,
      "Deaths": 7,
      "Streak": 2,
      "BestStreak": 5
    }
  }
}
```

Repository folder: [academy/projects/P15-KillDeathTracker](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P15-KillDeathTracker)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
