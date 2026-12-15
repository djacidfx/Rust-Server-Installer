// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("Inventory Tools", "WildCat Studio", "1.0.0")]
    [Description("Safe inventory commands: count, discard and a confirmed admin clear.")]
    public class InventoryTools : RustPlugin
    {
        private const string PermUse = "inventorytools.use";
        private const string PermAdmin = "inventorytools.admin";
        private const int MaxDiscardPerCommand = 1000;
        private const double ConfirmSeconds = 15.0;

        // Pending admin confirmations: admin id -> (target id, time asked)
        private readonly Dictionary<ulong, PendingClear> pending = new Dictionary<ulong, PendingClear>();

        private class PendingClear
        {
            public ulong TargetId;
            public DateTime AskedAt;
        }

        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
            permission.RegisterPermission(PermAdmin, this);
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            pending.Remove(player.userID);
        }

        private void Unload()
        {
            pending.Clear();
        }

        [ChatCommand("itemcount")]
        private void CmdItemCount(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use /itemcount.");
                return;
            }

            if (args == null || args.Length != 1)
            {
                player.ChatMessage("Usage: /itemcount <shortname>");
                return;
            }

            ItemDefinition definition = ItemManager.FindItemDefinition(args[0].ToLowerInvariant());
            if (definition == null)
            {
                player.ChatMessage("Unknown item shortname.");
                return;
            }

            int owned = player.inventory.GetAmount(definition.itemid);
            player.ChatMessage("You carry " + owned + " x " + args[0].ToLowerInvariant() + ".");
        }

        [ChatCommand("discard")]
        private void CmdDiscard(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use /discard.");
                return;
            }

            if (args == null || args.Length != 2)
            {
                player.ChatMessage("Usage: /discard <shortname> <amount>");
                return;
            }

            int amount;
            if (!int.TryParse(args[1], out amount) || amount < 1 || amount > MaxDiscardPerCommand)
            {
                player.ChatMessage("The amount must be a whole number from 1 to " + MaxDiscardPerCommand + ".");
                return;
            }

            ItemDefinition definition = ItemManager.FindItemDefinition(args[0].ToLowerInvariant());
            if (definition == null)
            {
                player.ChatMessage("Unknown item shortname.");
                return;
            }

            // Check first, then take. Never take more than the player really has.
            int owned = player.inventory.GetAmount(definition.itemid);
            if (owned < amount)
            {
                player.ChatMessage("You only carry " + owned + " of that item.");
                return;
            }

            player.inventory.Take(null, definition.itemid, amount);

            Puts(player.displayName + " (" + player.UserIDString + ") discarded " + amount + " x " + args[0].ToLowerInvariant());
            player.ChatMessage("Discarded " + amount + " x " + args[0].ToLowerInvariant() + ".");
        }

        [ChatCommand("clearinv")]
        private void CmdClearInv(BasePlayer admin, string command, string[] args)
        {
            if (admin == null) return;

            if (!permission.UserHasPermission(admin.UserIDString, PermAdmin))
            {
                admin.ChatMessage("You do not have permission to use /clearinv.");
                return;
            }

            if (args == null || args.Length == 0)
            {
                admin.ChatMessage("Usage: /clearinv <player name or id>");
                return;
            }

            BasePlayer target = FindSingleOnline(string.Join(" ", args).Trim());
            if (target == null)
            {
                admin.ChatMessage("Exactly one online player must match that text.");
                return;
            }

            if (!target.IsConnected || !target.IsAlive())
            {
                admin.ChatMessage("That player is not connected and alive.");
                return;
            }

            PendingClear request;
            bool confirmed = pending.TryGetValue(admin.userID, out request)
                && request.TargetId == target.userID
                && (DateTime.UtcNow - request.AskedAt).TotalSeconds <= ConfirmSeconds;

            if (!confirmed)
            {
                pending[admin.userID] = new PendingClear { TargetId = target.userID, AskedAt = DateTime.UtcNow };
                admin.ChatMessage("This will remove ALL items from " + target.displayName + ". Repeat the same command within " + (int)ConfirmSeconds + " seconds to confirm.");
                return;
            }

            pending.Remove(admin.userID);
            target.inventory.Strip();

            Puts(admin.displayName + " (" + admin.UserIDString + ") cleared the inventory of " + target.displayName + " (" + target.UserIDString + ")");
            admin.ChatMessage("Inventory cleared for " + target.displayName + ".");
        }

        private BasePlayer FindSingleOnline(string search)
        {
            if (string.IsNullOrWhiteSpace(search) || search.Length > 64) return null;

            BasePlayer found = null;
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate == null) continue;
                if (candidate.UserIDString == search) return candidate;

                string name = candidate.displayName;
                if (name != null && name.IndexOf(search, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    if (found != null) return null;
                    found = candidate;
                }
            }

            return found;
        }
    }
}
