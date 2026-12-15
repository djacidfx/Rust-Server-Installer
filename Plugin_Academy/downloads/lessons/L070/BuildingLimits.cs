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
    [Info("BuildingLimits", "WildCat Studio", "1.0.0")]
    [Description("Limits how many things each player may place, with a permission bypass.")]
    public class BuildingLimits : RustPlugin
    {
        private const string PermBypass = "buildinglimits.bypass";
        private const string PermAdmin = "buildinglimits.admin";
        private const string DataName = "BuildingLimits";

        private PluginConfig _config;
        private StoredData _data;
        private bool _dirty;
        private readonly Dictionary<string, DateTime> _lastNotice = new Dictionary<string, DateTime>();

        private class PluginConfig
        {
            [JsonProperty("Maximum placements per player (0 means no limit)")]
            public int MaxPlacements = 200;

            [JsonProperty("Seconds between 'limit reached' messages to one player")]
            public int NoticeSeconds = 5;
        }

        private class StoredData
        {
            public Dictionary<string, int> Counts = new Dictionary<string, int>();
        }

        protected override void LoadDefaultConfig()
        {
            _config = new PluginConfig();
        }

        protected override void SaveConfig()
        {
            if (_config != null)
            {
                Config.WriteObject(_config, true);
            }
        }

        private void Init()
        {
            permission.RegisterPermission(PermBypass, this);
            permission.RegisterPermission(PermAdmin, this);
        }

        private void Loaded()
        {
            try
            {
                _config = Config.ReadObject<PluginConfig>();
                if (_config == null)
                {
                    throw new InvalidOperationException("The configuration file was empty.");
                }
            }
            catch (Exception ex)
            {
                PrintWarning("Could not read the configuration, using defaults: " + ex.GetType().Name);
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                LoadDefaultConfig();
                SaveConfig();
            }

            if (_config.MaxPlacements < 0)
            {
                _config.MaxPlacements = 0;
            }

            if (_config.NoticeSeconds < 1)
            {
                _config.NoticeSeconds = 1;
            }

            try
            {
                _data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            }
            catch (Exception ex)
            {
                PrintWarning("Could not read the data file, starting with empty counts: " + ex.GetType().Name);
                _data = null;
            }

            if (_data == null || _data.Counts == null)
            {
                _data = new StoredData();
            }
        }

        private void Unload()
        {
            SaveData();
        }

        private void OnServerSave()
        {
            SaveData();
        }

        // A new map means a new wipe, so start every count again.
        private void OnNewSave(string strFilename)
        {
            if (_data == null)
            {
                _data = new StoredData();
            }

            _data.Counts.Clear();
            _dirty = true;
            SaveData();
        }

        // Asked before placement. Any non-null return cancels it silently.
        private object CanBuild(Planner planner, Construction construction, Construction.Target target)
        {
            if (_config.MaxPlacements <= 0 || planner == null)
            {
                return null;
            }

            BasePlayer player = planner.GetOwnerPlayer();
            if (player == null)
            {
                return null;
            }

            if (GetCount(player.UserIDString) < _config.MaxPlacements)
            {
                return null;
            }

            if (permission.UserHasPermission(player.UserIDString, PermBypass))
            {
                return null;
            }

            Notify(player);
            return false;
        }

        // Notification after placement. Nothing is returned.
        private void OnEntityBuilt(Planner planner, GameObject gameObject)
        {
            if (planner == null || gameObject == null)
            {
                return;
            }

            BasePlayer player = planner.GetOwnerPlayer();
            if (player == null)
            {
                return;
            }

            BaseEntity entity = gameObject.ToBaseEntity();
            if (entity == null)
            {
                return;
            }

            string id = player.UserIDString;
            _data.Counts[id] = GetCount(id) + 1;
            _dirty = true;
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null)
            {
                _lastNotice.Remove(player.UserIDString);
            }
        }

        [ChatCommand("buildcount")]
        private void CmdBuildCount(BasePlayer player, string command, string[] args)
        {
            int used = GetCount(player.UserIDString);
            string limit = _config.MaxPlacements > 0 ? _config.MaxPlacements.ToString() : "no limit";
            player.ChatMessage("Placements used: " + used + " of " + limit + ".");
        }

        [ChatCommand("buildlimit_reset")]
        private void CmdReset(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            ulong parsed;
            if (args.Length != 1 || !ulong.TryParse(args[0], out parsed))
            {
                player.ChatMessage("Usage: /buildlimit_reset <steamid>");
                return;
            }

            string id = parsed.ToString();
            if (_data.Counts.Remove(id))
            {
                _dirty = true;
                SaveData();
                player.ChatMessage("Count cleared for " + id + ".");
            }
            else
            {
                player.ChatMessage("No count was stored for " + id + ".");
            }
        }

        private int GetCount(string id)
        {
            int value;
            return _data.Counts.TryGetValue(id, out value) ? value : 0;
        }

        private void Notify(BasePlayer player)
        {
            DateTime last;
            DateTime now = DateTime.UtcNow;
            if (_lastNotice.TryGetValue(player.UserIDString, out last) && (now - last).TotalSeconds < _config.NoticeSeconds)
            {
                return;
            }

            _lastNotice[player.UserIDString] = now;
            player.ChatMessage("You have reached the placement limit of " + _config.MaxPlacements + ".");
        }

        private void SaveData()
        {
            if (!_dirty || _data == null)
            {
                return;
            }

            Interface.Oxide.DataFileSystem.WriteObject(DataName, _data);
            _dirty = false;
        }
    }
}
