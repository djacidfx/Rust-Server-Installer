// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// WelcomeMessages - sends a configurable welcome to each player who connects.
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an unofficial community project and is not affiliated with Facepunch Studios.
//
// How it works: the OnPlayerConnected hook runs when a player connects. We wait a few seconds
// (the player may still be loading) and then send each configured line to that player.
// The text and the delay live in oxide/config/WelcomeMessages.json (Carbon: carbon/configs).

using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("Welcome Messages", "WildCat Studio", "1.0.0")]
    [Description("Sends configurable welcome messages when a player connects.")]
    public class WelcomeMessages : RustPlugin
    {
        // Limits that protect the server from a badly edited config file.
        private const float MaxDelaySeconds = 60f;
        private const int MaxLines = 10;
        private const int MaxNameLength = 24;

        // ---------------------------------------------------------------
        // Configuration
        // ---------------------------------------------------------------

        // This class describes the config file. Each [JsonProperty] is the key name written in the JSON.
        private class PluginConfig
        {
            // CUSTOMIZE: turn the whole plugin on or off without unloading it.
            [JsonProperty("Enabled")]
            public bool Enabled = true;

            // CUSTOMIZE: seconds to wait after connecting before the message is sent.
            [JsonProperty("Delay seconds")]
            public float DelaySeconds = 5f;

            // CUSTOMIZE: the lines shown to the player. {player} is replaced by their name.
            // ObjectCreationHandling.Replace stops the defaults being added again every time the file loads.
            [JsonProperty("Welcome lines", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> Lines = new List<string>
            {
                "Welcome to the server, {player}!",
                "Type /rules to read the rules."
            };
        }

        private PluginConfig config;
        private bool configReadFailed;   // true when the file could not be read; the file is then never overwritten

        // Called by the framework when no config file exists yet: build the default one.
        protected override void LoadDefaultConfig()
        {
            config = new PluginConfig();
        }

        // Reads the config file. If it is damaged, we warn and use the defaults instead of crashing.
        protected override void LoadConfig()
        {
            base.LoadConfig();
            configReadFailed = false;

            try
            {
                config = Config.ReadObject<PluginConfig>();
                if (config == null)
                {
                    throw new InvalidOperationException("The configuration was empty.");
                }
            }
            catch (Exception)
            {
                configReadFailed = true;
                PrintWarning("The configuration file could not be read. Using the default settings; the file was NOT overwritten. Fix it and reload.");
                LoadDefaultConfig();
            }

            Validate();
            if (!configReadFailed)
            {
                SaveConfig();
            }
        }

        protected override void SaveConfig()
        {
            // Never overwrite a file we could not read: the administrator's edits would be lost.
            if (config == null || configReadFailed)
            {
                return;
            }

            Config.WriteObject(config, true);
        }

        // Fixes values that would cause trouble: negative or huge delays, missing or too many lines.
        private void Validate()
        {
            if (config.DelaySeconds < 0f)
            {
                config.DelaySeconds = 0f;
            }

            if (config.DelaySeconds > MaxDelaySeconds)
            {
                config.DelaySeconds = MaxDelaySeconds;
            }

            if (config.Lines == null)
            {
                config.Lines = new List<string>();
            }

            if (config.Lines.Count > MaxLines)
            {
                config.Lines.RemoveRange(MaxLines, config.Lines.Count - MaxLines);
            }
        }

        // ---------------------------------------------------------------
        // Plugin lifecycle
        // ---------------------------------------------------------------

        // Timers that have been started but have not fired yet. We keep them so Unload can stop them.
        private readonly List<Timer> pendingTimers = new List<Timer>();

        // Unload runs when the plugin is removed or reloaded. Stop every waiting timer
        // so nothing runs after the plugin is gone.
        private void Unload()
        {
            foreach (Timer pending in pendingTimers)
            {
                if (pending != null)
                {
                    pending.Destroy();
                }
            }

            pendingTimers.Clear();
        }

        // ---------------------------------------------------------------
        // Hook
        // ---------------------------------------------------------------

        // Runs when a player connects. This hook has no return value.
        // The player may still be loading, so we wait before sending.
        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null || config == null || !config.Enabled)
            {
                return;
            }

            // Remember the id, not the player object. By the time the timer fires the player may have left.
            string userId = player.UserIDString;
            Timer created = null;

            created = timer.Once(config.DelaySeconds, () =>
            {
                pendingTimers.Remove(created);
                SendWelcome(userId);
            });

            pendingTimers.Add(created);
        }

        // ---------------------------------------------------------------
        // Helpers
        // ---------------------------------------------------------------

        // Looks the player up again and sends the lines only if they are still connected.
        private void SendWelcome(string userId)
        {
            BasePlayer target = FindActivePlayer(userId);
            if (target == null || !target.IsConnected)
            {
                return;
            }

            string name = CleanName(target.displayName);

            foreach (string line in config.Lines)
            {
                if (string.IsNullOrEmpty(line))
                {
                    continue;
                }

                target.ChatMessage(line.Replace("{player}", name));
            }
        }

        // Searches the list of connected players for a matching id. Returns null if nobody matches.
        private BasePlayer FindActivePlayer(string userId)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate != null && candidate.UserIDString == userId)
                {
                    return candidate;
                }
            }

            return null;
        }

        // Removes angle brackets (chat colour tags) from a player-chosen name and limits its length.
        private string CleanName(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return "player";
            }

            string cleaned = text.Replace("<", string.Empty).Replace(">", string.Empty).Trim();

            if (cleaned.Length == 0)
            {
                return "player";
            }

            if (cleaned.Length > MaxNameLength)
            {
                cleaned = cleaned.Substring(0, MaxNameLength);
            }

            return cleaned;
        }
    }
}
