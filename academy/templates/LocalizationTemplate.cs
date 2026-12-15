// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// LocalizationTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: player-facing messages stored in a language file instead of the source code,
// so server owners can reword or translate them without recompiling.
// Framework:    Oxide-style RustPlugin. Carbon also loads Oxide-style source plugins,
//               but this project has not verified that.
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// Search for "CUSTOMIZE:" to find every place you are expected to change.
//
// The English file is written on first load to oxide/lang/en/LocalizationTemplate.json
// (the Carbon folder is not verified by this project). To translate, copy it to
// oxide/lang/<code>/LocalizationTemplate.json (for example oxide/lang/fr/) and edit the values.
// Keep the keys and the {0} markers.
// Players get the server language unless a language was set for them.

using System;
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("LocalizationTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: all player messages come from a language file.")]
    public class LocalizationTemplate : RustPlugin
    {
        // Message keys as constants, so a typo is a compile error instead of a silent missing text.
        private const string MsgWelcome = "Welcome";
        private const string MsgUsage = "Usage";
        private const string MsgGreeting = "Greeting";
        private const string MsgNoPlayer = "NoPlayer";

        // Called by Oxide to learn the default (English) texts. If a key is missing from the
        // file the owner has, these defaults are added.
        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                // CUSTOMIZE: one entry per message. {0}, {1} are filled in by Msg().
                [MsgWelcome] = "Welcome, {0}! Type /greet <player> to say hello.",
                [MsgUsage] = "Usage: /greet <part of a player name>",
                [MsgGreeting] = "{0} says hello to {1}.",
                [MsgNoPlayer] = "No online player matches '{0}'."
            }, this, "en");
        }

        // One helper that every message goes through. userId selects the player's language.
        // Pass null for server-console output (it then uses the server language).
        private string Msg(string key, string userId = null, params object[] args)
        {
            string template = lang.GetMessage(key, this, userId);
            try
            {
                return args.Length == 0 ? template : string.Format(template, args);
            }
            catch (FormatException)
            {
                // A translator removed or mistyped a {0}. Show the raw text rather than crash.
                return template;
            }
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null || !player.IsConnected) return;
            player.ChatMessage(Msg(MsgWelcome, player.UserIDString, player.displayName));
        }

        [ChatCommand("greet")]
        private void GreetCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            if (args.Length != 1 || args[0].Length < 2 || args[0].Length > 32)
            {
                player.ChatMessage(Msg(MsgUsage, player.UserIDString));
                return;
            }

            BasePlayer target = null;
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate != null && candidate.displayName != null &&
                    candidate.displayName.IndexOf(args[0], StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    target = candidate;
                    break;
                }
            }

            if (target == null)
            {
                player.ChatMessage(Msg(MsgNoPlayer, player.UserIDString, args[0]));
                return;
            }

            // Each recipient gets the text in their own language.
            target.ChatMessage(Msg(MsgGreeting, target.UserIDString, player.displayName, target.displayName));
            player.ChatMessage(Msg(MsgGreeting, player.UserIDString, player.displayName, target.displayName));
        }

        // Developer log lines do not need localizing. Only text shown to players does.
        private void OnServerInitialized()
        {
            Puts("LocalizationTemplate is ready.");
        }
    }
}
