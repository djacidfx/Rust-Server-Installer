// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using System.Text;
using Newtonsoft.Json;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("Beginner Utility", "YourName", "1.0.0")]
    [Description("Welcome message, /rules command and timed announcements in one plugin.")]
    public class BeginnerUtility : RustPlugin
    {
        // ---------- constants ----------
        private const string AdminPermission = "beginnerutility.admin";
        private const string Prefix = "<color=#55aaff>[Server]</color> ";
        private const float MinimumInterval = 30f;
        private const float RulesDelaySeconds = 5f;

        // ---------- state ----------
        private Configuration config;
        private Timer announceTimer;
        private int nextIndex;
        private readonly Dictionary<ulong, float> lastRules = new Dictionary<ulong, float>();

        // ---------- configuration ----------
        private class Configuration
        {
            [JsonProperty("Welcome enabled")]
            public bool WelcomeEnabled = true;

            [JsonProperty("Welcome message")]
            public string WelcomeMessage = "Welcome to {server}, {player}! Type /rules to read the rules.";

            [JsonProperty("Server name")]
            public string ServerName = "My Rust Server";

            [JsonProperty("Welcome delay seconds")]
            public float WelcomeDelay = 5f;

            [JsonProperty("Rules", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> Rules = new List<string>
            {
                "Be respectful to other players.",
                "No cheating or exploiting bugs.",
                "Listen to the staff."
            };

            [JsonProperty("Announcements enabled")]
            public bool AnnouncementsEnabled = true;

            [JsonProperty("Seconds between announcements")]
            public float AnnouncementInterval = 300f;

            [JsonProperty("Announcements", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> Announcements = new List<string>
            {
                "Type /rules to read the server rules.",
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

            if (config.WelcomeDelay < 0f || config.WelcomeDelay > 60f)
            {
                config.WelcomeDelay = 5f;
                changed = true;
            }

            if (config.Rules == null)
            {
                config.Rules = new List<string>();
                changed = true;
            }

            if (config.Announcements == null)
            {
                config.Announcements = new List<string>();
                changed = true;
            }

            if (config.AnnouncementInterval < MinimumInterval)
            {
                PrintWarning("The announcement interval is below " + MinimumInterval + " seconds. Using " + MinimumInterval + ".");
                config.AnnouncementInterval = MinimumInterval;
                changed = true;
            }

            if (changed)
            {
                SaveConfig();
            }
        }

        // ---------- start-up ----------
        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
        }

        private void OnServerInitialized()
        {
            StartAnnouncements();
        }

        // ---------- welcome ----------
        private void OnPlayerConnected(BasePlayer player)
        {
            if (!config.WelcomeEnabled || player == null)
            {
                return;
            }

            timer.Once(config.WelcomeDelay, () =>
            {
                if (player != null && player.IsConnected)
                {
                    player.ChatMessage(Prefix + BuildWelcome(player));
                }
            });
        }

        private string BuildWelcome(BasePlayer player)
        {
            return config.WelcomeMessage
                .Replace("{player}", RemoveTags(player.displayName))
                .Replace("{server}", config.ServerName);
        }

        // ---------- rules ----------
        [ChatCommand("rules")]
        private void RulesCommand(BasePlayer player, string command, string[] args)
        {
            float now = Time.realtimeSinceStartup;
            float last;
            if (lastRules.TryGetValue(player.userID, out last) && now - last < RulesDelaySeconds)
            {
                player.ChatMessage(Prefix + "Please wait a moment before asking again.");
                return;
            }

            lastRules[player.userID] = now;

            if (config.Rules.Count == 0)
            {
                player.ChatMessage(Prefix + "No rules have been set.");
                return;
            }

            player.ChatMessage(Prefix + "Server rules:");
            for (int i = 0; i < config.Rules.Count; i++)
            {
                player.ChatMessage((i + 1) + ". " + config.Rules[i]);
            }
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            lastRules.Remove(player.userID);
        }

        // ---------- announcements ----------
        private void StartAnnouncements()
        {
            StopAnnouncements();

            if (!config.AnnouncementsEnabled)
            {
                return;
            }

            if (config.Announcements.Count == 0)
            {
                PrintWarning("There are no announcements. The timer was not started.");
                return;
            }

            nextIndex = 0;
            announceTimer = timer.Every(config.AnnouncementInterval, SendNextAnnouncement);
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
            if (config.Announcements.Count == 0)
            {
                return;
            }

            if (nextIndex >= config.Announcements.Count)
            {
                nextIndex = 0;
            }

            string text = config.Announcements[nextIndex];
            nextIndex++;
            BroadcastToAll(text);
        }

        [ChatCommand("announce_now")]
        private void AnnounceNowCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (config.Announcements.Count == 0)
            {
                player.ChatMessage("There are no announcements to send.");
                return;
            }

            SendNextAnnouncement();
            Puts("Announcement triggered by " + RemoveTags(player.displayName));
        }

        // ---------- helpers ----------
        private void BroadcastToAll(string message)
        {
            foreach (BasePlayer target in BasePlayer.activePlayerList)
            {
                if (target != null && target.IsConnected)
                {
                    target.ChatMessage(Prefix + message);
                }
            }
        }

        private string RemoveTags(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return string.Empty;
            }

            StringBuilder builder = new StringBuilder();
            foreach (char letter in text)
            {
                if (letter != '<' && letter != '>' && !char.IsControl(letter))
                {
                    builder.Append(letter);
                }
            }

            return builder.ToString();
        }

        // ---------- clean-up ----------
        private void Unload()
        {
            StopAnnouncements();
        }
    }
}
