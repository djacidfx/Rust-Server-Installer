// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("GreetingConfigDemo", "WildCat Studio", "1.0.0")]
    [Description("Greets players using settings from a typed configuration class.")]
    public class GreetingConfigDemo : RustPlugin
    {
        private Configuration config;

        private class Configuration
        {
            [JsonProperty("Welcome message ({player} is replaced by the name)")]
            public string WelcomeMessage = "Welcome to the server, {player}!";

            [JsonProperty("Show message when a player connects")]
            public bool ShowOnConnect = true;

            [JsonProperty("Message delay in seconds")]
            public float DelaySeconds = 3f;

            [JsonProperty("Rules reminder")]
            public RulesReminder Rules = new RulesReminder();

            [JsonProperty("Names that are not greeted", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> IgnoredNames = new List<string> { "test", "bot" };
        }

        private class RulesReminder
        {
            [JsonProperty("Enabled")]
            public bool Enabled = true;

            [JsonProperty("Text")]
            public string Text = "Be kind. Read the rules with /rules.";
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
            if (!config.ShowOnConnect)
            {
                return;
            }

            timer.Once(config.DelaySeconds, () => Greet(player));
        }

        private void Greet(BasePlayer player)
        {
            if (player == null || !player.IsConnected)
            {
                return;
            }

            foreach (string word in config.IgnoredNames)
            {
                if (!string.IsNullOrEmpty(word) && player.displayName.ToLower().Contains(word.ToLower()))
                {
                    return;
                }
            }

            player.ChatMessage(config.WelcomeMessage.Replace("{player}", player.displayName));

            if (config.Rules.Enabled)
            {
                player.ChatMessage(config.Rules.Text);
            }
        }
    }
}
