// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// PermissionsTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: registering permissions, checking them in chat and console commands, and
// checking group membership.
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
// Grant a permission to a player or group from the server console:
//   Oxide:  oxide.grant user <name or id> permissionstemplate.use
//           oxide.grant group default permissionstemplate.use
//   Carbon: c.grant user <name or id> permissionstemplate.use
// Revoke with oxide.revoke (Carbon: c.revoke). Permission names are not case sensitive.

using System;

namespace Oxide.Plugins
{
    [Info("PermissionsTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: registers permissions and gates commands behind them.")]
    public class PermissionsTemplate : RustPlugin
    {
        // Permission names: lowercase plugin name, a dot, then the action. Oxide logs a warning
        // ("Missing plugin name prefix") when the prefix is missing.
        // CUSTOMIZE: rename the part after the dot and add more as needed.
        private const string PermUse = "permissionstemplate.use";
        private const string PermAdmin = "permissionstemplate.admin";

        // CUSTOMIZE: the name of a group that gets an extra command. Groups are created by the
        // server owner with oxide.group add <name>; this plugin never creates them.
        private const string VipGroup = "vip";

        private void Init()
        {
            // Register every permission once, in Init, before anything checks it.
            permission.RegisterPermission(PermUse, this);
            permission.RegisterPermission(PermAdmin, this);
        }

        // A reusable check. Keeping it in one place means every command behaves the same way.
        private bool HasUse(BasePlayer player)
        {
            return player != null && permission.UserHasPermission(player.UserIDString, PermUse);
        }

        // Anyone may ask what they can do. This command is not privileged.
        [ChatCommand("perm_status")]
        private void StatusCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            bool canUse = HasUse(player);
            bool isAdmin = permission.UserHasPermission(player.UserIDString, PermAdmin);

            // GroupExists protects us if the owner never created the group. UserHasGroup then tells
            // us whether this player is in it.
            bool isVip = permission.GroupExists(VipGroup) &&
                         permission.UserHasGroup(player.UserIDString, VipGroup);

            player.ChatMessage("use: " + canUse + ", admin: " + isAdmin + ", group " + VipGroup + ": " + isVip);
        }

        // A privileged command. The permission check is the first thing it does.
        [ChatCommand("perm_use")]
        private void UseCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!HasUse(player))
            {
                // Tell the player which permission is missing so they can ask an admin.
                player.ChatMessage("You need the " + PermUse + " permission.");
                return;
            }

            // CUSTOMIZE: the privileged action.
            player.ChatMessage("Permission accepted. Privileged action done.");
        }

        // An admin-only command that inspects another online player by name.
        [ChatCommand("perm_whois")]
        private void WhoisCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                player.ChatMessage("You need the " + PermAdmin + " permission.");
                return;
            }

            // Validate input: exactly one word, not too long.
            if (args.Length != 1 || args[0].Length < 2 || args[0].Length > 32)
            {
                player.ChatMessage("Usage: /perm_whois <part of a player name>");
                return;
            }

            BasePlayer target = FindOnlinePlayer(args[0]);
            if (target == null)
            {
                player.ChatMessage("No online player matches '" + args[0] + "'.");
                return;
            }

            bool targetUse = permission.UserHasPermission(target.UserIDString, PermUse);
            player.ChatMessage(target.displayName + " has " + PermUse + ": " + targetUse);
        }

        // Console version. Console commands also need a check. The server console and RCON have
        // no player; permission.UserHasPermission returns true for the id "server_console".
        [ConsoleCommand("permissionstemplate.check")]
        private void CheckConsoleCommand(ConsoleSystem.Arg arg)
        {
            BasePlayer caller = arg.Player(); // null when typed in the server console (confirm in your IDE)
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

            arg.ReplyWith("Registered permissions: " + PermUse + ", " + PermAdmin);
        }

        // Helper: finds the first online player whose name contains the text.
        private BasePlayer FindOnlinePlayer(string part)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate == null || string.IsNullOrEmpty(candidate.displayName)) continue;
                if (candidate.displayName.IndexOf(part, StringComparison.OrdinalIgnoreCase) >= 0)
                    return candidate;
            }
            return null;
        }
    }
}
