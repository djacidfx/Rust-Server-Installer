// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// AutoAnnouncements - Academy project P06 (beginner)
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an independent, unofficial educational resource.
//
// What it does: every N seconds it sends the next message from a list to everyone in chat.
// It shows: a repeating timer, a configuration class, input validation, permission checks
// and cleaning up in Unload.

using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("AutoAnnouncements", "WildCat Studio", "1.0.0")]
    [Description("Broadcasts a rotating list of chat messages on a configurable timer.")]
    public class AutoAnnouncements : RustPlugin
    {
        #region Fields

        // Permission names must start with the lower-case plugin name and a dot.
        private const string PermAdmin = "autoannouncements.admin";

        // Safety limits so a typing mistake in the config cannot flood chat.
        private const float MinIntervalSeconds = 30f;
        private const float MaxIntervalSeconds = 86400f;
        private const int MaxMessageLength = 300;

        private Configuration _config;
        private bool _configReadFailed;   // true when the config file could not be read
        private Timer _timer;             // the repeating timer, kept so Unload can destroy it
        private int _lastIndex = -1;      // index of the message sent most recently
        private readonly System.Random _random = new System.Random();

        #endregion

        #region Configuration

        // Each JsonProperty name is the label an administrator sees in oxide/config/AutoAnnouncements.json.
        private class Configuration
        {
            [JsonProperty("Enabled")]
            public bool Enabled = true;

            // CUSTOMIZE: how often a message is sent. Values below 30 are raised to 30.
            [JsonProperty("Interval in seconds")]
            public float IntervalSeconds = 300f;

            // CUSTOMIZE: text placed in front of every announcement.
            [JsonProperty("Chat prefix")]
            public string Prefix = "[Server]";

            // CUSTOMIZE: false = show the list in order, true = pick a different message at random.
            [JsonProperty("Random order")]
            public bool RandomOrder = false;

            // CUSTOMIZE: true = do nothing while the server is empty.
            [JsonProperty("Skip when no players are online")]
            public bool SkipWhenEmpty = true;

            // The list starts empty on purpose: the JSON loader adds file entries to whatever is
            // already in a list, so defaults are added in CreateDefault() instead.
            [JsonProperty("Messages")]
            public List<string> Messages = new List<string>();

            public static Configuration CreateDefault()
            {
                Configuration config = new Configuration();
                // CUSTOMIZE: your default announcements.
                config.Messages.Add("Welcome to the server! Please read the rules and have fun.");
                config.Messages.Add("Found a bug or a cheater? Tell an administrator.");
                config.Messages.Add("Be kind to other players. Everyone started as a naked newcomer once.");
                config.Messages.Add("Tip: keep spare tools and ammunition in a second storage box.");
                return config;
            }
        }

        protected override void LoadDefaultConfig()
        {
            // Called by Oxide when no config file exists yet.
            _config = Configuration.CreateDefault();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();
            _configReadFailed = false;
            try
            {
                _config = Config.ReadObject<Configuration>();
            }
            catch (Exception ex)
            {
                // Malformed JSON ends up here. Keep the file untouched so the administrator can fix it.
                _configReadFailed = true;
                PrintWarning("The configuration file could not be read (" + ex.GetType().Name + "). Using defaults until it is fixed.");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                _config = null;
            }

            if (_config == null)
            {
                _config = Configuration.CreateDefault();
            }

            if (Validate(_config))
            {
                SaveConfig();
            }
        }

        protected override void SaveConfig()
        {
            // Never overwrite a file we could not read: the administrator's edits would be lost.
            if (_config == null || _configReadFailed)
            {
                return;
            }
            Config.WriteObject(_config, true);
        }

        // Repairs impossible values. Returns true when something was changed.
        private bool Validate(Configuration config)
        {
            bool changed = false;

            // "!(x >= min)" is also true for NaN (not a number), which "x < min" would miss.
            if (!(config.IntervalSeconds >= MinIntervalSeconds))
            {
                config.IntervalSeconds = MinIntervalSeconds;
                changed = true;
            }
            if (config.IntervalSeconds > MaxIntervalSeconds)
            {
                config.IntervalSeconds = MaxIntervalSeconds;
                changed = true;
            }
            if (config.Prefix == null)
            {
                config.Prefix = string.Empty;
                changed = true;
            }
            if (config.Messages == null)
            {
                config.Messages = new List<string>();
                changed = true;
            }

            List<string> cleaned = new List<string>();
            foreach (string message in config.Messages)
            {
                if (string.IsNullOrWhiteSpace(message))
                {
                    changed = true;
                    continue;
                }
                string text = message.Trim();
                if (text.Length > MaxMessageLength)
                {
                    text = text.Substring(0, MaxMessageLength);
                    changed = true;
                }
                cleaned.Add(text);
            }
            if (cleaned.Count == 0)
            {
                cleaned = Configuration.CreateDefault().Messages;
                changed = true;
            }
            config.Messages = cleaned;
            return changed;
        }

        #endregion

        #region Lifecycle

        private void Init()
        {
            permission.RegisterPermission(PermAdmin, this);
        }

        // Also runs after a reload when the server is already up, so the timer restarts either way.
        private void OnServerInitialized()
        {
            StartTimer();
        }

        private void Unload()
        {
            // Oxide also destroys a plugin's timers on unload; doing it here makes the cleanup visible.
            StopTimer();
            _config = null;
        }

        #endregion

        #region Timer

        private void StartTimer()
        {
            StopTimer();
            if (_config == null || !_config.Enabled)
            {
                return;
            }
            _timer = timer.Every(_config.IntervalSeconds, Announce);
        }

        private void StopTimer()
        {
            if (_timer != null)
            {
                timer.Destroy(ref _timer);   // also sets _timer back to null
            }
        }

        // Runs on the main game thread every interval. A thrown error is caught so the timer survives.
        private void Announce()
        {
            try
            {
                if (_config == null || _config.Messages.Count == 0)
                {
                    return;
                }
                if (_config.SkipWhenEmpty && !AnyPlayerOnline())
                {
                    return;
                }
                PrintToChat(Format(NextMessage()));
            }
            catch (Exception ex)
            {
                PrintWarning("Announcement failed: " + ex.GetType().Name);
                PrintWarning("Check that the announcement text and its settings are valid, then reload the plugin.");
            }
        }

        private string NextMessage()
        {
            int count = _config.Messages.Count;
            int index;
            if (_config.RandomOrder && count > 1)
            {
                // Pick any index except the one used last time.
                index = (_lastIndex + 1 + _random.Next(count - 1)) % count;
            }
            else
            {
                index = (_lastIndex + 1) % count;
            }
            _lastIndex = index;
            return _config.Messages[index];
        }

        private string Format(string text)
        {
            return string.IsNullOrEmpty(_config.Prefix) ? text : _config.Prefix + " " + text;
        }

        private bool AnyPlayerOnline()
        {
            foreach (BasePlayer player in BasePlayer.activePlayerList)
            {
                if (player != null && player.IsConnected)
                {
                    return true;
                }
            }
            return false;
        }

        #endregion

        #region Commands

        // /announce_next - administrators only: sends the next message now.
        [ChatCommand("announce_next")]
        private void CmdAnnounceNext(BasePlayer player, string command, string[] args)
        {
            if (player == null || !HasAdmin(player))
            {
                player?.ChatMessage("You do not have permission to use this command.");
                return;
            }
            if (_config == null || _config.Messages.Count == 0)
            {
                player.ChatMessage("There are no announcements configured.");
                return;
            }
            PrintToChat(Format(NextMessage()));
        }

        // /announce_list - administrators only: shows the numbered list privately.
        [ChatCommand("announce_list")]
        private void CmdAnnounceList(BasePlayer player, string command, string[] args)
        {
            if (player == null || !HasAdmin(player))
            {
                player?.ChatMessage("You do not have permission to use this command.");
                return;
            }
            if (_config == null)
            {
                return;
            }
            player.ChatMessage("Announcements every " + _config.IntervalSeconds + " seconds, " + _config.Messages.Count + " messages:");
            for (int i = 0; i < _config.Messages.Count; i++)
            {
                player.ChatMessage((i + 1) + ". " + _config.Messages[i]);
            }
        }

        private bool HasAdmin(BasePlayer player)
        {
            return permission.UserHasPermission(player.UserIDString, PermAdmin);
        }

        #endregion
    }
}
