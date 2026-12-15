// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;

namespace Oxide.Plugins
{
    [Info("Enum Tour", "Your Name", "1.0.0")]
    [Description("Shows enums, const, static and readonly with player ranks")]
    public class EnumTour : RustPlugin
    {
        // An enum: a fixed list of named choices (each name is a number underneath).
        private enum Rank
        {
            Guest,       // 0
            Member,      // 1
            Veteran,     // 2
            Moderator    // 3
        }

        // Constants: fixed when the code is compiled.
        private const int MaxInputLength = 16;
        private const string ChatPrefix = "[Ranks] ";

        // static readonly: one shared value, set once when the plugin loads.
        private static readonly string[] Descriptions = new string[]
        {
            "Can chat and walk around.",
            "Can use the basic kit.",
            "Can use the veteran kit.",
            "Can help other players."
        };

        // A static field that changes. It must be cleared in Unload.
        private static string lastQuery;

        private void OnServerInitialized()
        {
            foreach (Rank rank in Enum.GetValues(typeof(Rank)))
            {
                Puts("EnumTour: " + rank + " = " + (int)rank);
            }

            Rank fromNumber = (Rank)2;
            Puts("EnumTour: number 2 is " + fromNumber);
        }

        private void Unload()
        {
            // Release static references so a reload starts clean.
            lastQuery = null;
        }

        // A static method: it uses no instance data, so it needs no plugin object.
        private static string Describe(Rank rank)
        {
            int index = (int)rank;
            if (index < 0 || index >= Descriptions.Length)
            {
                return "No description.";
            }
            return Descriptions[index];
        }

        [ChatCommand("rank")]
        private void RankCommand(BasePlayer player, string command, string[] args)
        {
            if (args.Length == 0)
            {
                player.ChatMessage(ChatPrefix + "Usage: /rank <guest|member|veteran|moderator>");
                return;
            }

            string text = args[0].Trim();
            if (text.Length == 0 || text.Length > MaxInputLength)
            {
                player.ChatMessage(ChatPrefix + "Please type a rank name.");
                return;
            }

            Rank rank;
            bool parsed = Enum.TryParse(text, true, out rank);

            // TryParse also accepts numbers such as "99" that are not real ranks.
            if (!parsed || !Enum.IsDefined(typeof(Rank), rank))
            {
                player.ChatMessage(ChatPrefix + "Unknown rank.");
                return;
            }

            lastQuery = rank.ToString();
            player.ChatMessage(ChatPrefix + rank + ": " + Describe(rank));
        }

        [ChatCommand("ranklast")]
        private void RankLastCommand(BasePlayer player, string command, string[] args)
        {
            string shown = lastQuery == null ? "nothing yet" : lastQuery;
            player.ChatMessage(ChatPrefix + "Last rank asked about: " + shown);
        }
    }
}
