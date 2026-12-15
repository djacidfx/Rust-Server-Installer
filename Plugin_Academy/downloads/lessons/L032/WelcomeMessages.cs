// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("Welcome Messages", "YourName", "1.0.0")]
    [Description("Greets players when they join, using text from a configuration file.")]
    public class WelcomeMessages : RustPlugin
    {
        private Configuration config;

        // The shape of the JSON file.
        private class Configuration
        {
            [JsonProperty("Enabled")]
            public bool Enabled = true;

            [JsonProperty("Welcome message")]
            public string WelcomeMessage = "Welcome to {server}, {player}!";

            [JsonProperty("Server name")]
            public string ServerName = "My Rust Server";

            [JsonProperty("Seconds to wait after joining")]
            public float DelaySeconds = 5f;
        }

        // Called by Oxide when no configuration file exists yet.
        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
            PrintWarning("Creating a new configuration file with default values.");
        }

        // Reads the file, and recovers if it is damaged.
        protected override void LoadConfig()
        {
            base.LoadConfig();

            try
            {
                config = Config.ReadObject<Configuration>();
                if (config == null)
                {
                    throw new Exception("the file was empty");
                }
            }
            catch (Exception ex)
            {
                PrintWarning("Could not read the configuration (" + ex.GetType().Name + "). Using defaults.");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                LoadDefaultConfig();
                SaveConfig();
            }

            Validate();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        // Fixes values that would cause trouble, and writes the fix back.
        private void Validate()
        {
            bool changed = false;

            if (string.IsNullOrEmpty(config.WelcomeMessage))
            {
                config.WelcomeMessage = "Welcome to {server}, {player}!";
                changed = true;
            }

            if (string.IsNullOrEmpty(config.ServerName))
            {
                config.ServerName = "My Rust Server";
                changed = true;
            }

            if (config.DelaySeconds < 0f || config.DelaySeconds > 60f)
            {
                config.DelaySeconds = 5f;
                changed = true;
            }

            if (changed)
            {
                PrintWarning("Some configuration values were invalid and have been reset.");
                SaveConfig();
            }
        }

        // The server calls this when a player has connected.
        private void OnPlayerConnected(BasePlayer player)
        {
            if (config == null || !config.Enabled || player == null)
            {
                return;
            }

            // The player may still be loading, so wait before speaking.
            timer.Once(config.DelaySeconds, () =>
            {
                if (player != null && player.IsConnected)
                {
                    player.ChatMessage(BuildMessage(player));
                }
            });
        }

        // Replaces the placeholders with real values.
        private string BuildMessage(BasePlayer player)
        {
            string safeName = player.displayName.Replace("<", string.Empty).Replace(">", string.Empty);

            return config.WelcomeMessage
                .Replace("{player}", safeName)
                .Replace("{server}", config.ServerName);
        }
    }
}
