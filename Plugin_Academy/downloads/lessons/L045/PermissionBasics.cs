// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
namespace Oxide.Plugins
{
    [Info("Permission Basics", "WildCat Studio", "1.0.0")]
    [Description("Registers two permissions and gates two chat commands behind them.")]
    public class PermissionBasics : RustPlugin
    {
        // Convention: lower-case plugin name, a dot, then the action.
        private const string UsePermission = "permissionbasics.use";
        private const string AdminPermission = "permissionbasics.admin";

        private int usesSinceLoad;

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
            permission.RegisterPermission(AdminPermission, this);
        }

        private void OnServerInitialized()
        {
            // PermissionExists(name, owner) reports whether the registration took effect.
            Puts($"{UsePermission} registered: {permission.PermissionExists(UsePermission, this)}");
            Puts($"{AdminPermission} registered: {permission.PermissionExists(AdminPermission, this)}");
        }

        [ChatCommand("perks")]
        private void CmdPerks(BasePlayer player, string command, string[] args)
        {
            if (!HasPermission(player, UsePermission))
            {
                player.ChatMessage("You do not have permission to use /perks.");
                return;
            }

            usesSinceLoad++;
            player.ChatMessage($"Perks unlocked. /perks has been used {usesSinceLoad} times since the plugin loaded.");
        }

        [ChatCommand("perksreset")]
        private void CmdPerksReset(BasePlayer player, string command, string[] args)
        {
            if (!HasPermission(player, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use /perksreset.");
                return;
            }

            usesSinceLoad = 0;
            player.ChatMessage("The counter was reset.");
            Puts($"{player.displayName} reset the perks counter.");
        }

        // One place to ask the permission system, so every command checks the same way.
        private bool HasPermission(BasePlayer player, string permissionName)
        {
            return player != null && permission.UserHasPermission(player.UserIDString, permissionName);
        }
    }
}
