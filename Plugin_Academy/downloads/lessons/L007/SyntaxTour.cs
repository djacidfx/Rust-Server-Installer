// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// The two slashes start a comment. The compiler ignores everything to the end of the line.
// This file is a complete plugin. Read it from top to bottom.

namespace Oxide.Plugins
{
    /* A comment can also use slash-star and star-slash
       and then span as many lines as you like. */

    [Info("Syntax Tour", "Your Name", "1.0.0")]
    [Description("Shows the basic parts of a C# plugin file")]
    public class SyntaxTour : RustPlugin
    {
        // Init is a hook: Oxide calls it once, early, when the plugin loads.
        private void Init()
        {
            Puts("SyntaxTour: Init ran.");
        }

        // OnServerInitialized runs when the server is ready (and after a reload).
        private void OnServerInitialized()
        {
            Puts("SyntaxTour: the server is ready.");
            Puts("SyntaxTour: type /tour in chat to try the command.");
        }

        // A chat command. The attribute above the method tells Oxide the command name.
        [ChatCommand("tour")]
        private void TourCommand(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("Hello, " + player.displayName + "! This message came from C#.");
        }
    }
}
