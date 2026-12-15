// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("Item Grants", "WildCat Studio", "1.0.0")]
    [Description("Safe item grants: an admin command and a once-per-player starter pack.")]
    public class ItemGrants : RustPlugin
    {
        private const string PermAdmin = "itemgrants.admin";
        private const string PermStarter = "itemgrants.starter";
        private const string DataName = "ItemGrants";
        private const int HardMaxAmount = 10000;

        private Settings settings = new Settings();
        private StoredData data = new StoredData();

        private class StarterEntry
        {
            public string Shortname = "wood";
            public int Amount = 100;
        }

        private class Settings
        {
            // shortname -> largest amount an admin may grant in one command
            [JsonProperty(ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public Dictionary<string, int> AllowedItems = new Dictionary<string, int>
            {
                { "wood", 5000 },
                { "stones", 5000 },
                { "bandage", 20 }
            };

            [JsonProperty(ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<StarterEntry> StarterPack = new List<StarterEntry>
            {
                new StarterEntry { Shortname = "wood", Amount = 100 },
                new StarterEntry { Shortname = "bandage", Amount = 2 }
            };
        }

        private class StoredData
        {
            public List<ulong> StarterClaimed = new List<ulong>();
        }

        protected override void LoadDefaultConfig()
        {
            settings = new Settings();
            PrintWarning("Created default configuration.");
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(settings);
        }

        private void Init()
        {
            permission.RegisterPermission(PermAdmin, this);
            permission.RegisterPermission(PermStarter, this);
        }

        private void Loaded()
        {
            try
            {
                settings = Config.ReadObject<Settings>();
            }
            catch (Exception ex)
            {
                PrintWarning("Configuration could not be read, using defaults: " + ex.GetType().Name);
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                settings = new Settings();
            }

            if (settings == null) settings = new Settings();
            if (settings.AllowedItems == null) settings.AllowedItems = new Dictionary<string, int>();
            if (settings.StarterPack == null) settings.StarterPack = new List<StarterEntry>();

            // Clamp every amount an administrator could mistype.
            var keys = new List<string>(settings.AllowedItems.Keys);
            foreach (string key in keys)
            {
                int limit = settings.AllowedItems[key];
                if (limit < 1) limit = 1;
                if (limit > HardMaxAmount) limit = HardMaxAmount;
                settings.AllowedItems[key] = limit;
            }

            foreach (StarterEntry entry in settings.StarterPack)
            {
                if (entry == null) continue;
                if (entry.Amount < 1) entry.Amount = 1;
                if (entry.Amount > HardMaxAmount) entry.Amount = HardMaxAmount;
            }

            try
            {
                data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            }
            catch (Exception ex)
            {
                PrintWarning("Data file could not be read, starting empty: " + ex.GetType().Name);
                data = new StoredData();
            }

            if (data == null) data = new StoredData();
            if (data.StarterClaimed == null) data.StarterClaimed = new List<ulong>();
        }

        private void SaveData()
        {
            Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
        }

        [ChatCommand("grant")]
        private void CmdGrant(BasePlayer admin, string command, string[] args)
        {
            if (admin == null) return;

            if (!permission.UserHasPermission(admin.UserIDString, PermAdmin))
            {
                admin.ChatMessage("You do not have permission to use /grant.");
                return;
            }

            if (args == null || args.Length < 2)
            {
                admin.ChatMessage("Usage: /grant <player name or id> <shortname> [amount]");
                return;
            }

            string shortname = args[1].ToLowerInvariant();

            int limit;
            if (!settings.AllowedItems.TryGetValue(shortname, out limit))
            {
                admin.ChatMessage("That item is not on the allow-list.");
                return;
            }

            int amount = 1;
            if (args.Length >= 3 && !int.TryParse(args[2], out amount))
            {
                admin.ChatMessage("The amount must be a whole number.");
                return;
            }

            if (amount < 1 || amount > limit)
            {
                admin.ChatMessage("The amount must be between 1 and " + limit + " for this item.");
                return;
            }

            BasePlayer target = FindSingleOnline(args[0]);
            if (target == null)
            {
                admin.ChatMessage("Exactly one online player must match '" + args[0] + "'.");
                return;
            }

            if (!CanReceive(target))
            {
                admin.ChatMessage("That player cannot receive items right now.");
                return;
            }

            if (!Give(target, shortname, amount))
            {
                admin.ChatMessage("The item could not be created.");
                return;
            }

            Puts(admin.displayName + " (" + admin.UserIDString + ") granted " + amount + " x " + shortname + " to " + target.displayName + " (" + target.UserIDString + ")");
            admin.ChatMessage("Gave " + amount + " x " + shortname + " to " + target.displayName + ".");
        }

        [ChatCommand("starterpack")]
        private void CmdStarterPack(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            if (!permission.UserHasPermission(player.UserIDString, PermStarter))
            {
                player.ChatMessage("You do not have permission to claim the starter pack.");
                return;
            }

            if (!CanReceive(player))
            {
                player.ChatMessage("You cannot claim the pack right now.");
                return;
            }

            if (data.StarterClaimed.Contains(player.userID))
            {
                player.ChatMessage("You have already claimed the starter pack.");
                return;
            }

            // Record the claim and save BEFORE giving anything.
            data.StarterClaimed.Add(player.userID);
            SaveData();

            int given = 0;
            foreach (StarterEntry entry in settings.StarterPack)
            {
                if (entry == null || string.IsNullOrEmpty(entry.Shortname)) continue;
                if (Give(player, entry.Shortname.ToLowerInvariant(), entry.Amount)) given++;
            }

            Puts(player.displayName + " (" + player.UserIDString + ") claimed the starter pack (" + given + " item types)");
            player.ChatMessage("Starter pack claimed.");
        }

        private bool CanReceive(BasePlayer target)
        {
            if (target == null) return false;
            if (!target.IsConnected) return false;
            if (!target.IsAlive()) return false;
            if (target.IsSleeping()) return false;
            return true;
        }

        private bool Give(BasePlayer target, string shortname, int amount)
        {
            if (amount < 1 || amount > HardMaxAmount) return false;

            Item item = ItemManager.CreateByName(shortname, amount);
            if (item == null)
            {
                PrintWarning("Unknown item shortname in grant or config: " + shortname);
                return false;
            }

            target.GiveItem(item);
            return true;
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
                    if (found != null) return null; // more than one match
                    found = candidate;
                }
            }

            return found;
        }
    }
}
