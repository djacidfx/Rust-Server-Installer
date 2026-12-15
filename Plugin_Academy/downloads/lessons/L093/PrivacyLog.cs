// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using Oxide.Core;
using Oxide.Core.Libraries;

namespace Oxide.Plugins
{
    [Info("PrivacyLog", "WildCat Studio", "1.0.0")]
    [Description("Teaching example: a webhook address kept out of logs, minimal player data, retention and deletion")]
    public class PrivacyLog : RustPlugin
    {
        private const string AdminPermission = "privacylog.admin";
        private const string DataName = "PrivacyLog";

        private class StoredData
        {
            public Dictionary<string, long> LastSeen = new Dictionary<string, long>();
        }

        private StoredData data = new StoredData();
        private string webhookUrl = string.Empty;
        private bool webhookEnabled;
        private int retentionDays = 30;
        private int minSecondsBetweenMessages = 10;
        private float lastSend = -1000f;
        private Timer purgeTimer;

        protected override void LoadDefaultConfig()
        {
            Config["WebhookUrl"] = string.Empty;
            Config["RetentionDays"] = 30;
            Config["MinSecondsBetweenMessages"] = 10;
        }

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
        }

        private void Loaded()
        {
            retentionDays = ReadInt("RetentionDays", 30, 1, 3650);
            minSecondsBetweenMessages = ReadInt("MinSecondsBetweenMessages", 10, 1, 3600);

            string rawUrl = Config["WebhookUrl"] as string;
            webhookUrl = rawUrl == null ? string.Empty : rawUrl.Trim();
            webhookEnabled = false;
            if (webhookUrl.Length > 0)
            {
                if (webhookUrl.StartsWith("https://", StringComparison.OrdinalIgnoreCase))
                {
                    webhookEnabled = true;
                }
                else
                {
                    // Never print the address itself.
                    PrintWarning("WebhookUrl must start with https://. The webhook is switched off.");
                }
            }

            LoadData();
            int removed = PurgeOld();
            if (removed > 0)
            {
                SaveData();
            }
            purgeTimer = timer.Every(21600f, PurgeTick);
        }

        private void Unload()
        {
            SaveData();
            timer.Destroy(ref purgeTimer);
            webhookUrl = string.Empty;
            webhookEnabled = false;
        }

        private int ReadInt(string key, int fallback, int min, int max)
        {
            object raw = Config[key];
            if (raw == null)
            {
                return fallback;
            }
            try
            {
                int value = Convert.ToInt32(raw);
                if (value >= min && value <= max)
                {
                    return value;
                }
            }
            catch (Exception)
            {
                // fall through to the warning below
            }
            PrintWarning($"Config key {key} is invalid, using {fallback}.");
            return fallback;
        }

        private void LoadData()
        {
            try
            {
                data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
                if (data == null || data.LastSeen == null)
                {
                    data = new StoredData();
                }
            }
            catch (Exception ex)
            {
                // Losing last-visit times is harmless here, so start empty and say so.
                data = new StoredData();
                PrintWarning($"Could not read the data file ({ex.GetType().Name}). Starting with no records.");
            }
        }

        private void SaveData()
        {
            Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
        }

        private int PurgeOld()
        {
            long cutoff = DateTime.UtcNow.AddDays(-retentionDays).Ticks;
            List<string> expired = new List<string>();
            foreach (KeyValuePair<string, long> pair in data.LastSeen)
            {
                if (pair.Value < cutoff)
                {
                    expired.Add(pair.Key);
                }
            }
            foreach (string id in expired)
            {
                data.LastSeen.Remove(id);
            }
            return expired.Count;
        }

        private void PurgeTick()
        {
            if (PurgeOld() > 0)
            {
                SaveData();
            }
        }

        // Shows only the last four characters of an id, for log lines.
        private static string Mask(string id)
        {
            if (string.IsNullOrEmpty(id) || id.Length <= 4)
            {
                return "****";
            }
            return "..." + id.Substring(id.Length - 4);
        }

        private static bool LooksLikeSteamId(string text)
        {
            if (string.IsNullOrEmpty(text) || text.Length != 17)
            {
                return false;
            }
            foreach (char c in text)
            {
                if (c < '0' || c > '9')
                {
                    return false;
                }
            }
            return true;
        }

        private void Notify(string fixedText)
        {
            if (!webhookEnabled)
            {
                return;
            }

            float now = UnityEngine.Time.realtimeSinceStartup;
            if (now - lastSend < minSecondsBetweenMessages)
            {
                return;
            }
            lastSend = now;

            // The text is a constant written by the plugin author, so it needs no JSON escaping.
            // Never put player-supplied text here without escaping it first.
            string body = "{\"content\":\"" + fixedText + "\"}";
            Dictionary<string, string> headers = new Dictionary<string, string>();
            headers["Content-Type"] = "application/json";

            webrequest.Enqueue(webhookUrl, body, (int code, string response) =>
            {
                if (code >= 200 && code < 300)
                {
                    return;
                }
                if (code == 404)
                {
                    webhookEnabled = false;
                    PrintWarning("The webhook no longer exists (status 404). It is switched off until the plugin reloads.");
                    return;
                }
                // Do not print the response. For a network failure it holds the error text,
                // and that text can include the address.
                PrintWarning($"The webhook message failed with status {code}.");
            }, this, RequestMethod.POST, headers);
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null)
            {
                return;
            }

            string id = player.UserIDString;
            long previous;
            if (data.LastSeen.TryGetValue(id, out previous))
            {
                int days = (int)(DateTime.UtcNow - new DateTime(previous, DateTimeKind.Utc)).TotalDays;
                player.ChatMessage($"Welcome back. Your last visit was {days} day(s) ago.");
            }

            data.LastSeen[id] = DateTime.UtcNow.Ticks;
            SaveData();
            Notify("A player joined the server.");
        }

        [ChatCommand("mydata")]
        private void CmdMyData(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }
            long stored;
            if (data.LastSeen.TryGetValue(player.UserIDString, out stored))
            {
                string when = new DateTime(stored, DateTimeKind.Utc).ToString("yyyy-MM-dd");
                player.ChatMessage($"This server stores one thing about you: the date of your last visit ({when}). It is deleted after {retentionDays} days. Type /forgetme to delete it now.");
            }
            else
            {
                player.ChatMessage("This server stores nothing about you in this plugin.");
            }
        }

        [ChatCommand("forgetme")]
        private void CmdForgetMe(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }
            if (data.LastSeen.Remove(player.UserIDString))
            {
                SaveData();
                player.ChatMessage("Your stored record was deleted.");
                Puts($"A player ({Mask(player.UserIDString)}) deleted their own record.");
            }
            else
            {
                player.ChatMessage("There was nothing to delete.");
            }
        }

        [ChatCommand("forgetplayer")]
        private void CmdForgetPlayer(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }
            if (args == null || args.Length != 1 || !LooksLikeSteamId(args[0]))
            {
                player.ChatMessage("Usage: /forgetplayer <17-digit Steam number>");
                return;
            }

            if (data.LastSeen.Remove(args[0]))
            {
                SaveData();
                player.ChatMessage("The record was deleted.");
                Puts($"Admin {Mask(player.UserIDString)} deleted the record for {Mask(args[0])}.");
            }
            else
            {
                player.ChatMessage("No record was found for that number.");
            }
        }
    }
}
