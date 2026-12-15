// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("SafeKit", "WildCat Studio", "1.0.0")]
    [Description("Teaching example: guarded item commands with a permission, validation, a cooldown and a one-time claim")]
    public class SafeKit : RustPlugin
    {
        private const string UsePermission = "safekit.use";
        private const string ClaimPermission = "safekit.claim";
        private const string DataName = "SafeKit";

        private class StoredData
        {
            public List<string> Claimed = new List<string>();
        }

        private StoredData data = new StoredData();
        private bool dataHealthy;
        private readonly HashSet<string> claimed = new HashSet<string>();
        private readonly Dictionary<string, float> lastUse = new Dictionary<string, float>();
        private readonly HashSet<string> allowedItems = new HashSet<string>();
        private int cooldownSeconds = 30;
        private int maxAmount = 20;
        private int claimAmount = 5;
        private string claimItem = "apple";
        private Timer pruneTimer;

        protected override void LoadDefaultConfig()
        {
            Config["CooldownSeconds"] = 30;
            Config["MaxAmount"] = 20;
            Config["AllowedItems"] = "apple,bandage,wood";
            Config["ClaimItem"] = "apple";
            Config["ClaimAmount"] = 5;
        }

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
            permission.RegisterPermission(ClaimPermission, this);
        }

        private void Loaded()
        {
            cooldownSeconds = ReadInt("CooldownSeconds", 30, 0, 3600);
            maxAmount = ReadInt("MaxAmount", 20, 1, 1000);
            claimAmount = ReadInt("ClaimAmount", 5, 1, 1000);

            allowedItems.Clear();
            string rawList = Config["AllowedItems"] as string;
            if (!string.IsNullOrEmpty(rawList))
            {
                foreach (string part in rawList.Split(','))
                {
                    string name = part.Trim().ToLowerInvariant();
                    if (name.Length > 0)
                    {
                        allowedItems.Add(name);
                    }
                }
            }

            string rawClaim = Config["ClaimItem"] as string;
            claimItem = string.IsNullOrEmpty(rawClaim) ? "apple" : rawClaim.Trim().ToLowerInvariant();
            if (!allowedItems.Contains(claimItem))
            {
                PrintWarning("ClaimItem is not in AllowedItems. Claims are disabled until this is fixed.");
                claimItem = string.Empty;
            }

            LoadData();
            pruneTimer = timer.Every(300f, PruneCooldowns);
        }

        private void Unload()
        {
            if (dataHealthy)
            {
                SaveData();
            }
            timer.Destroy(ref pruneTimer);
            lastUse.Clear();
            claimed.Clear();
            allowedItems.Clear();
        }

        private int ReadInt(string key, int fallback, int min, int max)
        {
            object raw = Config[key];
            if (raw == null)
            {
                PrintWarning($"Config key {key} is missing, using {fallback}.");
                return fallback;
            }

            int value;
            try
            {
                value = Convert.ToInt32(raw);
            }
            catch (Exception)
            {
                PrintWarning($"Config key {key} is not a whole number, using {fallback}.");
                return fallback;
            }

            if (value < min || value > max)
            {
                PrintWarning($"Config key {key} must be between {min} and {max}, using {fallback}.");
                return fallback;
            }
            return value;
        }

        private void LoadData()
        {
            try
            {
                data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
                if (data == null)
                {
                    data = new StoredData();
                }
                dataHealthy = true;
            }
            catch (Exception ex)
            {
                // Fail closed: if we cannot trust the record of who already claimed, refuse claims.
                dataHealthy = false;
                data = new StoredData();
                PrintWarning($"Could not read the data file ({ex.GetType().Name}). Claims are disabled until it is repaired.");
            }

            claimed.Clear();
            foreach (string id in data.Claimed)
            {
                claimed.Add(id);
            }
        }

        private void SaveData()
        {
            data.Claimed = new List<string>(claimed);
            Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
        }

        private void PruneCooldowns()
        {
            float now = UnityEngine.Time.realtimeSinceStartup;
            List<string> stale = new List<string>();
            foreach (KeyValuePair<string, float> pair in lastUse)
            {
                if (now - pair.Value > cooldownSeconds)
                {
                    stale.Add(pair.Key);
                }
            }
            foreach (string id in stale)
            {
                lastUse.Remove(id);
            }
        }

        [ChatCommand("safekit")]
        private void CmdSafeKit(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }

            // Threat 1: permission check, by the stable id string, on this path.
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            // Threat 2: validate the shape of the input before using any of it.
            if (args == null || args.Length != 2)
            {
                player.ChatMessage("Usage: /safekit <item> <amount>");
                return;
            }

            string shortname = args[0].Trim().ToLowerInvariant();
            if (shortname.Length > 40 || !allowedItems.Contains(shortname))
            {
                player.ChatMessage("That item is not available.");
                return;
            }

            int amount;
            if (!int.TryParse(args[1], out amount) || amount < 1 || amount > maxAmount)
            {
                player.ChatMessage($"The amount must be a whole number from 1 to {maxAmount}.");
                return;
            }

            // Threat 4: a per-player cooldown, kept across disconnects.
            string id = player.UserIDString;
            float now = UnityEngine.Time.realtimeSinceStartup;
            float last;
            if (lastUse.TryGetValue(id, out last) && now - last < cooldownSeconds)
            {
                int wait = (int)Math.Ceiling(cooldownSeconds - (now - last));
                player.ChatMessage($"Please wait {wait} more seconds.");
                return;
            }

            Item item = ItemManager.CreateByName(shortname, amount);
            if (item == null)
            {
                PrintWarning($"Could not create item {shortname}. Check the AllowedItems list.");
                player.ChatMessage("That item could not be created.");
                return;
            }

            // Only start the cooldown once the grant is really happening.
            lastUse[id] = now;
            player.GiveItem(item);
            Puts($"{id} received {amount} x {shortname} from /safekit.");
        }

        [ChatCommand("safeclaim")]
        private void CmdClaim(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }

            if (!permission.UserHasPermission(player.UserIDString, ClaimPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (!dataHealthy || claimItem.Length == 0)
            {
                player.ChatMessage("Claims are unavailable right now. Please tell an administrator.");
                return;
            }

            string id = player.UserIDString;

            // Threat 5: record the claim BEFORE giving the reward, and save it at once.
            if (!claimed.Add(id))
            {
                player.ChatMessage("You have already claimed your reward.");
                return;
            }

            Item item = ItemManager.CreateByName(claimItem, claimAmount);
            if (item == null)
            {
                // Threat 10 in miniature: undo the record if the reward could not be created.
                claimed.Remove(id);
                PrintWarning($"Could not create the claim item {claimItem}.");
                player.ChatMessage("The reward could not be created. Please tell an administrator.");
                return;
            }

            SaveData();
            player.GiveItem(item);
            Puts($"{id} claimed the one-time reward.");
        }
    }
}
