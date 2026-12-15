// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("Player Messages", "YourName", "1.0.0")]
    [Description("Sends private messages to one player: /status and /poke.")]
    public class PlayerMessages : RustPlugin
    {
        // Every message starts with this coloured label.
        private const string Prefix = "<color=#ffaa00>[Info]</color> ";

        // Seconds a player must wait between pokes.
        private const float PokeDelaySeconds = 30f;

        // The longest part of a name we will search for.
        private const int MaxSearchLength = 32;

        // When each player last poked somebody (player id -> time in seconds).
        private readonly Dictionary<ulong, float> lastPoke = new Dictionary<ulong, float>();

        // All messages to one player go through this method.
        private void Send(BasePlayer player, string message)
        {
            if (player == null || !player.IsConnected)
            {
                return;
            }

            player.ChatMessage(Prefix + message);
        }

        [ChatCommand("status")]
        private void StatusCommand(BasePlayer player, string command, string[] args)
        {
            int health = (int)player.health;
            Send(player, "Your health is " + health + ".");
        }

        [ChatCommand("poke")]
        private void PokeCommand(BasePlayer player, string command, string[] args)
        {
            if (args.Length == 0)
            {
                Send(player, "Type /poke and part of a player name.");
                return;
            }

            // Wait time check.
            float now = Time.realtimeSinceStartup;
            float last;
            if (lastPoke.TryGetValue(player.userID, out last) && now - last < PokeDelaySeconds)
            {
                Send(player, "Please wait a little before poking again.");
                return;
            }

            string search = args[0];
            if (search.Length > MaxSearchLength)
            {
                search = search.Substring(0, MaxSearchLength);
            }

            BasePlayer target = FindPlayer(search);
            if (target == null)
            {
                Send(player, "No online player matches that name.");
                return;
            }

            if (target == player)
            {
                Send(player, "You cannot poke yourself.");
                return;
            }

            lastPoke[player.userID] = now;

            Send(target, player.displayName + " poked you.");
            Send(player, "You poked " + target.displayName + ".");
        }

        // Finds the first online player whose name contains the text, ignoring capitals.
        private BasePlayer FindPlayer(string part)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate.displayName.IndexOf(part, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    return candidate;
                }
            }

            return null;
        }

        // Forget the player when they leave, so the dictionary does not grow forever.
        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            lastPoke.Remove(player.userID);
        }
    }
}
