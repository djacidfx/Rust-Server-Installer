// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// PluginBridge - Rust Plugin Academy project P29, file 2 of 2 (advanced).
// Consumes the public API of PointsProvider.cs without requiring it: if the provider is missing,
// unloaded or reloading, this plugin keeps running and simply skips the points features.
// Features: a periodic playtime award, /mypoints, and /perk which spends points.
//
// Soft dependency on purpose. For a hard dependency you would add the comment line
//   // Requires: PointsProvider
// at the top of the file (Oxide); Carbon parsing of that comment is not verified.
//
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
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
            config.PointsPerAward = Mathf.Clamp(config.PointsPerAward, 1, 1000);
            config.MinutesBetweenAwards = Mathf.Clamp(config.MinutesBetweenAwards, 1f, 1440f);
            config.PerkCost = Mathf.Clamp(config.PerkCost, 1, 1000);
            if (readable) SaveConfig(); // never overwrite a file we could not read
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
            CheckProvider(false);
            awardTimer = timer.Every(config.MinutesBetweenAwards * 60f, AwardPlaytime);
        }

        private void Unload()
        {
            if (awardTimer != null) timer.Destroy(ref awardTimer);
        }

        // UNVERIFIED: Oxide's own plugin class subscribes to OnPluginLoaded/OnPluginUnloaded internally;
        // whether a plugin may declare them as hooks of its own is not confirmed.
        // Nothing here depends on them: ProviderReady() below re-checks the provider whenever it is needed.
        private void OnPluginLoaded(Plugin plugin)
        {
            if (plugin != null && plugin.Name == ProviderName) CheckProvider(false);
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
        // quiet = true is used by ProviderReady(), so a repeated silent re-check does not fill the console.
        private void CheckProvider(bool quiet)
        {
            bool wasUsable = providerUsable;
            providerUsable = false;
            if (PointsProvider == null)
            {
                if (!quiet) Puts("PointsProvider is not loaded: points features are paused.");
                return;
            }
            object version = PointsProvider.Call("ApiVersion");
            if (!(version is int) || (int)version != ExpectedApi)
            {
                if (!quiet) PrintWarning("PointsProvider has an unexpected API version: points features stay off.");
                return;
            }
            providerUsable = true;
            if (!wasUsable) Puts("PointsProvider found: points features are active.");
        }

        // The field is set to null by the framework when the provider unloads and filled again when it
        // loads, so the answer is worked out from the field itself rather than from a hook that may not fire.
        private bool ProviderReady()
        {
            if (PointsProvider == null)
            {
                providerUsable = false;
                return false;
            }
            if (!providerUsable) CheckProvider(true);
            return providerUsable;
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
