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
    [Info("PackagedGreeter", "WildCat Studio", "1.0.0")]
    [Description("Greets players with a message the owner chooses and lists its own commands.")]
    public class PackagedGreeter : RustPlugin
    {
        private const string PermissionUse = "packagedgreeter.use";

        private Configuration config;

        private class Configuration
        {
            [JsonProperty("Greeting text")]
            public string GreetingText = "Welcome to the server!";

            [JsonProperty("Maximum greeting length")]
            public int MaxLength = 120;
        }

        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();
            try
            {
                config = Config.ReadObject<Configuration>();
                if (config == null)
                {
                    throw new Exception("Configuration is empty.");
                }
            }
            catch (Exception)
            {
                PrintWarning("The configuration file could not be read. Using defaults.");
                LoadDefaultConfig();
            }

            if (config.MaxLength < 1)
            {
                PrintWarning("Maximum greeting length must be at least 1. Using 120.");
                config.MaxLength = 120;
            }

            SaveConfig();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        private void Init()
        {
            permission.RegisterPermission(PermissionUse, this);
        }

        [ChatCommand("greeter")]
        private void CommandGreeter(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermissionUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            string text = config.GreetingText ?? string.Empty;
            if (text.Length > config.MaxLength)
            {
                text = text.Substring(0, config.MaxLength);
            }

            player.ChatMessage(text);
        }

        [ChatCommand("greeter_help")]
        private void CommandGreeterHelp(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("/greeter - show the greeting (needs " + PermissionUse + ")");
            player.ChatMessage("/greeter_help - show this list");
        }
    }
}
