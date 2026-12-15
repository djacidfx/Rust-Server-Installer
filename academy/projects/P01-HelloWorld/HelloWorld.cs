// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// HelloWorld - the smallest useful Rust server plugin.
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an unofficial community project and is not affiliated with Facepunch Studios.
//
// What it does: a player with the permission "helloworld.use" types /hello
// in chat and gets a friendly greeting. An optional word after the command
// (for example /hello Sam) is cleaned and used as the name.

using System.Text;

namespace Oxide.Plugins
{
    // [Info] tells the framework the plugin title, author and version.
    // The version must look like 1.0.0 (three numbers separated by dots).
    [Info("Hello World", "WildCat Studio", "1.0.0")]
    [Description("Greets players who type /hello, if they have permission.")]
    public class HelloWorld : RustPlugin
    {
        // The permission that allows /hello. It must start with the lower-case
        // plugin name followed by a dot, or Oxide logs a warning.
        private const string UsePermission = "helloworld.use";

        // CUSTOMIZE: the longest name we will repeat back to a player.
        private const int MaxNameLength = 20;

        // Init runs once when the plugin loads. We register the permission here.
        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        // This method runs when a player types /hello in chat.
        // "player" is the person who typed it; "args" holds the words after the command.
        [ChatCommand("hello")]
        private void HelloCommand(BasePlayer player, string command, string[] args)
        {
            // A player can be null in unusual situations, so check first.
            if (player == null)
            {
                return;
            }

            // Only players with the permission may use the command.
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use /hello.");
                return;
            }

            // Start with the name the game already knows for this player.
            string name = CleanName(player.displayName);

            // If the player typed a word after /hello, use that instead.
            // args.Length is how many words were typed after the command.
            if (args != null && args.Length > 0)
            {
                string typed = CleanName(args[0]);
                if (typed.Length > 0)
                {
                    name = typed;
                }
            }

            // If both names were empty after cleaning, fall back to a plain word.
            if (name.Length == 0)
            {
                name = "friend";
            }

            // CUSTOMIZE: change the greeting text here.
            player.ChatMessage("Hello, " + name + "! Welcome to the server.");

            // Write a line in the server console so the owner can see the command was used.
            Puts("Player " + CleanName(player.displayName) + " used /" + command);
        }

        // Keeps only letters, digits, hyphens and underscores, and limits the length.
        // This removes angle brackets, which chat uses for colour tags, so a player
        // cannot sneak formatting into a message that others may read.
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
