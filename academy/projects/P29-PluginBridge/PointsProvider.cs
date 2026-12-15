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
// Framework: Oxide/uMod RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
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
            try { config = Config.ReadObject<Configuration>(); }
            catch (Exception ex) { PrintWarning($"Configuration unreadable, using defaults: {ex.Message}"); }
            if (config == null) config = new Configuration();
            config.MaxBalance = Mathf.Clamp(config.MaxBalance, 1, 100000000);
            config.MaxPerCall = Mathf.Clamp(config.MaxPerCall, 1, config.MaxBalance);
            config.SaveSeconds = Mathf.Clamp(config.SaveSeconds, 10f, 3600f);
            SaveConfig();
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
            catch (Exception ex) { PrintWarning($"Data file unreadable, starting empty: {ex.Message}"); }
            if (data == null || data.Balances == null) data = new StoredData();
        }

        private void SaveData()
        {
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
            if (!ValidId(playerId)) return -1;
            int balance;
            return data.Balances.TryGetValue(playerId, out balance) ? balance : 0;
        }

        public bool AddPoints(string playerId, int amount)
        {
            if (!ValidId(playerId) || amount < 1 || amount > config.MaxPerCall) return false;
            int balance = GetPoints(playerId);
            if ((long)balance + amount > config.MaxBalance) return false;
            data.Balances[playerId] = balance + amount;
            dirty = true;
            return true;
        }

        public bool TakePoints(string playerId, int amount)
        {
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
            // UNVERIFIED: arg.Player() is null for the server console; arg.Args holds the words after the command.
            BasePlayer caller = arg.Player();
            if (caller != null && !permission.UserHasPermission(caller.UserIDString, PermAdmin))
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
