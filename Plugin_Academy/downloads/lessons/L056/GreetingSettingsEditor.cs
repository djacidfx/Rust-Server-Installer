// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Globalization;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("GreetingSettingsEditor", "WildCat Studio", "1.0.0")]
    [Description("Greets players and lets permitted admins change settings in game.")]
    public class GreetingSettingsEditor : RustPlugin
    {
        private const string EditPermission = "greetingsettingseditor.edit";
        private const int MaxMessageLength = 120;
        private const float MaxDelaySeconds = 60f;

        private Configuration config;

        private class Configuration
        {
            [JsonProperty("Greeting enabled")]
            public bool Enabled = true;

            [JsonProperty("Message delay in seconds")]
            public float DelaySeconds = 3f;

            [JsonProperty("Welcome message ({player} is replaced by the name)")]
            public string Message = "Welcome, {player}!";
        }

        private void Init()
        {
            permission.RegisterPermission(EditPermission, this);
        }

        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();
            config = Config.ReadObject<Configuration>();
            if (config == null)
            {
                LoadDefaultConfig();
            }
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config);
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (!config.Enabled)
            {
                return;
            }

            timer.Once(config.DelaySeconds, () =>
            {
                if (player != null && player.IsConnected)
                {
                    player.ChatMessage(config.Message.Replace("{player}", player.displayName));
                }
            });
        }

        [ChatCommand("greetset")]
        private void GreetSetCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, EditPermission))
            {
                player.ChatMessage("You do not have permission to do that.");
                return;
            }

            if (args.Length == 0 || args[0].ToLower() == "show")
            {
                player.ChatMessage("enabled=" + config.Enabled
                    + ", delay=" + config.DelaySeconds
                    + ", message=" + config.Message);
                player.ChatMessage("Usage: /greetset enabled true|false, /greetset delay 0-60, /greetset message <text>");
                return;
            }

            if (args.Length < 2)
            {
                player.ChatMessage("Usage: /greetset enabled true|false, /greetset delay 0-60, /greetset message <text>");
                return;
            }

            string error;
            if (!TryApply(args[0].ToLower(), args, out error))
            {
                player.ChatMessage("Not changed: " + error);
                return;
            }

            SaveConfig();
            Puts(player.displayName + " (" + player.UserIDString + ") changed setting '" + args[0].ToLower() + "'.");
            player.ChatMessage("Saved.");
        }

        private bool TryApply(string setting, string[] args, out string error)
        {
            error = null;

            if (setting == "enabled")
            {
                bool value;
                if (!bool.TryParse(args[1], out value))
                {
                    error = "enabled must be true or false.";
                    return false;
                }
                config.Enabled = value;
                return true;
            }

            if (setting == "delay")
            {
                float seconds;
                if (!float.TryParse(args[1], NumberStyles.Float, CultureInfo.InvariantCulture, out seconds)
                    || float.IsNaN(seconds) || float.IsInfinity(seconds)
                    || seconds < 0f || seconds > MaxDelaySeconds)
                {
                    error = "delay must be a number from 0 to " + MaxDelaySeconds + ".";
                    return false;
                }
                config.DelaySeconds = seconds;
                return true;
            }

            if (setting == "message")
            {
                string text = string.Join(" ", args, 1, args.Length - 1).Trim();
                if (text.Length == 0 || text.Length > MaxMessageLength)
                {
                    error = "message must be 1 to " + MaxMessageLength + " characters.";
                    return false;
                }
                config.Message = text;
                return true;
            }

            error = "unknown setting '" + setting + "'.";
            return false;
        }
    }
}
