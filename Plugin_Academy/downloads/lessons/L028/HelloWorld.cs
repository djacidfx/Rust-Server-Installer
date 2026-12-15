// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Text;

namespace Oxide.Plugins
{
    [Info("Hello World", "YourName", "1.0.0")]
    [Description("Answers /hello with a friendly greeting.")]
    public class HelloWorld : RustPlugin
    {
        // The longest name we are willing to repeat back to a player.
        private const int MaxNameLength = 20;

        [ChatCommand("hello")]
        private void HelloCommand(BasePlayer player, string command, string[] args)
        {
            // Start with the name the game already knows for this player.
            string name = player.displayName;

            // If the player typed a word after the command, use it instead.
            if (args.Length > 0)
            {
                string typed = CleanName(args[0]);
                if (typed.Length > 0)
                {
                    name = typed;
                }
            }

            player.ChatMessage("Hello, " + name + "! Welcome to the server.");
            Puts("Player " + player.displayName + " used /" + command);
        }

        // Keeps letters, digits, spaces and a few plain symbols. Drops everything else,
        // including the angle brackets used by chat formatting tags.
        private string CleanName(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return string.Empty;
            }

            StringBuilder builder = new StringBuilder();
            foreach (char letter in text)
            {
                if (builder.Length >= MaxNameLength)
                {
                    break;
                }

                if (char.IsLetterOrDigit(letter) || letter == '-' || letter == '_')
                {
                    builder.Append(letter);
                }
            }

            return builder.ToString();
        }
    }
}
