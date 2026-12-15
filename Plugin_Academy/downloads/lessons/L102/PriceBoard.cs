// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using System.Linq;

namespace Oxide.Plugins
{
    [Info("PriceBoard", "WildCat Studio", "1.0.0")]
    [Description("Teaches lambdas, delegates and LINQ with a small shop price list.")]
    public class PriceBoard : RustPlugin
    {
        private const string UsePermission = "priceboard.use";
        private const int MaxResults = 10;
        private const int DefaultMaxPrice = 50;
        private const float ReminderDelay = 5f;

        private class ShopItem
        {
            public string Name;
            public int Price;
            public bool InStock;
        }

        private readonly List<ShopItem> items = new List<ShopItem>();

        // Key: player ID text. Value: the timer that is waiting to send that player a reminder.
        private readonly Dictionary<string, Timer> reminders = new Dictionary<string, Timer>();

        // A delegate field: holds a lambda that takes a price and returns a price.
        private Func<int, int> saleRule = price => price * 90 / 100;

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);

            items.Add(new ShopItem { Name = "rope", Price = 15, InStock = true });
            items.Add(new ShopItem { Name = "lantern", Price = 30, InStock = true });
            items.Add(new ShopItem { Name = "toolbox", Price = 60, InStock = false });
            items.Add(new ShopItem { Name = "generator", Price = 120, InStock = true });
        }

        private void Unload()
        {
            // Stop any reminder that has not fired yet.
            foreach (Timer pending in reminders.Values)
            {
                pending.Destroy();
            }

            reminders.Clear();
        }

        [ChatCommand("cheap")]
        private void CheapCommand(BasePlayer player, string command, string[] args)
        {
            if (!HasUse(player))
            {
                return;
            }

            int maxPrice = DefaultMaxPrice;
            if (args.Length > 0 && (!int.TryParse(args[0], out maxPrice) || maxPrice < 1))
            {
                player.ChatMessage("Usage: /cheap [highest price]");
                return;
            }

            // Where keeps matches, OrderBy sorts, Take limits, Select builds text.
            string[] lines = items
                .Where(item => item.InStock && item.Price <= maxPrice)
                .OrderBy(item => item.Price)
                .Take(MaxResults)
                .Select(item => $"{item.Name} {saleRule(item.Price)}")
                .ToArray();

            if (lines.Length == 0)
            {
                player.ChatMessage("Nothing in stock at that price.");
                return;
            }

            player.ChatMessage("Sale prices: " + string.Join(", ", lines));
        }

        [ChatCommand("item")]
        private void ItemCommand(BasePlayer player, string command, string[] args)
        {
            if (!HasUse(player))
            {
                return;
            }

            if (args.Length == 0)
            {
                player.ChatMessage("Usage: /item <name>");
                return;
            }

            // FirstOrDefault returns null when nothing matches.
            ShopItem found = items.FirstOrDefault(item =>
                string.Equals(item.Name, args[0], StringComparison.OrdinalIgnoreCase));

            if (found == null)
            {
                player.ChatMessage("No such item.");
                return;
            }

            string stock = found.InStock ? "in stock" : "sold out";
            player.ChatMessage($"{found.Name}: {found.Price} (sale {saleRule(found.Price)}), {stock}");
        }

        [ChatCommand("stock")]
        private void StockCommand(BasePlayer player, string command, string[] args)
        {
            if (!HasUse(player))
            {
                return;
            }

            int inStock = items.Count(item => item.InStock);
            bool anySoldOut = items.Any(item => !item.InStock);
            player.ChatMessage($"{inStock} of {items.Count} items in stock. Sold out items: {(anySoldOut ? "yes" : "no")}.");
        }

        [ChatCommand("remind")]
        private void RemindCommand(BasePlayer player, string command, string[] args)
        {
            if (!HasUse(player))
            {
                return;
            }

            string id = player.UserIDString;
            if (reminders.ContainsKey(id))
            {
                player.ChatMessage("A reminder is already on its way.");
                return;
            }

            // The lambda captures 'player' and 'id'. It runs later on the main thread.
            reminders[id] = timer.Once(ReminderDelay, () =>
            {
                reminders.Remove(id);

                // The player may have left in the meantime.
                if (player != null && player.IsConnected)
                {
                    player.ChatMessage("Reminder: check /cheap for today's sale prices.");
                }
            });

            player.ChatMessage($"I will remind you in {ReminderDelay} seconds.");
        }

        private bool HasUse(BasePlayer player)
        {
            if (permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                return true;
            }

            player.ChatMessage("You do not have permission to use this command.");
            return false;
        }
    }
}
