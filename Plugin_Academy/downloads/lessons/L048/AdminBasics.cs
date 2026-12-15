// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
namespace Oxide.Plugins
{
    [Info("AdminBasics", "WildCat Studio", "1.0.0")]
    [Description("Two permission-protected admin chat commands.")]
    public class AdminBasics : RustPlugin
    {
        private const string PermHeal = "adminbasics.heal";
        private const string PermKick = "adminbasics.kick";
        private const string PermProtected = "adminbasics.protected";
        private const int MaxReasonLength = 60;

        private void Init()
        {
            permission.RegisterPermission(PermHeal, this);
            permission.RegisterPermission(PermKick, this);
            permission.RegisterPermission(PermProtected, this);
        }

        [ChatCommand("admin_heal")]
        private void CmdHeal(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermHeal))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            player.health = player.MaxHealth();
            player.ChatMessage("You were healed.");
            Puts("AUDIT " + player.UserIDString + " used /" + command);
        }

        [ChatCommand("admin_kick")]
        private void CmdKick(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermKick))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (args == null || args.Length < 1)
            {
                player.ChatMessage("Usage: /admin_kick <SteamID> [reason]");
                return;
            }

            ulong targetId;
            if (!ulong.TryParse(args[0], out targetId))
            {
                player.ChatMessage("The first argument must be a SteamID (digits only).");
                return;
            }

            BasePlayer target = FindActivePlayer(targetId);
            if (target == null)
            {
                player.ChatMessage("No connected player has that SteamID.");
                return;
            }

            if (target == player)
            {
                player.ChatMessage("You cannot kick yourself.");
                return;
            }

            if (permission.UserHasPermission(target.UserIDString, PermProtected))
            {
                player.ChatMessage("That player is protected and cannot be kicked.");
                return;
            }

            string reason = "Removed by staff";
            if (args.Length > 1)
            {
                reason = string.Join(" ", args, 1, args.Length - 1);
                if (reason.Length > MaxReasonLength)
                {
                    reason = reason.Substring(0, MaxReasonLength);
                }
            }

            target.Kick(reason);
            player.ChatMessage("Kicked " + target.UserIDString + ".");
            Puts("AUDIT " + player.UserIDString + " kicked " + target.UserIDString);
        }

        private BasePlayer FindActivePlayer(ulong id)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate.userID == id)
                {
                    return candidate;
                }
            }
            return null;
        }
    }
}
