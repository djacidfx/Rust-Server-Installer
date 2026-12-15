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
    [Info("ValidatedGreeter", "WildCat Studio", "1.0.0")]
    [Description("Greets players and validates its own configuration after loading.")]
    public class ValidatedGreeter : RustPlugin
    {
        private const float MinDelay = 0f;
        private const float MaxDelay = 60f;
        private const int MaxMessageLength = 120;
        private const int MaxPrefixLength = 20;
        private const int MaxExtraLines = 5;
        private const int MaxWebhookLength = 300;
        private const string DefaultMessage = "Welcome to the server, {player}!";

        private Configuration config;

        private class Configuration
        {
            [JsonProperty("Message delay in seconds")]
            public float DelaySeconds = 3f;

            [JsonProperty("Welcome message ({player} is replaced by the name)")]
            public string Message = DefaultMessage;

            [JsonProperty("Chat prefix")]
            public string Prefix = "[Server] ";

            [JsonProperty("Extra lines", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> ExtraLines = new List<string> { "Read the rules with /rules." };

            [JsonProperty("Webhook address (keep private)")]
            public string WebhookUrl = "";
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

            List<string> fixes = Validate(config);
            if (fixes.Count > 0)
            {
                foreach (string fix in fixes)
                {
                    PrintWarning("Configuration corrected: " + fix);
                }
                PrintWarning("The corrected configuration has been saved. Check the file if this surprises you.");
                SaveConfig();
            }

            Puts("Webhook address is " + (string.IsNullOrEmpty(config.WebhookUrl) ? "not set." : "set."));
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config);
        }

        private List<string> Validate(Configuration c)
        {
            List<string> fixes = new List<string>();

            // Number: clamp, and replace a value that is not a real number.
            float delay = c.DelaySeconds;
            if (float.IsNaN(delay) || float.IsInfinity(delay))
            {
                fixes.Add("'Message delay in seconds' was not a usable number; set to 3.");
                c.DelaySeconds = 3f;
            }
            else if (delay < MinDelay || delay > MaxDelay)
            {
                float clamped = Clamp(delay, MinDelay, MaxDelay);
                fixes.Add("'Message delay in seconds' was " + delay + "; changed to " + clamped + ".");
                c.DelaySeconds = clamped;
            }

            // Required text: not empty, not too long.
            if (string.IsNullOrWhiteSpace(c.Message))
            {
                fixes.Add("'Welcome message' was empty; the default text was restored.");
                c.Message = DefaultMessage;
            }
            else if (c.Message.Length > MaxMessageLength)
            {
                fixes.Add("'Welcome message' was longer than " + MaxMessageLength + " characters; it was shortened.");
                c.Message = c.Message.Substring(0, MaxMessageLength);
            }

            // Optional text: may be empty (null becomes empty), not too long.
            if (c.Prefix == null)
            {
                c.Prefix = "";
            }
            if (c.Prefix.Length > MaxPrefixLength)
            {
                fixes.Add("'Chat prefix' was longer than " + MaxPrefixLength + " characters; it was shortened.");
                c.Prefix = c.Prefix.Substring(0, MaxPrefixLength);
            }

            // List: never null, no blank entries, each entry limited, limited number of entries.
            if (c.ExtraLines == null)
            {
                c.ExtraLines = new List<string>();
                fixes.Add("'Extra lines' was missing; an empty list is used.");
            }
            List<string> cleaned = new List<string>();
            bool listChanged = false;
            foreach (string line in c.ExtraLines)
            {
                if (string.IsNullOrWhiteSpace(line))
                {
                    listChanged = true;
                    continue;
                }
                string text = line;
                if (text.Length > MaxMessageLength)
                {
                    text = text.Substring(0, MaxMessageLength);
                    listChanged = true;
                }
                cleaned.Add(text);
                if (cleaned.Count >= MaxExtraLines)
                {
                    break;
                }
            }
            if (cleaned.Count != c.ExtraLines.Count)
            {
                listChanged = true; // surplus entries were dropped
            }
            if (listChanged)
            {
                fixes.Add("'Extra lines' was cleaned: blank, over-long or surplus entries were removed or shortened.");
                c.ExtraLines = cleaned;
            }

            // Secret: validate, but never include its value in a message.
            if (c.WebhookUrl == null)
            {
                c.WebhookUrl = "";
            }
            if (c.WebhookUrl.Length > 0
                && (!c.WebhookUrl.StartsWith("https://", StringComparison.OrdinalIgnoreCase) || c.WebhookUrl.Length > MaxWebhookLength))
            {
                fixes.Add("'Webhook address' was not a valid https address; it was cleared.");
                c.WebhookUrl = "";
            }

            return fixes;
        }

        private static float Clamp(float value, float min, float max)
        {
            if (value < min)
            {
                return min;
            }
            if (value > max)
            {
                return max;
            }
            return value;
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            timer.Once(config.DelaySeconds, () =>
            {
                if (player == null || !player.IsConnected)
                {
                    return;
                }

                player.ChatMessage(config.Prefix + config.Message.Replace("{player}", player.displayName));
                foreach (string line in config.ExtraLines)
                {
                    player.ChatMessage(config.Prefix + line);
                }
            });
        }
    }
}
