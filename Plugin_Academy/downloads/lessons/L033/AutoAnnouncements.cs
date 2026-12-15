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
    [Info("Auto Announcements", "YourName", "1.0.0")]
    [Description("Sends rotating announcements to all players on a timer.")]
    public class AutoAnnouncements : RustPlugin
    {
        private const float MinimumInterval = 30f;
        private const string Prefix = "<color=#55aaff>[Server]</color> ";

        private Configuration config;
        private Timer announceTimer;
        private int nextIndex;

        private class Configuration
        {
            [JsonProperty("Enabled")]
            public bool Enabled = true;

            [JsonProperty("Seconds between announcements")]
            public float IntervalSeconds = 300f;

            [JsonProperty("Messages", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> Messages = new List<string>
            {
                "Type /rules to read the server rules.",
                "Be kind to other players.",
                "Ask an administrator if you need help."
            };
        }

        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
            PrintWarning("Creating a new configuration file with default values.");
        }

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

        private void Validate()
        {
            bool changed = false;

            if (config.Messages == null)
            {
                config.Messages = new List<string>();
                changed = true;
            }

            if (config.IntervalSeconds < MinimumInterval)
            {
                PrintWarning("The interval is below " + MinimumInterval + " seconds. Using " + MinimumInterval + ".");
                config.IntervalSeconds = MinimumInterval;
                changed = true;
            }

            if (changed)
            {
                SaveConfig();
            }
        }

        // Runs when the server is ready and also after a reload on a running server.
        private void OnServerInitialized()
        {
            StartAnnouncements();
        }

        private void StartAnnouncements()
        {
            // Always stop any older timer first, so we never have two.
            StopAnnouncements();

            if (!config.Enabled)
            {
                return;
            }

            if (config.Messages.Count == 0)
            {
                PrintWarning("There are no messages to announce. The timer was not started.");
                return;
            }

            nextIndex = 0;
            announceTimer = timer.Every(config.IntervalSeconds, SendNextAnnouncement);
        }

        private void StopAnnouncements()
        {
            if (announceTimer != null)
            {
                announceTimer.Destroy();
                announceTimer = null;
            }
        }

        private void SendNextAnnouncement()
        {
            // The list might have become empty; check every time.
            if (config.Messages.Count == 0)
            {
                return;
            }

            if (nextIndex >= config.Messages.Count)
            {
                nextIndex = 0;
            }

            string text = config.Messages[nextIndex];
            nextIndex++;

            foreach (BasePlayer target in BasePlayer.activePlayerList)
            {
                if (target != null && target.IsConnected)
                {
                    target.ChatMessage(Prefix + text);
                }
            }
        }

        // Runs when the plugin is unloaded or reloaded.
        private void Unload()
        {
            StopAnnouncements();
        }
    }
}
