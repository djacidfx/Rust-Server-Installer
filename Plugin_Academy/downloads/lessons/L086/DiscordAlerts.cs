// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core.Libraries;

namespace Oxide.Plugins
{
    [Info("DiscordAlerts", "WildCat Studio", "1.0.0")]
    [Description("Sends join and leave notices to a Discord webhook through a bounded queue.")]
    public class DiscordAlerts : RustPlugin
    {
        private const string AdminPermission = "discordalerts.admin";
        private const int MaxMessageLength = 1900;

        private Configuration config;
        private readonly Queue<string> pending = new Queue<string>();
        private Timer pumpTimer;
        private bool sending;
        private bool disabled;
        private int failures;
        private int droppedCount;
        private DateTime nextSendUtc = DateTime.MinValue;

        private class Configuration
        {
            [JsonProperty("WebhookUrl (secret: never share this file)")]
            public string WebhookUrl = "";

            [JsonProperty("Announce joins and leaves")]
            public bool AnnounceConnections = true;

            [JsonProperty("Maximum queued messages")]
            public int MaxQueue = 50;

            [JsonProperty("Seconds between sends")]
            public float SendIntervalSeconds = 2f;

            [JsonProperty("Request timeout seconds")]
            public float TimeoutSeconds = 10f;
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
                    throw new Exception("empty");
                }
            }
            catch (Exception)
            {
                PrintWarning("Configuration could not be read. Using defaults.");
                LoadDefaultConfig();
            }
            if (config.MaxQueue < 1) config.MaxQueue = 1;
            if (config.MaxQueue > 500) config.MaxQueue = 500;
            if (config.SendIntervalSeconds < 1f) config.SendIntervalSeconds = 1f;
            if (config.TimeoutSeconds < 1f) config.TimeoutSeconds = 1f;
            SaveConfig();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
        }

        private void OnServerInitialized()
        {
            if (!IsUrlUsable(config.WebhookUrl))
            {
                PrintWarning("No usable webhook address is configured. Nothing will be sent.");
                return;
            }
            pumpTimer = timer.Every(1f, Pump);
        }

        private void Unload()
        {
            if (pumpTimer != null)
            {
                pumpTimer.Destroy();
                pumpTimer = null;
            }
            pending.Clear();
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (config.AnnounceConnections)
            {
                Enqueue("Joined: " + CleanName(player.displayName));
            }
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (config.AnnounceConnections)
            {
                Enqueue("Left: " + CleanName(player.displayName));
            }
        }

        [ChatCommand("discordtest")]
        private void CmdTest(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }
            Enqueue("Test message from the server.");
            player.ChatMessage("Test message queued. Queue length: " + pending.Count);
        }

        private bool IsUrlUsable(string url)
        {
            return !string.IsNullOrEmpty(url)
                && url.StartsWith("https://")
                && url.Contains("/webhooks/");
        }

        private string CleanName(string name)
        {
            if (string.IsNullOrEmpty(name))
            {
                return "unknown";
            }
            string clean = name.Replace("@", "").Replace("`", "'").Replace("\n", " ").Replace("\r", " ");
            if (clean.Length > 40)
            {
                clean = clean.Substring(0, 40);
            }
            return clean;
        }

        private void Enqueue(string text)
        {
            if (disabled || !IsUrlUsable(config.WebhookUrl))
            {
                return;
            }
            if (text.Length > MaxMessageLength)
            {
                text = text.Substring(0, MaxMessageLength);
            }
            if (pending.Count >= config.MaxQueue)
            {
                droppedCount++;
                return;
            }
            pending.Enqueue(text);
        }

        private void Pump()
        {
            if (disabled || sending || pending.Count == 0)
            {
                return;
            }
            if (DateTime.UtcNow < nextSendUtc)
            {
                return;
            }

            string text = pending.Peek();
            string body = JsonConvert.SerializeObject(new Dictionary<string, object> { { "content", text } });
            Dictionary<string, string> headers = new Dictionary<string, string>();
            headers["Content-Type"] = "application/json";

            sending = true;
            webrequest.Enqueue(
                config.WebhookUrl,
                body,
                (code, response) => OnSendFinished(code, response),
                this,
                RequestMethod.POST,
                headers,
                config.TimeoutSeconds);
        }

        private void OnSendFinished(int code, string response)
        {
            sending = false;
            double waitSeconds = config.SendIntervalSeconds;

            if (code == 204 || code == 200)
            {
                if (pending.Count > 0)
                {
                    pending.Dequeue();
                }
                failures = 0;
                if (droppedCount > 0)
                {
                    int dropped = droppedCount;
                    droppedCount = 0;
                    Enqueue("(" + dropped + " messages were dropped because the queue was full.)");
                }
            }
            else if (code == 429)
            {
                waitSeconds = ReadRetryAfter(response);
                PrintWarning("Discord asked us to slow down. Waiting " + waitSeconds + " seconds.");
            }
            else if (code == 404)
            {
                disabled = true;
                pending.Clear();
                PrintWarning("Discord reports the webhook no longer exists. Sending is turned off until you fix the configuration and reload.");
            }
            else if (code == 0 || code >= 500)
            {
                failures++;
                waitSeconds = Math.Min(300.0, config.SendIntervalSeconds * Math.Pow(2.0, failures));
                PrintWarning("Send failed (code " + code + "). Retrying in " + Math.Round(waitSeconds) + " seconds.");
                if (failures >= 8 && pending.Count > 0)
                {
                    pending.Dequeue();
                    failures = 0;
                }
            }
            else
            {
                if (pending.Count > 0)
                {
                    pending.Dequeue();
                }
                PrintWarning("Discord rejected a message (code " + code + "). It was dropped.");
            }

            nextSendUtc = DateTime.UtcNow.AddSeconds(waitSeconds);
        }

        private double ReadRetryAfter(string response)
        {
            double fallback = 5.0;
            try
            {
                if (string.IsNullOrEmpty(response) || response.Length > 5000)
                {
                    return fallback;
                }
                Dictionary<string, object> reply = JsonConvert.DeserializeObject<Dictionary<string, object>>(response);
                object value;
                if (reply != null && reply.TryGetValue("retry_after", out value) && value != null)
                {
                    double seconds = Convert.ToDouble(value);
                    if (seconds > 0.0 && seconds < 600.0)
                    {
                        return seconds + 0.5;
                    }
                }
            }
            catch (Exception)
            {
            }
            return fallback;
        }
    }
}
