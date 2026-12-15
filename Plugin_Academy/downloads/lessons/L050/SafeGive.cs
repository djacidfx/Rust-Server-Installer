// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using System.Globalization;

namespace Oxide.Plugins
{
    [Info("SafeGive", "WildCat Studio", "1.0.0")]
    [Description("Gives allow-listed items to one clearly identified player, with every argument validated.")]
    public class SafeGive : RustPlugin
    {
        private const string PermUse = "safegive.use";
        private const int MinAmount = 1;
        private const int MaxAmount = 1000;
        private const long MaxPerCallerTotal = 5000;
        private const int MinPartialLength = 3;
        private const int MaxCandidatesShown = 5;

        private static readonly HashSet<string> AllowedItems =
            new HashSet<string>(StringComparer.OrdinalIgnoreCase) { "wood", "stones", "metal.fragments", "scrap" };

        private readonly Dictionary<string, long> givenByCaller = new Dictionary<string, long>();

        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
        }

        [ChatCommand("safe_give")]
        private void CmdGive(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (args == null || args.Length < 2 || args.Length > 3)
            {
                player.ChatMessage("Usage: /safe_give <SteamID or name> <item> [amount]");
                return;
            }

            string itemName = args[1].ToLowerInvariant();
            if (!AllowedItems.Contains(itemName))
            {
                player.ChatMessage("That item is not on the allowed list: " + string.Join(", ", new List<string>(AllowedItems).ToArray()));
                return;
            }

            int amount = 1;
            if (args.Length == 3)
            {
                if (!int.TryParse(args[2], NumberStyles.None, CultureInfo.InvariantCulture, out amount))
                {
                    player.ChatMessage("The amount must be a whole number made of digits only.");
                    return;
                }
            }

            if (amount < MinAmount || amount > MaxAmount)
            {
                player.ChatMessage("The amount must be between " + MinAmount + " and " + MaxAmount + ".");
                return;
            }

            string error;
            BasePlayer target = ResolveTarget(args[0], out error);
            if (target == null)
            {
                player.ChatMessage(error);
                return;
            }

            long already;
            givenByCaller.TryGetValue(player.UserIDString, out already);
            if (already + (long)amount > MaxPerCallerTotal)
            {
                player.ChatMessage("This would pass your limit for this session (" + MaxPerCallerTotal + ").");
                return;
            }

            var item = ItemManager.CreateByName(itemName, amount);
            if (item == null)
            {
                player.ChatMessage("The game does not know that item.");
                return;
            }

            target.GiveItem(item);
            givenByCaller[player.UserIDString] = already + amount;

            player.ChatMessage("Gave " + amount + " x " + itemName + " to " + target.UserIDString + ".");
            Puts("AUDIT " + player.UserIDString + " gave " + amount + " " + itemName + " to " + target.UserIDString);
        }

        private BasePlayer ResolveTarget(string text, out string error)
        {
            error = null;

            ulong id;
            if (ulong.TryParse(text, NumberStyles.None, CultureInfo.InvariantCulture, out id))
            {
                foreach (BasePlayer candidate in BasePlayer.activePlayerList)
                {
                    if (candidate.userID == id)
                    {
                        return candidate;
                    }
                }
                error = "No connected player has that SteamID.";
                return null;
            }

            List<BasePlayer> exact = new List<BasePlayer>();
            List<BasePlayer> partial = new List<BasePlayer>();
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                string name = candidate.displayName ?? string.Empty;
                if (string.Equals(name, text, StringComparison.OrdinalIgnoreCase))
                {
                    exact.Add(candidate);
                }
                else if (text.Length >= MinPartialLength && name.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    partial.Add(candidate);
                }
            }

            if (exact.Count == 1)
            {
                return exact[0];
            }

            List<BasePlayer> pool = exact.Count > 1 ? exact : partial;
            if (pool.Count == 1)
            {
                return pool[0];
            }

            if (pool.Count == 0)
            {
                error = text.Length < MinPartialLength
                    ? "Use a SteamID, an exact name, or at least " + MinPartialLength + " letters of a name."
                    : "No connected player matches that name.";
                return null;
            }

            List<string> shown = new List<string>();
            for (int i = 0; i < pool.Count && i < MaxCandidatesShown; i++)
            {
                shown.Add(pool[i].UserIDString + " (" + SafeName(pool[i]) + ")");
            }
            error = "More than one player matches. Use a SteamID: " + string.Join(", ", shown.ToArray());
            return null;
        }

        private static string SafeName(BasePlayer player)
        {
            string name = player.displayName ?? "unknown";
            name = name.Replace("<", string.Empty);
            return name.Length > 20 ? name.Substring(0, 20) : name;
        }
    }
}
