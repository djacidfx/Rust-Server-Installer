// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;

namespace Oxide.Plugins
{
    [Info("Permission Desk", "WildCat Studio", "1.0.0")]
    [Description("Lets a trusted staff member grant or revoke a short allow-list of permissions.")]
    public class PermissionDesk : RustPlugin
    {
        private const string ManagePermission = "permissiondesk.manage";

        // The ONLY permissions this desk may hand out or take back.
        private static readonly string[] Grantable =
        {
            "permissionbasics.use",
            "permissionbasics.vip"
        };

        private void Init()
        {
            permission.RegisterPermission(ManagePermission, this);
        }

        [ChatCommand("deskgrant")]
        private void CmdGrant(BasePlayer player, string command, string[] args)
        {
            if (!TryPrepare(player, args, "deskgrant", out string targetId, out string permissionName))
            {
                return;
            }

            permission.GrantUserPermission(targetId, permissionName, this);
            player.ChatMessage($"Granted {permissionName} to {targetId}.");
        }

        [ChatCommand("deskrevoke")]
        private void CmdRevoke(BasePlayer player, string command, string[] args)
        {
            if (!TryPrepare(player, args, "deskrevoke", out string targetId, out string permissionName))
            {
                return;
            }

            permission.RevokeUserPermission(targetId, permissionName);
            player.ChatMessage($"Revoked {permissionName} from {targetId}.");
        }

        // Audit: Oxide documents these hooks as notifications about permission changes.
        private void OnUserPermissionGranted(string playerId, string permissionName)
        {
            Puts($"AUDIT grant: {permissionName} -> {playerId}");
        }

        private void OnUserPermissionRevoked(string playerId, string permissionName)
        {
            Puts($"AUDIT revoke: {permissionName} <- {playerId}");
        }

        // Shared checks for both commands. Returns true only when every check passed.
        private bool TryPrepare(BasePlayer player, string[] args, string commandName, out string targetId, out string permissionName)
        {
            targetId = null;
            permissionName = null;

            if (player == null || !permission.UserHasPermission(player.UserIDString, ManagePermission))
            {
                player?.ChatMessage("You do not have permission to use /" + commandName + ".");
                return false;
            }

            if (args == null || args.Length != 2)
            {
                player.ChatMessage("Usage: /" + commandName + " <steamId> <permission>");
                return false;
            }

            // Digits only: parsing and printing the number again must give back the same 17 characters.
            // (ulong.TryParse alone would also accept a leading plus sign or spaces.)
            ulong parsedId;
            if (args[0].Length != 17 || !ulong.TryParse(args[0], out parsedId) || parsedId.ToString() != args[0])
            {
                player.ChatMessage("The Steam ID must be exactly 17 digits.");
                return false;
            }

            string requested = args[1];
            if (!IsGrantable(requested) || !permission.PermissionExists(requested))
            {
                player.ChatMessage("That permission cannot be changed here.");
                return false;
            }

            targetId = args[0];
            permissionName = requested;
            return true;
        }

        private static bool IsGrantable(string name)
        {
            foreach (string allowed in Grantable)
            {
                if (string.Equals(allowed, name, StringComparison.OrdinalIgnoreCase))
                {
                    return true;
                }
            }

            return false;
        }
    }
}
