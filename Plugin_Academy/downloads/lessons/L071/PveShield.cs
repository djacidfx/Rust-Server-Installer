// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("PveShield", "WildCat Studio", "1.0.0")]
    [Description("Blocks player-versus-player damage with a switch, a bypass permission and a throttled notice.")]
    public class PveShield : RustPlugin
    {
        private const string PermAdmin = "pveshield.admin";
        private const string PermBypass = "pveshield.bypass";

        private PluginConfig _config;
        private bool _enabled;
        private readonly Dictionary<ulong, DateTime> _lastNotice = new Dictionary<ulong, DateTime>();

        private class PluginConfig
        {
            [JsonProperty("Block damage between players")]
            public bool Enabled = true;

            [JsonProperty("Tell the attacker why the hit did nothing")]
            public bool ShowNotice = true;

            [JsonProperty("Seconds between notices to the same attacker")]
            public int NoticeSeconds = 10;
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
            permission.RegisterPermission(PermAdmin, this);
            permission.RegisterPermission(PermBypass, this);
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

            if (_config.NoticeSeconds < 1)
            {
                _config.NoticeSeconds = 1;
            }

            _enabled = _config.Enabled;
        }

        private void Unload()
        {
            _lastNotice.Clear();
        }

        // Called for damage to a player. Non-null blocks it, null lets it through.
        private object OnEntityTakeDamage(BasePlayer victim, HitInfo info)
        {
            // Cheapest test first: is the rule even on?
            if (!_enabled)
            {
                return null;
            }

            if (victim == null || info == null)
            {
                return null;
            }

            BasePlayer attacker = info.InitiatorPlayer;

            // Not caused by a player (animals, falling, cold): never our business.
            if (attacker == null || attacker == victim)
            {
                return null;
            }

            // Only real, connected players count as PvP attackers.
            if (!attacker.IsConnected)
            {
                return null;
            }

            // The permission lookup happens only for hits we would block.
            if (permission.UserHasPermission(attacker.UserIDString, PermBypass))
            {
                return null;
            }

            Notify(attacker);
            return false;
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null)
            {
                _lastNotice.Remove(player.userID);
            }
        }

        [ChatCommand("pve")]
        private void CmdPve(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            _enabled = !_enabled;
            _config.Enabled = _enabled;
            SaveConfig();
            player.ChatMessage("PvE protection is now " + (_enabled ? "ON" : "OFF") + ".");
            Puts("PvE protection set to " + _enabled + " by " + player.displayName + ".");
        }

        private void Notify(BasePlayer attacker)
        {
            if (!_config.ShowNotice)
            {
                return;
            }

            DateTime last;
            DateTime now = DateTime.UtcNow;
            if (_lastNotice.TryGetValue(attacker.userID, out last) && (now - last).TotalSeconds < _config.NoticeSeconds)
            {
                return;
            }

            _lastNotice[attacker.userID] = now;
            attacker.ChatMessage("This server blocks damage between players.");
        }
    }
}
