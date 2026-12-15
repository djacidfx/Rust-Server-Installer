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
