// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Globalization;
using System.Text;

namespace Oxide.Plugins
{
    [Info("String Tour", "Your Name", "1.0.0")]
    [Description("Shows how to build and clean up strings")]
    public class StringTour : RustPlugin
    {
        private const int MaxShoutLength = 80;

        private void OnServerInitialized()
        {
            string server = "Dev Server";
            int slots = 100;

            // Interpolation: values go straight into the text.
            Puts($"StringTour: {server} has {slots} slots.");

            // Escape sequences: \\ is one backslash, \" is one double quote.
            Puts("StringTour: plugin folder is C:\\rustserver\\oxide\\plugins");
            Puts("StringTour: she said \"hello\" to the raiders.");
        }

        [ChatCommand("greet")]
        private void GreetCommand(BasePlayer player, string command, string[] args)
        {
            string name = player.displayName;
            float health = player.health;

            // Interpolation with a format string: F0 means no digits after the point.
            player.ChatMessage($"Hello, {name}! Health: {health:F0}");

            // The same idea with numbered holes.
            player.ChatMessage(string.Format("You are {0} on {1}.", name, "Dev Server"));

            // For text meant for files or other programs, use the invariant culture.
            string forFile = health.ToString("F1", CultureInfo.InvariantCulture);
            Puts("StringTour: stored health text = " + forFile);
        }

        [ChatCommand("shout")]
        private void ShoutCommand(BasePlayer player, string command, string[] args)
        {
            if (args.Length == 0)
            {
                player.ChatMessage("Usage: /shout <text>");
                return;
            }

            // Join the typed words back into one sentence and remove outer spaces.
            string text = string.Join(" ", args).Trim();

            if (string.IsNullOrEmpty(text))
            {
                player.ChatMessage("There is nothing to shout.");
                return;
            }

            // Cut long text to the allowed length (naive code would skip this).
            if (text.Length > MaxShoutLength)
            {
                text = text.Substring(0, MaxShoutLength);
            }

            // Remove angle brackets so players cannot paste formatting tags.
            text = text.Replace("<", "").Replace(">", "");

            player.ChatMessage($"You shouted: {text.ToUpperInvariant()}");
        }

        [ChatCommand("report")]
        private void ReportCommand(BasePlayer player, string command, string[] args)
        {
            StringBuilder builder = new StringBuilder();
            builder.AppendLine("--- Report ---");
            builder.Append("Name: ").AppendLine(player.displayName);
            builder.Append("Id: ").AppendLine(player.UserIDString);

            bool wantsDetails = args.Length > 0 && args[0].Equals("details", StringComparison.OrdinalIgnoreCase);
            if (wantsDetails)
            {
                builder.AppendLine("Details were requested.");
            }

            player.ChatMessage(builder.ToString());
        }
    }
}
