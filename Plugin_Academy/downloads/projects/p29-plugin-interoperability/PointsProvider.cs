// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// PointsProvider - Rust Plugin Academy project P29, file 1 of 2 (advanced).
// A tiny points ledger that other plugins can use through a public API. Its partner file,
// PluginBridge.cs, consumes the API. Each file is a complete plugin with its own class; save
// both in the plugins folder, with the file name equal to the class name.
//
// Public API (called by other plugins with plugin.Call("Name", arguments)):
//   int  ApiVersion()                            returns 1
//   int  GetPoints(string playerId)              balance, 0 when unknown, -1 for an invalid id
//   bool AddPoints(string playerId, int amount)  false when invalid or it would pass the cap
//   bool TakePoints(string playerId, int amount) false when invalid or the balance is too low
//
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an unofficial community project and is not affiliated with Facepunch Studios.

using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("Points Provider", "WildCat Studio", "1.0.0")]
    [Description("A small points ledger with a public API for other plugins.")]
    public class PointsProvider : RustPlugin
    {
        private const string PermAdmin = "pointsprovider.admin";
        private const int Api = 1;

        private Configuration config;
        private StoredData data;
        private bool dirty;
        private bool dataReadable = true; // false when the data file could not be read: then nothing is written
        private Timer flushTimer;

        #region Configuration
        private class Configuration
        {
            // CUSTOMIZE: largest balance one player may hold.
            [JsonProperty("Maximum balance")]
            public int MaxBalance = 100000;

            // CUSTOMIZE: largest amount one single API call may add or take.
            [JsonProperty("Maximum amount per call")]
            public int MaxPerCall = 1000;

            [JsonProperty("Seconds between saves when something changed")]
            public float SaveSeconds = 60f;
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
            config.MaxBalance = Mathf.Clamp(config.MaxBalance, 1, 100000000);
            config.MaxPerCall = Mathf.Clamp(config.MaxPerCall, 1, config.MaxBalance);
            config.SaveSeconds = Mathf.Clamp(config.SaveSeconds, 10f, 3600f);
            if (readable) SaveConfig(); // never overwrite a file we could not read
        }

        protected override void SaveConfig() => Config.WriteObject(config, true);
        #endregion

        #region Data
        private class StoredData
        {
            // Key: Steam id as text. Value: points.
            public Dictionary<string, int> Balances = new Dictionary<string, int>();
        }

        private void LoadData()
        {
            try { data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>("PointsProvider"); }
            catch (Exception ex)
            {
                dataReadable = false;
                data = null;
                PrintError($"Data file unreadable. Changes are refused and the file is left untouched; fix or move it, then reload: {ex.GetType().Name}");
            }
            if (data == null || data.Balances == null) data = new StoredData();
        }

        private void SaveData()
        {
            if (!dataReadable) return; // never replace a damaged file with an empty one
            Interface.Oxide.DataFileSystem.WriteObject("PointsProvider", data);
            dirty = false;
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
            // Save only when something changed, and not more often than the configured delay.
            flushTimer = timer.Every(config.SaveSeconds, () => { if (dirty) SaveData(); });
        }

        private void Unload()
        {
            if (flushTimer != null) timer.Destroy(ref flushTimer);
            if (data != null) SaveData();
        }
        #endregion

        #region Public API (other plugins call these through plugin.Call)
        // Increase this number when a method signature changes in a way that would break callers.
        public int ApiVersion() => Api;

        public int GetPoints(string playerId)
        {
            if (data == null || !ValidId(playerId)) return -1; // data is null if called before this plugin finished loading
            int balance;
            return data.Balances.TryGetValue(playerId, out balance) ? balance : 0;
        }

        public bool AddPoints(string playerId, int amount)
        {
            if (data == null || config == null || !dataReadable) return false;
            if (!ValidId(playerId) || amount < 1 || amount > config.MaxPerCall) return false;
            int balance = GetPoints(playerId);
            if ((long)balance + amount > config.MaxBalance) return false;
            data.Balances[playerId] = balance + amount;
            dirty = true;
            return true;
        }

        public bool TakePoints(string playerId, int amount)
        {
            if (data == null || config == null || !dataReadable) return false;
            if (!ValidId(playerId) || amount < 1 || amount > config.MaxPerCall) return false;
            int balance = GetPoints(playerId);
            if (balance < amount) return false;
            data.Balances[playerId] = balance - amount;
            dirty = true;
            return true;
        }

        // Steam ids are 17 digits. Other callers may pass anything, so check before using it as a key.
        private static bool ValidId(string playerId)
        {
            if (string.IsNullOrEmpty(playerId) || playerId.Length != 17) return false;
            foreach (char ch in playerId)
                if (ch < '0' || ch > '9') return false;
            return true;
        }
        #endregion

        #region Commands
        [ChatCommand("points")]
        private void CmdPoints(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage($"You have {GetPoints(player.UserIDString)} points.");
        }

        // Server console or an admin: pointsprovider_give <steamid> <amount>
        [ConsoleCommand("pointsprovider_give")]
        private void CcGive(ConsoleSystem.Arg arg)
        {
            // UNVERIFIED: arg.Player() is expected to be null for the server console, and arg.Args holds the words after the command.
            // Neither is confirmed by the Oxide or Carbon documentation.
            BasePlayer caller = arg.Player();
            if (caller == null)
            {
                // An unidentified caller (server console, RCON or anything unexpected) is never trusted.
                arg.ReplyWith("This command needs an identified caller.");
                return;
            }

            if (!permission.UserHasPermission(caller.UserIDString, PermAdmin))
            {
                caller.ChatMessage("You do not have permission to do that.");
                return;
            }
            string[] args = arg.Args;
            int amount;
            if (args == null || args.Length < 2 || !int.TryParse(args[1], out amount))
            {
                arg.ReplyWith("Usage: pointsprovider_give <steamid> <amount>");
                return;
            }
            arg.ReplyWith(AddPoints(args[0], amount) ? "Points added." : "Nothing changed: check the id and the amount.");
        }
        #endregion
    }
}
