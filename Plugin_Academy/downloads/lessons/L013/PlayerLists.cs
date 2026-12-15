// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("PlayerLists", "WildCat Studio", "1.0.0")]
    [Description("Teaches arrays and lists with a welcome checklist and an online player list.")]
    public class PlayerLists : RustPlugin
    {
        private const string UsePermission = "playerlists.use";
        private const int MaxRecentJoiners = 5;
        private const int MaxNamesShown = 20;

        // An array: fixed size, three slots, indexes 0 to 2.
        private readonly string[] welcomeSteps = { "Read the rules", "Set your home", "Join a team" };

        // A list: starts empty and grows as players connect.
        private readonly List<string> recentJoiners = new List<string>();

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

            recentJoiners.Add(player.displayName);

            // Keep the list short: remove the oldest name while we are over the limit.
            while (recentJoiners.Count > MaxRecentJoiners)
            {
                recentJoiners.RemoveAt(0);
            }
        }

        [ChatCommand("steps")]
        private void StepsCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            for (int i = 0; i < welcomeSteps.Length; i++)
            {
                // Humans count from 1, arrays count from 0.
                player.ChatMessage($"Step {i + 1}: {welcomeSteps[i]}");
            }
        }

        [ChatCommand("step")]
        private void StepCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            // Safe version: check that an argument exists, that it is a number,
            // and that the number points at a real slot before using it.
            if (args.Length == 0)
            {
                player.ChatMessage("Usage: /step <number>");
                return;
            }

            int stepNumber;
            if (!int.TryParse(args[0], out stepNumber))
            {
                player.ChatMessage("Please type a whole number, for example /step 2");
                return;
            }

            int index = stepNumber - 1;
            if (index < 0 || index >= welcomeSteps.Length)
            {
                player.ChatMessage($"There are only {welcomeSteps.Length} steps.");
                return;
            }

            player.ChatMessage($"Step {stepNumber}: {welcomeSteps[index]}");
        }

        [ChatCommand("online")]
        private void OnlineCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            List<string> names = new List<string>();
            foreach (BasePlayer other in BasePlayer.activePlayerList)
            {
                if (names.Count >= MaxNamesShown)
                {
                    break;
                }

                names.Add(other.displayName);
            }

            player.ChatMessage($"Online ({names.Count} shown): {string.Join(", ", names.ToArray())}");
            player.ChatMessage($"Recent joiners: {string.Join(", ", recentJoiners.ToArray())}");
        }
    }
}
