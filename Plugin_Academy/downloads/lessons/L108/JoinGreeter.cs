// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("JoinGreeter", "WildCat Studio", "1.0.0")]
    [Description("Greets players when they connect. An example of readable plugin structure.")]
    public class JoinGreeter : RustPlugin
    {
        // ----- Constants -----

        private const string UsePermission = "joingreeter.use";
        private const string GreetingText = "Welcome! Be kind and have fun.";

        // ----- Fields -----

        // Players who asked not to be greeted. Kept in memory only: a reload clears it.
        private readonly HashSet<string> optedOut = new HashSet<string>();

        // ----- Hooks -----

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (!ShouldGreet(player))
            {
                return;
            }

            player.ChatMessage(GreetingText);
        }

        // ----- Commands -----

        [ChatCommand("greeting_off")]
        private void GreetingOffCommand(BasePlayer player, string command, string[] args)
        {
            if (!HasUsePermission(player))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            optedOut.Add(player.UserIDString);
            player.ChatMessage("You will no longer be greeted when you connect.");
        }

        [ChatCommand("greeting_on")]
        private void GreetingOnCommand(BasePlayer player, string command, string[] args)
        {
            if (!HasUsePermission(player))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            optedOut.Remove(player.UserIDString);
            player.ChatMessage("You will be greeted when you connect.");
        }

        // ----- Helpers -----

        // A player is greeted when they exist, have the permission and have not opted out.
        private bool ShouldGreet(BasePlayer player)
        {
            if (player == null)
            {
                return false;
            }

            if (!HasUsePermission(player))
            {
                return false;
            }

            return !optedOut.Contains(player.UserIDString);
        }

        private bool HasUsePermission(BasePlayer player)
        {
            return permission.UserHasPermission(player.UserIDString, UsePermission);
        }
    }
}
