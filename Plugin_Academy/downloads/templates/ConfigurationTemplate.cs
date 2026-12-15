// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// ConfigurationTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: a typed configuration file with defaults, readable JSON keys, validation of
// values an owner might mistype, and a safe fallback when the file is damaged.
// Framework:    Oxide-style RustPlugin. Carbon also loads Oxide-style source plugins,
//               but this project has not verified that.
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// Search for "CUSTOMIZE:" to find every place you are expected to change.
//
// The file is created on first load at oxide/config/ConfigurationTemplate.json (Carbon:
// carbon/configs/). Owners edit it, then run  oxide.reload ConfigurationTemplate
// (Carbon: c.reload ConfigurationTemplate). Deleting the file regenerates the defaults.

using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("ConfigurationTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: a validated JSON configuration with safe defaults.")]
    public class ConfigurationTemplate : RustPlugin
    {
        // The loaded settings. Always replaced as a whole, never edited half-way.
        private Configuration config;

        // The shape of the configuration file. Each field becomes one JSON key.
        // [JsonProperty("...")] gives the key a readable name for server owners.
        private class Configuration
        {
            // CUSTOMIZE: add your own settings here, with a safe default for each.
            [JsonProperty("Enabled")]
            public bool Enabled = true;

            [JsonProperty("Chat prefix")]
            public string ChatPrefix = "[Config]";

            [JsonProperty("Cooldown seconds")]
            public int CooldownSeconds = 30;

            [JsonProperty("Maximum players listed")]
            public int MaxListed = 10;

            // ObjectCreationHandling.Replace stops the default entries being added again to the
            // list read from the file on every load.
            [JsonProperty("Blocked words", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> BlockedWords = new List<string> { "example", "sample" };
        }

        // Oxide calls LoadDefaultConfig when the file does not exist yet.
        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
        }

        // LoadConfig runs when the plugin loads. We call the base version first (it opens the
        // file), then convert it to our typed class and check the values.
        protected override void LoadConfig()
        {
            base.LoadConfig();
            try
            {
                config = Config.ReadObject<Configuration>();
                if (config == null) throw new Exception("the configuration file is empty");
                if (Validate()) SaveConfig(); // write back values we had to correct
            }
            catch (Exception ex)
            {
                // A typo in the JSON must not take the plugin down. Fall back to defaults.
                PrintWarning("Configuration could not be read (" + ex.GetType().Name + "). Using defaults. "
                    + "Fix or delete the file, then reload the plugin.");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                LoadDefaultConfig();
            }
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        // Owners edit files by hand, so values can be missing, negative or nonsense.
        // Correct them and return true when anything changed.
        private bool Validate()
        {
            bool changed = false;

            if (string.IsNullOrWhiteSpace(config.ChatPrefix)) { config.ChatPrefix = "[Config]"; changed = true; }

            // CUSTOMIZE: the limits for each numeric setting.
            if (config.CooldownSeconds < 0 || config.CooldownSeconds > 3600) { config.CooldownSeconds = 30; changed = true; }
            if (config.MaxListed < 1 || config.MaxListed > 100) { config.MaxListed = 10; changed = true; }

            if (config.BlockedWords == null) { config.BlockedWords = new List<string>(); changed = true; }

            if (changed) PrintWarning("Some configuration values were invalid and were reset to defaults.");
            return changed;
        }

        private void OnServerInitialized()
        {
            Puts("Configuration loaded. Enabled: " + config.Enabled);
        }

        // Shows the settings in use. Typing it proves the configuration was read.
        [ChatCommand("config_show")]
        private void ShowCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            // Every command respects the Enabled switch.
            if (!config.Enabled)
            {
                player.ChatMessage("This feature is switched off.");
                return;
            }

            player.ChatMessage(config.ChatPrefix + " cooldown " + config.CooldownSeconds
                + "s, list limit " + config.MaxListed + ", blocked words " + config.BlockedWords.Count);
        }

        // Uses a list setting: reject text that contains a blocked word.
        [ChatCommand("config_say")]
        private void SayCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null || !config.Enabled) return;
            if (args.Length == 0)
            {
                player.ChatMessage("Usage: /config_say <text>");
                return;
            }

            string text = string.Join(" ", args);
            foreach (string word in config.BlockedWords)
            {
                if (string.IsNullOrEmpty(word)) continue;
                if (text.IndexOf(word, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    player.ChatMessage(config.ChatPrefix + " That text is not allowed.");
                    return;
                }
            }

            player.ChatMessage(config.ChatPrefix + " " + text);
        }
    }
}
