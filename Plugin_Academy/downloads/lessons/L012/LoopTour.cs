// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Text;

namespace Oxide.Plugins
{
    [Info("Loop Tour", "Your Name", "1.0.0")]
    [Description("Shows for, foreach, while, do-while, break and continue")]
    public class LoopTour : RustPlugin
    {
        private const int MaxCount = 20;
        private const int MaxListed = 10;

        private void OnServerInitialized()
        {
            // for: a counted loop.
            for (int i = 1; i <= 3; i++)
            {
                Puts("LoopTour: for step " + i);
            }

            // foreach: every item of an array.
            string[] resources = new string[] { "wood", "stone", "metal fragments" };
            foreach (string resource in resources)
            {
                Puts("LoopTour: resource " + resource);
            }

            // while: checks first. How many 10-wood crafts can 35 wood pay for?
            int wood = 35;
            int crafted = 0;
            while (wood >= 10)
            {
                wood = wood - 10;
                crafted++;
            }
            Puts("LoopTour: crafted " + crafted + ", wood left " + wood);

            // do-while: runs once before the first check.
            int attempts = 0;
            do
            {
                attempts++;
            } while (attempts < 3);
            Puts("LoopTour: attempts " + attempts);

            // continue and break.
            for (int n = 1; n <= 10; n++)
            {
                if (n % 2 == 0)
                {
                    continue;      // skip even numbers
                }
                if (n > 7)
                {
                    break;         // stop the whole loop
                }
                Puts("LoopTour: odd number " + n);
            }
        }

        [ChatCommand("count")]
        private void CountCommand(BasePlayer player, string command, string[] args)
        {
            int requested;
            if (args.Length == 0 || !int.TryParse(args[0], out requested) || requested < 1)
            {
                player.ChatMessage("Usage: /count <number>");
                return;
            }

            // The player decides the number, so we decide the limit.
            int count = requested;
            if (count > MaxCount)
            {
                count = MaxCount;
            }

            StringBuilder builder = new StringBuilder();
            for (int i = 1; i <= count; i++)
            {
                if (i > 1)
                {
                    builder.Append(", ");
                }
                builder.Append(i);
            }

            if (requested > count)
            {
                builder.Append(" (limited to " + MaxCount + ")");
            }

            player.ChatMessage(builder.ToString());
        }

        [ChatCommand("online")]
        private void OnlineCommand(BasePlayer player, string command, string[] args)
        {
            StringBuilder builder = new StringBuilder();
            int total = 0;

            foreach (BasePlayer other in BasePlayer.activePlayerList)
            {
                total++;
                if (total > MaxListed)
                {
                    continue;      // keep counting, stop listing
                }

                if (total > 1)
                {
                    builder.Append(", ");
                }
                builder.Append(other.displayName);
            }

            if (total > MaxListed)
            {
                builder.Append(" and " + (total - MaxListed) + " more");
            }

            player.ChatMessage("Online (" + total + "): " + builder.ToString());
        }
    }
}
