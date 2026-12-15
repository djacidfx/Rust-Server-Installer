// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// CommandsTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: chat commands and console commands, argument validation, a per-player
// cooldown and the difference between the two command kinds.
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
// Chat commands are typed by players with a leading slash (/say_hi). Console commands are typed
// in the F1 console or the server console (commandstemplate.status).

using System;
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("CommandsTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: chat and console commands with validated arguments and a cooldown.")]
    public class CommandsTemplate : RustPlugin
    {
        // CUSTOMIZE: seconds a player must wait between uses of /say_hi.
        private const int CooldownSeconds = 10;

        // CUSTOMIZE: longest name a player may ask us to repeat.
        private const int MaxNameLength = 24;

        // The permission that guards the console command. Permissions use the lowercase plugin name
        // as a prefix. See PermissionsTemplate.cs for the full pattern.
        private const string PermAdmin = "commandstemplate.admin";

        private void Init()
        {
            permission.RegisterPermission(PermAdmin, this);
        }

        // Remember when each player last used the command. The key is the player's Steam ID
        // as text (UserIDString); the value is the time of the last use in UTC.
        private readonly Dictionary<string, DateTime> lastUse = new Dictionary<string, DateTime>();

        // Chat command: /say_hi or /say_hi <name>
        // Command names are lowercase with underscores.
        [ChatCommand("say_hi")]
        private void SayHiCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            // 1. Cooldown check. TryGetValue is safe when the player has never used the command.
            DateTime last;
            if (lastUse.TryGetValue(player.UserIDString, out last))
            {
                double waited = (DateTime.UtcNow - last).TotalSeconds;
                if (waited < CooldownSeconds)
                {
                    int remaining = (int)Math.Ceiling(CooldownSeconds - waited);
                    player.ChatMessage("Please wait " + remaining + " more second(s).");
                    return;
                }
            }

            // 2. Argument validation. Players can type anything, including nothing.
            string target = player.displayName;
            if (args.Length > 0)
            {
                target = args[0].Trim();
                if (target.Length == 0 || target.Length > MaxNameLength)
                {
                    player.ChatMessage("Usage: /say_hi [name] (1 to " + MaxNameLength + " characters).");
                    return;
                }
            }

            // 3. Do the work, then record the use.
            lastUse[player.UserIDString] = DateTime.UtcNow;
            // CUSTOMIZE: the greeting text.
            player.ChatMessage("Hi, " + target + "!");
        }

        // Console command: typed in the F1 console by a player, or in the server console.
        // Its handler receives a ConsoleSystem.Arg instead of a player.
        // CUSTOMIZE: use your plugin name as a prefix so the command does not clash with others.
        [ConsoleCommand("commandstemplate.status")]
        private void StatusConsoleCommand(ConsoleSystem.Arg arg)
        {
            // arg.Player() is expected to be null when the command comes from the server console
            // or RCON. A player typing it in F1 gives a BasePlayer. Confirm in your IDE.
            BasePlayer caller = arg.Player();

            // Console commands can be run by anyone who can reach the console, so privileged
            // commands must check permission here. A caller without a player is refused below.
            if (caller == null)
            {
                // An unidentified caller (server console, RCON or anything unexpected) is never trusted.
                arg.ReplyWith("This command needs an identified caller.");
                return;
            }

            if (!permission.UserHasPermission(caller.UserIDString, PermAdmin))
            {
                arg.ReplyWith("You need the " + PermAdmin + " permission.");
                return;
            }

            arg.ReplyWith("CommandsTemplate: " + lastUse.Count + " player(s) have used /say_hi since load.");
        }

        // Housekeeping: forget a player's cooldown when they leave so the dictionary cannot grow
        // without limit over a long-running server.
        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            lastUse.Remove(player.UserIDString);
        }

        private void Unload()
        {
            lastUse.Clear();
        }
    }
}
