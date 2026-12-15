// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;

namespace Oxide.Plugins
{
    [Info("Role Setup", "WildCat Studio", "1.0.0")]
    [Description("Creates vip and moderator groups at startup and lets staff add players to vip.")]
    public class RoleSetup : RustPlugin
    {
        private const string ManagePermission = "rolesetup.manage";
        private const string VipGroup = "vip";
        private const string ModeratorGroup = "moderator";

        private void Init()
        {
            permission.RegisterPermission(ManagePermission, this);
        }

        // Safe to run on every start: each step checks before it changes anything.
        private void OnServerInitialized()
        {
            EnsureGroup(VipGroup, "VIP Player", 10);
            EnsureGroup(ModeratorGroup, "Moderator", 50);

            EnsureGroupPermission(VipGroup, "permissionbasics.use");
            EnsureGroupPermission(ModeratorGroup, "permissiondesk.manage");

            if (permission.GetGroupParent(ModeratorGroup) != VipGroup)
            {
                bool ok = permission.SetGroupParent(ModeratorGroup, VipGroup);
                Puts($"Parent of {ModeratorGroup} set to {VipGroup}: {ok}");
            }
        }

        private void EnsureGroup(string name, string title, int rank)
        {
            if (permission.GroupExists(name))
            {
                return;
            }

            bool created = permission.CreateGroup(name, title, rank);
            Puts($"Group {name} created: {created}");
        }

        private void EnsureGroupPermission(string group, string permissionName)
        {
            if (!permission.PermissionExists(permissionName))
            {
                PrintWarning($"Skipped {permissionName}: it is not registered (is its plugin loaded?).");
                return;
            }

            if (permission.GroupHasPermission(group, permissionName))
            {
                return;
            }

            permission.GrantGroupPermission(group, permissionName, this);
            Puts($"Granted {permissionName} to group {group}.");
        }

        [ChatCommand("roleadd")]
        private void CmdRoleAdd(BasePlayer player, string command, string[] args)
        {
            if (!CanManage(player))
            {
                return;
            }

            if (args == null || args.Length != 2)
            {
                player.ChatMessage("Usage: /roleadd <steamId> vip");
                return;
            }

            // Digits only: parsing and printing the number again must give back the same text.
            ulong parsedId;
            if (args[0].Length != 17 || !ulong.TryParse(args[0], out parsedId) || parsedId.ToString() != args[0])
            {
                player.ChatMessage("The Steam ID must be exactly 17 digits.");
                return;
            }

            // Only the vip group may be handed out in chat. Never admin, never moderator.
            if (!string.Equals(args[1], VipGroup, StringComparison.OrdinalIgnoreCase))
            {
                player.ChatMessage("Only the vip group can be added here.");
                return;
            }

            permission.AddUserGroup(args[0], VipGroup);
            player.ChatMessage($"Added {args[0]} to {VipGroup}.");
        }

        [ChatCommand("role")]
        private void CmdRole(BasePlayer player, string command, string[] args)
        {
            if (!CanManage(player))
            {
                return;
            }

            string targetId = (args != null && args.Length == 1) ? args[0] : player.UserIDString;
            string[] groups = permission.GetUserGroups(targetId);
            player.ChatMessage(groups.Length == 0
                ? $"{targetId} is in no groups."
                : $"{targetId}: {string.Join(", ", groups)}");
        }

        // Audit: Oxide documents this hook as a notification that a user was added to a group.
        private void OnUserGroupAdded(string playerId, string groupName)
        {
            Puts($"AUDIT group add: {playerId} -> {groupName}");
        }

        private bool CanManage(BasePlayer player)
        {
            if (player != null && permission.UserHasPermission(player.UserIDString, ManagePermission))
            {
                return true;
            }

            player?.ChatMessage("You do not have permission to use that command.");
            return false;
        }
    }
}
