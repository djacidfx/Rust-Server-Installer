// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core;
using UnityEngine;

namespace Oxide.Plugins
{
    // BuildingLimits by WildCat Studio (unofficial; not made by or endorsed by Facepunch).
    // Source-reviewed only: not compiled, not executed on a Rust server.
    //
    // This plugin counts how many pieces each player has PLACED (a placement quota), not how many
    // are still standing. It never reads who owns an existing entity, so it avoids game members
    // the sources used for this project do not confirm. The count resets on a new map save or by an admin command.
    [Info("BuildingLimits", "WildCat Studio", "1.0.0")]
    [Description("Limits how many things a player may place, with per-permission limits and clear messages.")]
    public class BuildingLimits : RustPlugin
    {
        private const string PermBypass = "buildinglimits.bypass";
        private const string PermAdmin = "buildinglimits.admin";
        private const string PermTier1 = "buildinglimits.tier1";
        private const string PermTier2 = "buildinglimits.tier2";
        private const string DataName = "BuildingLimits";

        private PluginConfig _config;
        private StoredData _data;
        private bool _dirty;
        private bool _dataSafeToSave = true; // false when the data file could not be read: never overwrite it
        private readonly Dictionary<ulong, DateTime> _lastNotice = new Dictionary<ulong, DateTime>();

        private class PluginConfig
        {
            // CUSTOMIZE: placements allowed for players with no tier permission.
            [JsonProperty("Default placement limit")]
            public int DefaultLimit = 200;

            // CUSTOMIZE: limit for holders of buildinglimits.tier1.
            [JsonProperty("Limit for buildinglimits.tier1")]
            public int Tier1Limit = 400;

            // CUSTOMIZE: limit for holders of buildinglimits.tier2.
            [JsonProperty("Limit for buildinglimits.tier2")]
            public int Tier2Limit = 800;

            // CUSTOMIZE: seconds between two "limit reached" messages to one player.
            [JsonProperty("Seconds between limit messages")]
            public int NoticeSeconds = 5;

            // CUSTOMIZE: reset every count when a new map save is created (wipe).
            [JsonProperty("Reset counts on wipe")]
            public bool ResetOnWipe = true;
        }

        private class StoredData
        {
            // Key: player id as text. Value: pieces placed.
            public Dictionary<string, int> Counts = new Dictionary<string, int>();
        }

        // ---------------------------------------------------------------- lifecycle

        protected override void LoadDefaultConfig()
        {
            _config = new PluginConfig();
        }

        protected override void SaveConfig()
        {
            if (_config != null) { Config.WriteObject(_config, true); }
        }

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["LimitReached"] = "You have reached your building limit of {0} placed pieces.",
                ["Count"] = "You have placed {0} of {1} pieces.",
                ["CountUnlimited"] = "You have placed {0} pieces. You have no limit.",
                ["NoPermission"] = "You do not have permission to use this command.",
                ["ResetUsage"] = "Usage: /buildlimit_reset <name or id>",
                ["NotFound"] = "No player matches '{0}'.",
                ["Ambiguous"] = "More than one player matches '{0}': {1}. Type more of the name.",
                ["ResetDone"] = "Reset the placement count of {0}."
            }, this, "en");
        }

        private void Init()
        {
            permission.RegisterPermission(PermBypass, this);
            permission.RegisterPermission(PermAdmin, this);
            permission.RegisterPermission(PermTier1, this);
            permission.RegisterPermission(PermTier2, this);
        }

        private void Loaded()
        {
            try
            {
                _config = Config.ReadObject<PluginConfig>();
                if (_config == null) { throw new InvalidOperationException("The configuration file was empty."); }
            }
            catch (Exception ex)
            {
                PrintWarning("Could not read the configuration, using defaults: " + ex.GetType().Name);
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                LoadDefaultConfig();
                SaveConfig();
            }

            _config.DefaultLimit = Clamp(_config.DefaultLimit, 1, 100000);
            _config.Tier1Limit = Clamp(_config.Tier1Limit, 1, 100000);
            _config.Tier2Limit = Clamp(_config.Tier2Limit, 1, 100000);
            _config.NoticeSeconds = Clamp(_config.NoticeSeconds, 1, 600);

            try
            {
                _data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            }
            catch (Exception ex)
            {
                PrintError("Could not read the data file. Counts are kept in memory only and the file will NOT be overwritten: " + ex.GetType().Name);
                _data = null;
                _dataSafeToSave = false;
            }

            if (_data == null || _data.Counts == null) { _data = new StoredData(); }
        }

        private void Unload()
        {
            SaveData();
            _lastNotice.Clear();
        }

        private void OnServerSave()
        {
            SaveData();
        }

        // Hook as documented for Oxide: fires when a new save file is created (a wipe or new map).
        // UNVERIFIED: exactly when it fires relative to plugin load at boot. The admin reset
        // command exists in case counts are not cleared when you expect.
        private void OnNewSave(string strFilename)
        {
            if (_config != null && _config.ResetOnWipe && _data != null)
            {
                _data.Counts.Clear();
                _dirty = true;
                SaveData();
            }
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null) { _lastNotice.Remove(player.userID); }
        }

        // ---------------------------------------------------------------- hooks

        // Signature as documented for Oxide: object CanBuild(Planner, Construction, Construction.Target).
        // ANY non-null return cancels placement, silently, with no client message. So we message
        // the player ourselves and return false. Return null to leave the decision alone.
        private object CanBuild(Planner planner, Construction construction, Construction.Target target)
        {
            BasePlayer player = GetPlanner(planner);
            if (player == null || permission.UserHasPermission(player.UserIDString, PermBypass)) { return null; }

            int limit = LimitFor(player);
            if (GetCount(player.UserIDString) < limit) { return null; }

            Notify(player, "LimitReached", limit);
            return false;
        }

        // Signature as documented for Oxide: void OnEntityBuilt(Planner, GameObject). Runs after placement.
        private void OnEntityBuilt(Planner planner, GameObject gameObject)
        {
            BasePlayer player = GetPlanner(planner);
            if (player == null) { return; }

            string id = player.UserIDString;
            _data.Counts[id] = GetCount(id) + 1;
            _dirty = true;
        }

        // ---------------------------------------------------------------- commands

        [ChatCommand("buildcount")]
        private void CmdCount(BasePlayer player, string command, string[] args)
        {
            if (player == null) { return; }

            string id = player.UserIDString;
            if (permission.UserHasPermission(id, PermBypass))
            {
                player.ChatMessage(Msg("CountUnlimited", id, GetCount(id)));
                return;
            }

            player.ChatMessage(Msg("Count", id, GetCount(id), LimitFor(player)));
        }

        [ChatCommand("buildlimit_reset")]
        private void CmdReset(BasePlayer player, string command, string[] args)
        {
            if (player == null) { return; }

            string id = player.UserIDString;
            if (!permission.UserHasPermission(id, PermAdmin)) { player.ChatMessage(Msg("NoPermission", id)); return; }

            if (args == null || args.Length != 1 || args[0].Length > 64)
            {
                player.ChatMessage(Msg("ResetUsage", id));
                return;
            }

            string query = args[0].Trim();
            string targetId = null;
            string targetName = null;

            // Exact id that already has a count (works for offline players).
            if (_data.Counts.ContainsKey(query))
            {
                targetId = query;
                targetName = query;
            }
            else
            {
                List<BasePlayer> matches = FindOnline(query);
                if (matches.Count == 0) { player.ChatMessage(Msg("NotFound", id, query)); return; }

                if (matches.Count > 1)
                {
                    List<string> names = new List<string>();
                    for (int i = 0; i < matches.Count && i < 5; i++)
                    {
                        names.Add(matches[i].displayName);
                    }

                    player.ChatMessage(Msg("Ambiguous", id, query, string.Join(", ", names.ToArray())));
                    return;
                }

                targetId = matches[0].UserIDString;
                targetName = matches[0].displayName;
            }

            _data.Counts.Remove(targetId);
            _dirty = true;
            SaveData();
            player.ChatMessage(Msg("ResetDone", id, targetName));
        }

        // ---------------------------------------------------------------- helpers

        // The highest limit among the tiers the player holds, or the default.
        private int LimitFor(BasePlayer player)
        {
            int limit = _config.DefaultLimit;
            string id = player.UserIDString;
            if (permission.UserHasPermission(id, PermTier1)) { limit = Math.Max(limit, _config.Tier1Limit); }

            if (permission.UserHasPermission(id, PermTier2)) { limit = Math.Max(limit, _config.Tier2Limit); }

            return limit;
        }

        private int GetCount(string id)
        {
            int count;
            return _data.Counts.TryGetValue(id, out count) ? count : 0;
        }

        private void Notify(BasePlayer player, string key, object detail)
        {
            DateTime now = DateTime.UtcNow;
            DateTime last;
            if (_lastNotice.TryGetValue(player.userID, out last) && (now - last).TotalSeconds < _config.NoticeSeconds)
            {
                return;
            }

            _lastNotice[player.userID] = now;
            player.ChatMessage(Msg(key, player.UserIDString, detail));
        }

        // Exact name first, then a "contains" match. Never guesses between several players.
        private static List<BasePlayer> FindOnline(string query)
        {
            List<BasePlayer> exact = new List<BasePlayer>();
            List<BasePlayer> partial = new List<BasePlayer>();
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate == null || string.IsNullOrEmpty(candidate.displayName)) { continue; }

                if (candidate.UserIDString == query || string.Equals(candidate.displayName, query, StringComparison.OrdinalIgnoreCase))
                {
                    exact.Add(candidate);
                }
                else if (candidate.displayName.IndexOf(query, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    partial.Add(candidate);
                }
            }

            return exact.Count > 0 ? exact : partial;
        }

        // UNVERIFIED: Planner.GetOwnerPlayer() is the usual way to find who is placing, but the
        // sources used for this project do not confirm it. Confirm in your IDE (F12 on Planner). Returning null makes
        // both hooks do nothing, which is the safe failure.
        private static BasePlayer GetPlanner(Planner planner)
        {
            return planner != null ? planner.GetOwnerPlayer() : null;
        }

        private void SaveData()
        {
            if (!_dirty || _data == null || !_dataSafeToSave) { return; }

            Interface.Oxide.DataFileSystem.WriteObject(DataName, _data);
            _dirty = false;
        }

        private static int Clamp(int value, int min, int max)
        {
            return Math.Max(min, Math.Min(max, value));
        }

        private string Msg(string key, string userId, params object[] args)
        {
            string text = lang.GetMessage(key, this, userId);
            return args.Length == 0 ? text : string.Format(text, args);
        }
    }
}
