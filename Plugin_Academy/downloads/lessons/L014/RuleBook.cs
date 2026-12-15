// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("RuleBook", "WildCat Studio", "1.0.0")]
    [Description("Teaches dictionaries with a rules lookup and a join counter.")]
    public class RuleBook : RustPlugin
    {
        private const string UsePermission = "rulebook.use";

        // Key: a short topic word. Value: the rule text.
        // OrdinalIgnoreCase means "PvP", "pvp" and "PVP" are the same key.
        private readonly Dictionary<string, string> rules =
            new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
            {
                ["pvp"] = "Fight fairly. No attacking players who are building or farming at spawn.",
                ["base"] = "Do not build on top of another player's roof or block their door.",
                ["chat"] = "Keep chat friendly. No spam and no insults."
            };

        // Key: player ID text. Value: how many times that player has connected.
        private readonly Dictionary<string, int> joinCounts = new Dictionary<string, int>();

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null)
            {
                return;
            }

            string id = player.UserIDString;
            int count;
            if (joinCounts.TryGetValue(id, out count))
            {
                joinCounts[id] = count + 1;
            }
            else
            {
                joinCounts[id] = 1;
            }
        }

        [ChatCommand("rule")]
        private void RuleCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (args.Length == 0)
            {
                // Loop over every pair and show only the keys.
                string topics = string.Join(", ", new List<string>(rules.Keys).ToArray());
                player.ChatMessage($"Rule topics: {topics}. Type /rule <topic>.");
                return;
            }

            string ruleText;
            if (rules.TryGetValue(args[0], out ruleText))
            {
                player.ChatMessage(ruleText);
            }
            else
            {
                player.ChatMessage("There is no rule with that topic. Type /rule to see the list.");
            }
        }

        [ChatCommand("visits")]
        private void VisitsCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            int count;
            if (joinCounts.TryGetValue(player.UserIDString, out count))
            {
                player.ChatMessage($"You have connected {count} time(s) since this plugin loaded.");
            }
            else
            {
                player.ChatMessage("No joins recorded for you yet.");
            }
        }
    }
}
