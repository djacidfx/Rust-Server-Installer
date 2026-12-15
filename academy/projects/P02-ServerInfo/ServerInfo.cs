// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// ServerInfo - shows the server name, how many players are online and how long the server has been running.
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an unofficial community project and is not affiliated with Facepunch Studios.
//
// Players type /info. Everyone may use it, so there is no permission.
//
// Which parts are confirmed and which are not:
//   - Player count:  BasePlayer.activePlayerList is used by Oxide's own Rust code (confirmed in research).
//   - Uptime:        UnityEngine.Time.realtimeSinceStartup is documented by Unity (confirmed).
//   - Server name and maximum players: these come from game settings (ConVars). The names used below
//     are NOT confirmed by this project, so they are isolated in two small methods marked "UNVERIFIED:".
//     If either line does not compile on your server, replace it with the fixed text shown in the comment.

using System;
using System.Text;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("Server Info", "WildCat Studio", "1.0.0")]
    [Description("Shows the server name, player count and uptime with /info.")]
    public class ServerInfo : RustPlugin
    {
        // CUSTOMIZE: the name shown if the game setting cannot be read.
        private const string FallbackServerName = "My Rust Server";

        // CUSTOMIZE: shown when the maximum player count cannot be read. Use 0 to hide the maximum.
        private const int FallbackMaxPlayers = 0;

        // ---------------------------------------------------------------
        // The chat command
        // ---------------------------------------------------------------

        [ChatCommand("info")]
        private void InfoCommand(BasePlayer player, string command, string[] args)
        {
            // Always check for null before using a player.
            if (player == null)
            {
                return;
            }

            // The command takes no arguments; anything typed after /info is ignored on purpose.
            string name = CleanText(GetServerName());
            int online = GetPlayerCount();
            int max = GetMaxPlayers();
            string uptime = FormatUptime(GetUptimeSeconds());

            StringBuilder message = new StringBuilder();
            message.AppendLine("Server: " + name);

            if (max > 0)
            {
                message.AppendLine("Players: " + online + " / " + max);
            }
            else
            {
                message.AppendLine("Players: " + online);
            }

            message.Append("Uptime: " + uptime);

            player.ChatMessage(message.ToString());
        }

        // ---------------------------------------------------------------
        // Confirmed pieces
        // ---------------------------------------------------------------

        // Counts the players who are connected and awake right now.
        // BasePlayer.activePlayerList is a list of connected players (sleepers are not in it).
        private int GetPlayerCount()
        {
            return BasePlayer.activePlayerList.Count;
        }

        // Seconds since the server program started. Time.realtimeSinceStartup is a float,
        // so it loses precision after many days; that is fine for a friendly display.
        private double GetUptimeSeconds()
        {
            return UnityEngine.Time.realtimeSinceStartup;
        }

        // Turns a number of seconds into text such as "2d 3h 15m". Pure arithmetic, nothing game-specific.
        private string FormatUptime(double seconds)
        {
            if (seconds < 0)
            {
                seconds = 0;
            }

            TimeSpan span = TimeSpan.FromSeconds(seconds);

            if (span.TotalDays >= 1)
            {
                return span.Days + "d " + span.Hours + "h " + span.Minutes + "m";
            }

            if (span.TotalHours >= 1)
            {
                return span.Hours + "h " + span.Minutes + "m";
            }

            return span.Minutes + "m " + span.Seconds + "s";
        }

        // Removes angle brackets so a server name containing colour tags cannot break the chat line.
        private string CleanText(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return FallbackServerName;
            }

            return text.Replace("<", string.Empty).Replace(">", string.Empty);
        }

        // ---------------------------------------------------------------
        // Unverified pieces: the only two places that use game settings
        // ---------------------------------------------------------------

        // UNVERIFIED: ConVar.Server.hostname is believed to hold the server name set with +server.hostname,
        // but it is not confirmed in this project's research. In your IDE, check that ConVar.Server exists
        // and that "hostname" is a string. If it does not compile, replace the body with:
        //     return FallbackServerName;
        private string GetServerName()
        {
            return ConVar.Server.hostname;
        }

        // UNVERIFIED: ConVar.Server.maxplayers is believed to hold the value set with +server.maxplayers,
        // but it is not confirmed in this project's research. Confirm the name and the type (int) in your IDE.
        // If it does not compile, replace the body with:
        //     return FallbackMaxPlayers;
        private int GetMaxPlayers()
        {
            return ConVar.Server.maxplayers;
        }
    }
}
