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
    [Info("DefaultConfigDemo", "WildCat Studio", "1.0.0")]
    [Description("Creates its own settings file on first load and can reset it on request.")]
    public class DefaultConfigDemo : RustPlugin
    {
        private const string ResetPermission = "defaultconfigdemo.reset";
        private const int MaxLinesShown = 10;

        private Configuration config;

        private class Configuration
        {
            [JsonProperty("Server name shown in the header")]
            public string ServerName = "My Rust Server";

            [JsonProperty("Information lines", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> InformationLines = new List<string>();

            [JsonProperty("Show header")]
            public bool ShowHeader = true;
        }

        private static Configuration CreateDefaults()
        {
            Configuration defaults = new Configuration();
            defaults.InformationLines.Add("Wipe is on the first Thursday of the month.");
            defaults.InformationLines.Add("Be respectful to other players.");
            defaults.InformationLines.Add("Ask an admin if you need help.");
            return defaults;
        }

        private void Init()
        {
            permission.RegisterPermission(ResetPermission, this);
        }

        protected override void LoadDefaultConfig()
        {
            config = CreateDefaults();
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

        [ChatCommand("serverinfo")]
        private void ServerInfoCommand(BasePlayer player, string command, string[] args)
        {
            if (config.ShowHeader)
            {
                player.ChatMessage(config.ServerName);
            }

            int shown = 0;
            foreach (string line in config.InformationLines)
            {
                if (shown >= MaxLinesShown)
                {
                    break;
                }
                player.ChatMessage(line);
                shown++;
            }
        }

        [ChatCommand("resetserverinfo")]
        private void ResetCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, ResetPermission))
            {
                player.ChatMessage("You do not have permission to do that.");
                return;
            }

            LoadDefaultConfig();
            SaveConfig();

            Puts("Settings were reset to defaults by " + player.displayName + " (" + player.UserIDString + ").");
            player.ChatMessage("Settings were reset to the defaults.");
        }
    }
}
