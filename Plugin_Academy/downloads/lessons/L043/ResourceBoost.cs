// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("Resource Boost", "WildCat Studio", "1.0.0")]
    [Description("Multiplies selected gathered resources with a hard cap and logs finished crafts.")]
    public class ResourceBoost : RustPlugin
    {
        // How many times the base yield is multiplied.
        private const int Multiplier = 2;

        // Never hand out more than this many in one hit, whatever the multiplier.
        private const int MaxPerHit = 1000;

        // Short names of items that get the multiplier. Confirm names in game.
        private readonly HashSet<string> boosted = new HashSet<string>
        {
            "wood",
            "stones",
            "metal.ore"
        };

        // Runs when a tree or rock is about to give the player a resource.
        private object OnDispenserGather(ResourceDispenser dispenser, BasePlayer player, Item item)
        {
            if (player == null || item == null || item.info == null)
            {
                return null;
            }

            if (!boosted.Contains(item.info.shortname))
            {
                return null;
            }

            // Use long arithmetic so a large number cannot overflow an int.
            long boostedAmount = (long)item.amount * Multiplier;
            if (boostedAmount > MaxPerHit)
            {
                boostedAmount = MaxPerHit;
            }

            item.amount = (int)boostedAmount;

            // Returning null means "carry on": the game then gives the item as usual.
            return null;
        }

        // After a craft finishes: notification only, nothing can be cancelled here.
        private void OnItemCraftFinished(ItemCraftTask task, Item item, ItemCrafter crafter)
        {
            if (item == null || item.info == null)
            {
                return;
            }

            Puts($"Craft finished: {item.info.shortname} x{item.amount}.");
        }
    }
}
