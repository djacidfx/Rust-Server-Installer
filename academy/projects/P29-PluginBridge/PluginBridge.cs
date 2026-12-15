// PluginBridge - Rust Plugin Academy project P29, file 2 of 2 (advanced).
// Consumes the public API of PointsProvider.cs without requiring it: if the provider is missing,
// unloaded or reloading, this plugin keeps running and simply skips the points features.
// Features: a periodic playtime award, /mypoints, and /perk which spends points.
//
// Soft dependency on purpose. For a hard dependency you would add the comment line
//   // Requires: PointsProvider
// at the top of the file (Oxide); Carbon parsing of that comment is not verified.
//
// Framework: Oxide/uMod RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an unofficial community project and is not affiliated with Facepunch Studios.

using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core.Plugins;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("Plugin Bridge", "WildCat Studio", "1.0.0")]
    [Description("Uses the PointsProvider API safely: null checks, version check, load and unload handling.")]
    public class PluginBridge : RustPlugin
    {
        private const string PermUse = "pluginbridge.use";
        private const string ProviderName = "PointsProvider";
        private const int ExpectedApi = 1;

        // The field name must match the plugin name. Oxide fills it when that plugin is loaded and
        // sets it back to null when it is unloaded, so it can be null at any moment.
        [PluginReference] private Plugin PointsProvider;

        private Configuration config;
        private Timer awardTimer;
        private bool providerUsable;

        #region Configuration
        private class Configuration
        {
            // CUSTOMIZE: points given to every connected player each award.
            [JsonProperty("Points per award")]
            public int PointsPerAward = 5;

            // CUSTOMIZE: minutes between awards.
            [JsonProperty("Minutes between awards")]
            public float MinutesBetweenAwards = 10f;

            // CUSTOMIZE: price of the /perk command.
            [JsonProperty("Perk cost")]
            public int PerkCost = 10;

            // CUSTOMIZE: the perk is only a chat message here; replace it with something real.
            [JsonProperty("Perk message")]
            public string PerkMessage = "Thank you for playing! Your perk is active.";
        }

        protected override void LoadDefaultConfig() => config = new Configuration();

        private void LoadConfiguration()
        {
            try { config = Config.ReadObject<Configuration>(); }
            catch (Exception ex) { PrintWarning($"Configuration unreadable, using defaults: {ex.Message}"); }
            if (config == null) config = new Configuration();
            config.PointsPerAward = Mathf.Clamp(config.PointsPerAward, 1, 1000);
            config.MinutesBetweenAwards = Mathf.Clamp(config.MinutesBetweenAwards, 1f, 1440f);
            config.PerkCost = Mathf.Clamp(config.PerkCost, 1, 1000);
            SaveConfig();
        }

        protected override void SaveConfig() => Config.WriteObject(config, true);
        #endregion

        #region Lifecycle
        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
        }

        private void Loaded()
        {
            LoadConfiguration();
        }

        // References are filled in by now, so this is the first safe place to look at the provider.
        private void OnServerInitialized(bool initial)
        {
            CheckProvider();
            awardTimer = timer.Every(config.MinutesBetweenAwards * 60f, AwardPlaytime);
        }

        private void Unload()
        {
            if (awardTimer != null) timer.Destroy(ref awardTimer);
        }

        // UNVERIFIED: Oxide's own plugin class subscribes to OnPluginLoaded/OnPluginUnloaded internally
        // (F-advanced-apis R-F-64); whether a plugin may declare them as public hooks is not confirmed.
        // Nothing here depends on them: every use of the provider also checks for null.
        private void OnPluginLoaded(Plugin plugin)
        {
            if (plugin != null && plugin.Name == ProviderName) CheckProvider();
        }

        private void OnPluginUnloaded(Plugin plugin)
        {
            if (plugin != null && plugin.Name == ProviderName)
            {
                providerUsable = false;
                Puts("PointsProvider unloaded: points features are paused.");
            }
        }
        #endregion

        #region Talking to the provider
        // Confirms the provider exists and speaks the API version we were written for.
        private void CheckProvider()
        {
            providerUsable = false;
            if (PointsProvider == null) { Puts("PointsProvider is not loaded: points features are paused."); return; }
            object version = PointsProvider.Call("ApiVersion");
            if (!(version is int) || (int)version != ExpectedApi)
            {
                PrintWarning("PointsProvider has an unexpected API version: points features stay off.");
                return;
            }
            providerUsable = true;
            Puts("PointsProvider found: points features are active.");
        }

        private bool ProviderReady()
        {
            return providerUsable && PointsProvider != null;
        }

        // Returns -1 when the answer is unavailable, so callers never mistake "unknown" for zero.
        private int GetPoints(string playerId)
        {
            if (!ProviderReady()) return -1;
            object result = PointsProvider.Call("GetPoints", playerId);
            return result is int ? (int)result : -1;
        }

        private bool AddPoints(string playerId, int amount)
        {
            if (!ProviderReady()) return false;
            object result = PointsProvider.Call("AddPoints", playerId, amount);
            return result is bool && (bool)result;
        }

        private bool TakePoints(string playerId, int amount)
        {
            if (!ProviderReady()) return false;
            object result = PointsProvider.Call("TakePoints", playerId, amount);
            return result is bool && (bool)result;
        }
        #endregion

        #region Features
        private void AwardPlaytime()
        {
            if (!ProviderReady()) return;
            foreach (BasePlayer player in BasePlayer.activePlayerList)
            {
                if (player == null || !player.IsConnected) continue;
                if (AddPoints(player.UserIDString, config.PointsPerAward))
                    player.ChatMessage($"You earned {config.PointsPerAward} points for playing.");
            }
        }

        [ChatCommand("mypoints")]
        private void CmdMyPoints(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse)) { player.ChatMessage("You do not have permission to do that."); return; }
            int points = GetPoints(player.UserIDString);
            player.ChatMessage(points < 0 ? "The points system is not available right now." : $"You have {points} points.");
        }

        [ChatCommand("perk")]
        private void CmdPerk(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse)) { player.ChatMessage("You do not have permission to do that."); return; }
            if (!ProviderReady()) { player.ChatMessage("The points system is not available right now."); return; }
            // Take first, give second: if taking fails the player gets nothing and loses nothing.
            if (!TakePoints(player.UserIDString, config.PerkCost))
            {
                player.ChatMessage($"You need {config.PerkCost} points for the perk.");
                return;
            }
            player.ChatMessage(config.PerkMessage);
        }
        #endregion
    }
}
