// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// IntegrationsTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: calling an outside web service safely. One GET with a timeout and defensive
// JSON parsing, and one POST to a Discord-style webhook whose URL is a secret kept in the
// configuration file. While a URL is empty the plugin sends nothing.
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
// SECURITY NOTES
//  - A webhook URL contains its own token. Anyone who has it can post to your channel. Keep it
//    only in the config file. Never put it in source code, logs, chat or screenshots.
//  - Oxide's web request library accepts all TLS certificates (seen in the develop-branch source),
//    so a network attacker could read or alter requests. Do not send secrets you would not
//    send over an untrusted link, and only call hosts you control or trust.
//  - Never put player-typed text into a URL or request without validating and limiting it.

using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;
using Oxide.Core.Libraries;

namespace Oxide.Plugins
{
    [Info("IntegrationsTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: web requests with timeouts, defensive parsing and a secret kept in config.")]
    public class IntegrationsTemplate : RustPlugin
    {
        private const string PermAdmin = "integrationstemplate.admin";

        // CUSTOMIZE: seconds before a request is given up. The library default is 30 when 0 is passed.
        private const float TimeoutSeconds = 10f;

        // Discord limits message text to 2000 characters. Stay below it.
        private const int MaxMessageLength = 1800;

        private Configuration config;

        // Remember the last send so we cannot flood the service.
        private DateTime lastSendUtc = DateTime.MinValue;

        private class Configuration
        {
            // The URL stays empty by default, so the plugin does nothing until the owner sets it.
            [JsonProperty("Webhook URL (keep secret)")]
            public string WebhookUrl = "";

            [JsonProperty("Status URL")]
            public string StatusUrl = "";

            [JsonProperty("Minimum seconds between webhook messages")]
            public int MinSecondsBetween = 5;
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
                if (config == null) throw new Exception("the configuration file is empty");
                if (config.MinSecondsBetween < 1) config.MinSecondsBetween = 5;
            }
            catch (Exception ex)
            {
                PrintWarning("Configuration could not be read (" + ex.GetType().Name + "). Using defaults.");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                LoadDefaultConfig();
            }
            SaveConfig();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        private void Init()
        {
            permission.RegisterPermission(PermAdmin, this);
        }

        // ----- POST: send a message to a webhook ---------------------------------------------

        // Returns true only when a request was really queued, so the caller can tell the truth.
        private bool SendWebhook(string text)
        {
            // Do nothing when unset. Never log the URL itself.
            if (string.IsNullOrWhiteSpace(config.WebhookUrl)) return false;
            if (string.IsNullOrWhiteSpace(text)) return false;

            // The URL came from a file a person edited. Accept only https.
            if (!config.WebhookUrl.StartsWith("https://", StringComparison.OrdinalIgnoreCase))
            {
                PrintWarning("Webhook URL must start with https://. Nothing was sent.");
                return false;
            }

            // Simple rate limit.
            if ((DateTime.UtcNow - lastSendUtc).TotalSeconds < config.MinSecondsBetween) return false;
            lastSendUtc = DateTime.UtcNow;

            if (text.Length > MaxMessageLength) text = text.Substring(0, MaxMessageLength);

            // Build the JSON with a serializer, never by gluing strings, so quotes in the text
            // cannot break the body or inject fields.
            string body = JsonConvert.SerializeObject(new Dictionary<string, string> { { "content", text } });

            // UNVERIFIED: that this exact Content-Type header is required for the webhook; it is
            // the usual value for a JSON body. Confirm in the service's own documentation.
            var headers = new Dictionary<string, string> { { "Content-Type", "application/json" } };

            webrequest.Enqueue(config.WebhookUrl, body, (int code, string response) =>
            {
                // The callback runs on the main thread. Code 0 means the network failed or timed out.
                // Codes 200 to 299 mean success; Discord answers 204 with an empty body. 429 means rate limited.
                if (code >= 200 && code < 300) return;
                if (code == 429) PrintWarning("Webhook is being rate limited. Increase the minimum seconds between messages.");
                else PrintWarning("Webhook failed with code " + code + ".");
            }, this, RequestMethod.POST, headers, TimeoutSeconds);
            return true;
        }

        // ----- GET: read a small JSON document ------------------------------------------------

        private void CheckStatus(Action<string> reply)
        {
            if (string.IsNullOrWhiteSpace(config.StatusUrl))
            {
                reply("No status URL is configured.");
                return;
            }
            // Same rule as the webhook: the URL came from an edited file, so accept only https.
            if (!config.StatusUrl.StartsWith("https://", StringComparison.OrdinalIgnoreCase))
            {
                reply("The status URL must start with https://.");
                return;
            }

            webrequest.Enqueue(config.StatusUrl, null, (int code, string response) =>
            {
                // 1. Check the status code first. Any 4xx or 5xx also arrives here.
                if (code != 200 || string.IsNullOrEmpty(response))
                {
                    reply("Status request failed (code " + code + ").");
                    return;
                }

                // 2. Parse defensively. The other side can send anything.
                try
                {
                    JObject json = JObject.Parse(response);
                    // CUSTOMIZE: the field your service returns. Missing fields give null, not a crash.
                    string status = (string)json["status"];
                    if (string.IsNullOrEmpty(status) || status.Length > 100) status = "unknown";
                    reply("Service status: " + status);
                }
                catch (Exception)
                {
                    reply("Status response was not valid JSON.");
                }
            }, this, RequestMethod.GET, null, TimeoutSeconds);
        }

        // ----- Commands -----------------------------------------------------------------------

        [ChatCommand("integration_status")]
        private void StatusCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                player.ChatMessage("You need the " + PermAdmin + " permission.");
                return;
            }

            string userId = player.UserIDString;
            CheckStatus(message =>
            {
                // The callback runs later. The player may be gone, so look them up again.
                foreach (BasePlayer p in BasePlayer.activePlayerList)
                {
                    if (p != null && p.UserIDString == userId) { p.ChatMessage(message); return; }
                }
            });
        }

        [ChatCommand("integration_notify")]
        private void NotifyCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                player.ChatMessage("You need the " + PermAdmin + " permission.");
                return;
            }
            if (args.Length == 0)
            {
                player.ChatMessage("Usage: /integration_notify <text>");
                return;
            }

            // Only send text that came from a trusted admin, and send only the text, not the player's ID.
            if (string.IsNullOrWhiteSpace(config.WebhookUrl))
                player.ChatMessage("No webhook is configured, nothing was sent.");
            else if (SendWebhook(string.Join(" ", args)))
                player.ChatMessage("Message queued.");
            else
                player.ChatMessage("Nothing was sent. Wait a few seconds and check the webhook URL starts with https://.");
        }
    }
}
