// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;

namespace Oxide.Plugins
{
    [Info("Variable Tour", "Your Name", "1.0.0")]
    [Description("Shows variables and data types with player stats")]
    public class VariableTour : RustPlugin
    {
        // Constants never change while the plugin runs.
        private const int MinPercent = 0;
        private const int MaxPercent = 100;

        // Fields live as long as the plugin is loaded.
        private string serverLabel = "Dev Server";
        private int statsUses = 0;

        private void OnServerInitialized()
        {
            int stackSize = 1000;
            float healthFraction = 0.5f;
            bool debugEnabled = true;

            Puts("VariableTour: label = " + serverLabel);
            Puts("VariableTour: stackSize = " + stackSize + ", half health = " + (100f * healthFraction));
            Puts("VariableTour: debug = " + debugEnabled);
        }

        [ChatCommand("stats")]
        private void StatsCommand(BasePlayer player, string command, string[] args)
        {
            statsUses = statsUses + 1;

            string name = player.displayName;
            float health = player.health;
            int wholeHealth = (int)Math.Round(health);
            bool isHurt = health < 100f;

            player.ChatMessage(serverLabel + ": " + name + ", health " + wholeHealth + ", hurt: " + isHurt);
            player.ChatMessage("/stats has been used " + statsUses + " time(s) since the plugin loaded.");
        }

        [ChatCommand("percent")]
        private void PercentCommand(BasePlayer player, string command, string[] args)
        {
            // Step 1: did the player type anything at all?
            if (args.Length == 0)
            {
                player.ChatMessage("Usage: /percent <number from 0 to 100>");
                return;
            }

            // Step 2: is it really a whole number? TryParse never throws.
            int percent;
            if (!int.TryParse(args[0], out percent))
            {
                player.ChatMessage("'" + args[0] + "' is not a whole number.");
                return;
            }

            // Step 3: keep it inside the range we allow.
            if (percent < MinPercent)
            {
                percent = MinPercent;
            }
            if (percent > MaxPercent)
            {
                percent = MaxPercent;
            }

            float fraction = percent / 100f;
            player.ChatMessage("Using " + percent + "% (as a fraction: " + fraction + ")");
        }
    }
}
