// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Text;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("Broadcast Demo", "YourName", "1.0.0")]
    [Description("Lets permitted staff send one announcement to every online player.")]
    public class BroadcastDemo : RustPlugin
    {
        private const string AnnouncePermission = "broadcastdemo.announce";
        private const string Prefix = "<color=#ff5533>[Announcement]</color> ";
        private const int MaxLength = 120;
        private const float MinSecondsBetween = 10f;

        // Time of the last announcement from anybody.
        private float lastAnnouncement = -1000f;

        private void Init()
        {
            permission.RegisterPermission(AnnouncePermission, this);
        }

        // Sends one line to every connected player.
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

        [ChatCommand("announce")]
        private void AnnounceCommand(BasePlayer player, string command, string[] args)
        {
            // 1. Permission first.
            if (!permission.UserHasPermission(player.UserIDString, AnnouncePermission))
            {
                player.ChatMessage("You do not have permission to announce.");
                return;
            }

            // 2. Something must be typed.
            if (args.Length == 0)
            {
                player.ChatMessage("Type /announce and then your message.");
                return;
            }

            // 3. Delay between announcements.
            float now = Time.realtimeSinceStartup;
            if (now - lastAnnouncement < MinSecondsBetween)
            {
                player.ChatMessage("Please wait a few seconds before announcing again.");
                return;
            }

            // 4. Clean and limit the text.
            string text = Clean(string.Join(" ", args));
            if (text.Length == 0)
            {
                player.ChatMessage("The message was empty after cleaning.");
                return;
            }

            lastAnnouncement = now;
            BroadcastToAll(text);

            // Leave a record for administrators.
            Puts("Announcement by {0}: {1}", player.displayName, text);
        }

        // Removes formatting brackets and control characters, and cuts the length.
        private string Clean(string text)
        {
            StringBuilder builder = new StringBuilder();
            foreach (char letter in text)
            {
                if (builder.Length >= MaxLength)
                {
                    break;
                }

                if (letter == '<' || letter == '>' || char.IsControl(letter))
                {
                    continue;
                }

                builder.Append(letter);
            }

            return builder.ToString().Trim();
        }
    }
}
