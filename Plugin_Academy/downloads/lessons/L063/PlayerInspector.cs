// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using System.Text;

namespace Oxide.Plugins
{
    [Info("Player Inspector", "WildCat Studio", "1.0.0")]
    [Description("Teaches BasePlayer: safe player lookup and reading basic state.")]
    public class PlayerInspector : RustPlugin
    {
        private const string PermLookup = "playerinspector.lookup";
        private const int MaxResults = 5;

        // We remember ids (ulong), never BasePlayer objects.
        private readonly Dictionary<ulong, DateTime> sessionStart = new Dictionary<ulong, DateTime>();

        private void Init()
        {
            permission.RegisterPermission(PermLookup, this);
        }

        private void OnServerInitialized()
        {
            // After a plugin reload, players are already online.
            foreach (BasePlayer online in BasePlayer.activePlayerList)
            {
                if (online != null)
                {
                    sessionStart[online.userID] = DateTime.UtcNow;
                }
            }
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null) return;
            sessionStart[player.userID] = DateTime.UtcNow;
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            sessionStart.Remove(player.userID);
        }

        private void Unload()
        {
            sessionStart.Clear();
        }

        [ChatCommand("whoami")]
        private void CmdWhoAmI(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            player.ChatMessage(Describe(player, false));
        }

        [ChatCommand("inspect")]
        private void CmdInspect(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            if (!permission.UserHasPermission(player.UserIDString, PermLookup))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (args == null || args.Length == 0)
            {
                player.ChatMessage("Usage: /inspect <part of a name, or a SteamID64>");
                return;
            }

            // Everything after the command is one search text, so names with spaces work.
            string search = string.Join(" ", args).Trim();
            if (search.Length < 2 || search.Length > 64)
            {
                player.ChatMessage("Type between 2 and 64 characters to search for.");
                return;
            }

            List<BasePlayer> matches = FindOnline(search);

            if (matches.Count == 0)
            {
                player.ChatMessage("No online player matches that text.");
                return;
            }

            if (matches.Count > 1)
            {
                var names = new StringBuilder();
                foreach (BasePlayer match in matches)
                {
                    if (names.Length > 0) names.Append(", ");
                    names.Append(match.displayName);
                }
                player.ChatMessage("More than one match (showing up to " + MaxResults + "): " + names + ". Be more specific.");
                return;
            }

            BasePlayer target = matches[0];
            Puts(player.displayName + " (" + player.UserIDString + ") inspected " + target.UserIDString);
            player.ChatMessage(Describe(target, true));
        }

        // Returns up to MaxResults online players. An exact id match wins immediately.
        private List<BasePlayer> FindOnline(string search)
        {
            var found = new List<BasePlayer>();

            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate == null) continue;

                if (candidate.UserIDString == search)
                {
                    found.Clear();
                    found.Add(candidate);
                    return found;
                }

                string name = candidate.displayName;
                if (name != null && name.IndexOf(search, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    found.Add(candidate);
                    if (found.Count >= MaxResults) break;
                }
            }

            return found;
        }

        private string Describe(BasePlayer target, bool forModerator)
        {
            var text = new StringBuilder();
            text.Append("Name: ").Append(target.displayName);
            text.Append("\nId: ").Append(target.UserIDString);
            text.Append("\nHealth: ").Append(target.health.ToString("0")).Append(" / ").Append(target.MaxHealth().ToString("0"));
            text.Append("\nAlive: ").Append(target.IsAlive());
            text.Append("\nConnected: ").Append(target.IsConnected);
            text.Append("\nSleeping: ").Append(target.IsSleeping());

            DateTime started;
            if (sessionStart.TryGetValue(target.userID, out started))
            {
                int minutes = (int)(DateTime.UtcNow - started).TotalMinutes;
                text.Append("\nSeen online for: ").Append(minutes).Append(" minute(s)");
            }

            if (forModerator)
            {
                text.Append("\n(Moderator view: no IP address is shown on purpose.)");
            }

            return text.ToString();
        }
    }
}
