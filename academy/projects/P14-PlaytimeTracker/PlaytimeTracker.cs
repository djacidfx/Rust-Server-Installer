// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// PlaytimeTracker - P14 of the Rust Plugin Academy (WildCat Studio, unofficial).
// Framework: Oxide RustPlugin. Carbon runs Oxide-style plugins; this project has not verified that.
// Status: source-reviewed only. Not compiled, not executed on a Rust server, not runtime-qualified.
//
// What it does: adds up how long each player has been connected. Each record holds a running total in
// seconds plus a "checkpoint": the moment up to which time has already been added. Whenever the plugin
// needs the current total it adds (now - checkpoint) and moves the checkpoint forward. Doing this on
// disconnect, on every server save, on a timer and in Unload means a crash loses at most one interval.

using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("PlaytimeTracker", "WildCat Studio", "1.0.0")]
    [Description("Accumulates player playtime using connect and disconnect times and periodic checkpoints.")]
    public class PlaytimeTracker : RustPlugin
    {
        #region Constants and fields

        private const string PermUse = "playtimetracker.use";
        private const string PermAdmin = "playtimetracker.admin";
        private const string DataName = "PlaytimeTracker";

        private Configuration config;
        private StoredData data;
        private bool dataSafeToSave = true;
        private bool dirty;
        private Timer checkpointTimer;

        #endregion

        #region Configuration

        private class Configuration
        {
            // CUSTOMIZE: how often online players' time is added up and the file is written (seconds).
            // A shorter interval loses less time after a crash but writes more often.
            [JsonProperty("Checkpoint interval (seconds)")]
            public int CheckpointSeconds = 300;

            // CUSTOMIZE: how many names /playtimetop shows.
            [JsonProperty("Top list size")]
            public int TopSize = 5;

            // CUSTOMIZE: set to false to keep display names out of the data file.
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
            if (config.CheckpointSeconds < 30) config.CheckpointSeconds = 30;
            if (config.TopSize < 1) config.TopSize = 1;
            if (config.TopSize > 20) config.TopSize = 20;
            SaveConfig();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        #endregion

        #region Data

        private class PlaytimeRecord
        {
            public string Name = "";
            public long TotalSeconds;
            public long Checkpoint;   // Unix seconds; 0 means the player is not being timed
            public long LastSeen;
        }

        private class StoredData
        {
            public Dictionary<string, PlaytimeRecord> Players = new Dictionary<string, PlaytimeRecord>();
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
                PrintError("Data file could not be read: " + ex.GetType().Name + ". Playtime is kept in memory only and the file will NOT be overwritten.");
                data = new StoredData();
                dataSafeToSave = false;
            }

            // After a crash a record can still carry a checkpoint from the last session. Clear them:
            // players who are online right now get a fresh checkpoint in StartTimingOnlinePlayers.
            foreach (PlaytimeRecord record in data.Players.Values) record.Checkpoint = 0;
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

        // Adds the time since the checkpoint to the total and moves the checkpoint to now.
        // A negative gap (server clock moved backwards) adds nothing.
        private void Flush(PlaytimeRecord record, long now)
        {
            if (record.Checkpoint <= 0) return; // not being timed: nothing to add
            if (now > record.Checkpoint) record.TotalSeconds += now - record.Checkpoint;
            record.Checkpoint = now;
            record.LastSeen = now;
            dirty = true;
        }

        // Starts (or restarts) timing for a connected player.
        private void StartTiming(BasePlayer player)
        {
            if (player == null || data == null) return;
            long now = Now();
            PlaytimeRecord record;
            if (!data.Players.TryGetValue(player.UserIDString, out record))
            {
                record = new PlaytimeRecord();
                data.Players[player.UserIDString] = record;
            }
            if (config.StoreNames) record.Name = player.displayName ?? "";
            record.Checkpoint = now;
            record.LastSeen = now;
            dirty = true;
        }

        // Adds the time of every player currently being timed. Does not stop timing.
        private void FlushAll()
        {
            if (data == null) return;
            long now = Now();
            foreach (PlaytimeRecord record in data.Players.Values) Flush(record, now);
        }

        #endregion

        #region Localization

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to use this command.",
                ["Own"] = "Your playtime on this server: {0}",
                ["Other"] = "Playtime of {0}: {1}",
                ["NoRecord"] = "No playtime recorded.",
                ["TopHeader"] = "Most playtime:",
                ["TopLine"] = "{0}. {1} - {2}",
                ["BadId"] = "Usage: /playtime [SteamID]. A SteamID is 17 digits."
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
            // Plugin loaded after players joined (reload or late start): time them from now.
            foreach (BasePlayer player in BasePlayer.activePlayerList) StartTiming(player);

            checkpointTimer = timer.Every(config.CheckpointSeconds, () =>
            {
                FlushAll();
                SaveData();
            });
        }

        private void OnServerSave()
        {
            FlushAll();
            SaveData();
        }

        private void Unload()
        {
            if (checkpointTimer != null) checkpointTimer.Destroy();
            if (data == null) return;
            FlushAll();
            // Stop timing so a stale checkpoint is not saved as "still online".
            foreach (PlaytimeRecord record in data.Players.Values) record.Checkpoint = 0;
            dirty = true;
            SaveData();
        }

        #endregion

        #region Hooks

        // Signature as documented for Oxide: void OnPlayerConnected(BasePlayer player)
        private void OnPlayerConnected(BasePlayer player)
        {
            StartTiming(player);
        }

        // Signature as documented for Oxide: void OnPlayerDisconnected(BasePlayer basePlayer, string strReason)
        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null || data == null) return;
            PlaytimeRecord record;
            if (!data.Players.TryGetValue(player.UserIDString, out record)) return;
            Flush(record, Now());
            record.Checkpoint = 0; // not online any more
            dirty = true;
        }

        #endregion

        #region Commands

        [ChatCommand("playtime")]
        private void CmdPlaytime(BasePlayer player, string command, string[] args)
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
                if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
                {
                    Reply(player, "NoPermission");
                    return;
                }
                ulong parsed;
                if (args[0].Length != 17 || !ulong.TryParse(args[0], out parsed))
                {
                    Reply(player, "BadId");
                    return;
                }
                targetId = args[0];
            }

            PlaytimeRecord record;
            if (data == null || !data.Players.TryGetValue(targetId, out record))
            {
                Reply(player, "NoRecord");
                return;
            }

            Flush(record, Now()); // include the current session before showing the number
            string text = FormatDuration(record.TotalSeconds);
            if (targetId == player.UserIDString) Reply(player, "Own", text);
            else Reply(player, "Other", string.IsNullOrEmpty(record.Name) ? targetId : record.Name, text);
        }

        [ChatCommand("playtimetop")]
        private void CmdPlaytimeTop(BasePlayer player, string command, string[] args)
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

            FlushAll();
            List<KeyValuePair<string, PlaytimeRecord>> list = new List<KeyValuePair<string, PlaytimeRecord>>(data.Players);
            list.Sort((a, b) => b.Value.TotalSeconds.CompareTo(a.Value.TotalSeconds));

            Reply(player, "TopHeader");
            int shown = Math.Min(config.TopSize, list.Count);
            for (int i = 0; i < shown; i++)
            {
                string name = string.IsNullOrEmpty(list[i].Value.Name) ? "Player " + (i + 1) : list[i].Value.Name;
                Reply(player, "TopLine", i + 1, name, FormatDuration(list[i].Value.TotalSeconds));
            }
        }

        #endregion

        #region Helpers

        private static string FormatDuration(long seconds)
        {
            if (seconds < 0) seconds = 0;
            long days = seconds / 86400;
            long hours = (seconds % 86400) / 3600;
            long minutes = (seconds % 3600) / 60;
            if (days > 0) return days + "d " + hours + "h " + minutes + "m";
            if (hours > 0) return hours + "h " + minutes + "m";
            return minutes + "m";
        }

        #endregion
    }
}
