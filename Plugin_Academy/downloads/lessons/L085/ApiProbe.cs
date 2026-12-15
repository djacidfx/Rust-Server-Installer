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
    [Info("ApiProbe", "WildCat Studio", "1.0.0")]
    [Description("Asks one configured web address for its status and reports the outcome.")]
    public class ApiProbe : RustPlugin
    {
        private const string UsePermission = "apiprobe.use";

        private Configuration config;
        private bool requestInFlight;
        private DateTime nextAllowedUtc = DateTime.MinValue;

        private class Configuration
        {
            [JsonProperty("StatusUrl")]
            public string StatusUrl = "";

            [JsonProperty("TimeoutSeconds")]
            public float TimeoutSeconds = 10f;

            [JsonProperty("MinSecondsBetweenChecks")]
            public int MinSecondsBetweenChecks = 15;
        }

        private class StatusReply
        {
            [JsonProperty("status")]
            public string Status;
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
                    throw new Exception("Configuration was empty.");
                }
            }
            catch (Exception)
            {
                PrintWarning("Configuration could not be read. Using defaults.");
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
            permission.RegisterPermission(UsePermission, this);
        }

        private void OnServerInitialized()
        {
            if (string.IsNullOrEmpty(config.StatusUrl))
            {
                PrintWarning("StatusUrl is empty. Set it in the configuration file, then reload.");
            }
        }

        [ChatCommand("apicheck")]
        private void CmdApiCheck(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (string.IsNullOrEmpty(config.StatusUrl) || !config.StatusUrl.StartsWith("https://"))
            {
                player.ChatMessage("The status address is not configured.");
                return;
            }

            if (requestInFlight)
            {
                player.ChatMessage("A check is already running. Try again in a moment.");
                return;
            }

            if (DateTime.UtcNow < nextAllowedUtc)
            {
                player.ChatMessage("Please wait a little before checking again.");
                return;
            }

            requestInFlight = true;
            nextAllowedUtc = DateTime.UtcNow.AddSeconds(config.MinSecondsBetweenChecks);

            string playerId = player.UserIDString;
            Dictionary<string, string> headers = new Dictionary<string, string>();
            headers["Accept"] = "application/json";

            webrequest.Enqueue(
                config.StatusUrl,
                null,
                (code, response) => OnStatusReply(playerId, code, response),
                this,
                RequestMethod.GET,
                headers,
                config.TimeoutSeconds);
        }

        private void OnStatusReply(string playerId, int code, string response)
        {
            requestInFlight = false;

            string message = DescribeReply(code, response);
            BasePlayer player = FindActivePlayer(playerId);
            if (player != null && player.IsConnected)
            {
                player.ChatMessage(message);
            }
            Puts("Status check finished with code " + code + ".");
        }

        private string DescribeReply(int code, string response)
        {
            if (code == 0)
            {
                return "The status service could not be reached.";
            }
            if (code != 200)
            {
                return "The status service answered with code " + code + ".";
            }
            if (string.IsNullOrEmpty(response) || response.Length > 10000)
            {
                return "The status service sent an unusable answer.";
            }

            try
            {
                StatusReply reply = JsonConvert.DeserializeObject<StatusReply>(response);
                if (reply == null || string.IsNullOrEmpty(reply.Status))
                {
                    return "The status service answer had no status field.";
                }
                string status = reply.Status.Length > 40 ? reply.Status.Substring(0, 40) : reply.Status;
                return "Service status: " + status;
            }
            catch (Exception)
            {
                return "The status service answer could not be read.";
            }
        }

        private BasePlayer FindActivePlayer(string playerId)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate.UserIDString == playerId)
                {
                    return candidate;
                }
            }
            return null;
        }

        private void Unload()
        {
            requestInFlight = false;
        }
    }
}
