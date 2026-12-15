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
