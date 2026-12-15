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
    [Info("RespawnGrace", "WildCat Studio", "1.0.0")]
    [Description("Gives a player a few seconds without damage after respawning.")]
    public class RespawnGrace : RustPlugin
    {
        private const int MaxGraceSeconds = 60;

        private PluginConfig _config;
        private readonly Dictionary<ulong, DateTime> _graceUntil = new Dictionary<ulong, DateTime>();

        private class PluginConfig
        {
            [JsonProperty("Grace period in seconds (0 turns it off, maximum 60)")]
            public int GraceSeconds = 5;

            [JsonProperty("Send a chat message when the grace period starts")]
            public bool SendMessage = true;

            [JsonProperty("Message text")]
            public string MessageText = "You are protected from damage for a few seconds.";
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

            if (_config.GraceSeconds < 0)
            {
                _config.GraceSeconds = 0;
            }

            if (_config.GraceSeconds > MaxGraceSeconds)
            {
                PrintWarning("Grace period is above " + MaxGraceSeconds + " seconds; using " + MaxGraceSeconds + ".");
                _config.GraceSeconds = MaxGraceSeconds;
            }
        }

        private void Unload()
        {
            _graceUntil.Clear();
        }

        // Notification after a player has appeared again. Nothing is returned.
        private void OnPlayerRespawned(BasePlayer player)
        {
            if (player == null || _config.GraceSeconds <= 0)
            {
                return;
            }

            _graceUntil[player.userID] = DateTime.UtcNow.AddSeconds(_config.GraceSeconds);

            if (_config.SendMessage)
            {
                player.ChatMessage(_config.MessageText);
            }
        }

        // Called for damage to a player. Any non-null return blocks the damage.
        private object OnEntityTakeDamage(BasePlayer player, HitInfo info)
        {
            if (_graceUntil.Count == 0 || player == null)
            {
                return null;
            }

            DateTime until;
            if (!_graceUntil.TryGetValue(player.userID, out until))
            {
                return null;
            }

            if (DateTime.UtcNow >= until)
            {
                _graceUntil.Remove(player.userID);
                return null;
            }

            return false;
        }

        // Clean up so a player who left cannot keep an entry forever.
        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null)
            {
                _graceUntil.Remove(player.userID);
            }
        }
    }
}
