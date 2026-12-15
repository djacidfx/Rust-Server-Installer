// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
namespace Oxide.Plugins
{
    [Info("Return Patterns", "WildCat Studio", "1.0.0")]
    [Description("Shows the three hook return patterns behind one admin toggle.")]
    public class ReturnPatterns : RustPlugin
    {
        private const string AdminPermission = "returnpatterns.admin";
        private const int LockedWoodStack = 500;

        private bool locked;

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
        }

        [ChatCommand("rplock")]
        private void CmdLock(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            locked = !locked;
            player.ChatMessage(locked ? "Restrictions are ON." : "Restrictions are OFF.");
        }

        // Pattern 1: any non-null return cancels. Null means "no opinion".
        private object CanMountEntity(BasePlayer player, BaseMountable entity)
        {
            if (!locked)
            {
                return null;
            }

            if (player != null)
            {
                player.ChatMessage("Mounting is disabled right now.");
            }

            return false;
        }

        // Pattern 2: a bool is honoured. Only deny when we mean it; never return true here
        // without a reason, because true forces "allow" over other plugins' denials.
        private object CanWearItem(PlayerInventory inventory, Item item, int targetSlot, BasePlayer player)
        {
            if (!locked || item == null || item.info == null)
            {
                return null;
            }

            if (item.info.shortname == "hazmatsuit")
            {
                return false;
            }

            return null;
        }

        // Pattern 3: an int replaces the maximum stack size. HOT hook: keep it tiny.
        private object OnMaxStackable(Item item)
        {
            if (!locked || item == null || item.info == null)
            {
                return null;
            }

            if (item.info.shortname == "wood")
            {
                return LockedWoodStack;
            }

            return null;
        }
    }
}
