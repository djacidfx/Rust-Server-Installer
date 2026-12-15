// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// DailyRewards - P12 of the Rust Plugin Academy (WildCat Studio, unofficial).
// Framework: Oxide RustPlugin. Carbon runs Oxide-style plugins; this project has not verified that.
// Status: source-reviewed only. Not compiled, not executed on a Rust server, not runtime-qualified.
//
// What it does: a player types /daily and receives the configured items, once per interval
// (24 hours by default). The time of the claim is written to disk BEFORE the items are given,
// so a crash, a reload or a double-typed command cannot hand out the reward twice.

using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("DailyRewards", "WildCat Studio", "1.0.0")]
    [Description("Claim configured items once per interval, with claim times saved before items are granted.")]
    public class DailyRewards : RustPlugin
    {
        #region Constants and fields

        private const string PermUse = "dailyrewards.use";
        private const string PermAdmin = "dailyrewards.admin";
        private const string DataName = "DailyRewards";
        private const int MaxAmountPerReward = 100000; // sanity limit on a single stack in the config

        private Configuration config;
        private StoredData data;
        private bool dataSafeToSave = true;
        private bool dirty;

        // Rewards that passed validation at start-up. Only these are ever given.
        private readonly List<RewardEntry> validRewards = new List<RewardEntry>();

        // Players whose claim is being processed right now (extra guard against re-entry).
        private readonly HashSet<string> claimsInProgress = new HashSet<string>();

        #endregion

        #region Configuration

        private class RewardEntry
        {
            // Item shortnames look like "scrap" or "wood". They are checked when the plugin starts.
            [JsonProperty("Item shortname")]
            public string Shortname = "scrap";

            [JsonProperty("Amount")]
            public int Amount = 100;
        }

        private class Configuration
        {
            // CUSTOMIZE: hours between two claims. 24 means once per day.
            [JsonProperty("Claim interval (hours)")]
            public double IntervalHours = 24;

            // CUSTOMIZE: the items a player receives. Add, remove or change entries.
            [JsonProperty("Rewards")]
            public List<RewardEntry> Rewards = new List<RewardEntry>
            {
                new RewardEntry { Shortname = "scrap", Amount = 100 },
                new RewardEntry { Shortname = "wood", Amount = 500 }
            };
        }

        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();
            try
            {
                config = Config.ReadObject<Configuration>();
                if (config == null) throw new Exception("Configuration file was empty.");
                if (config.Rewards == null) config.Rewards = new List<RewardEntry>();
            }
            catch (Exception ex)
            {
                PrintWarning("Configuration could not be read (" + ex.GetType().Name + "). Using defaults.");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                LoadDefaultConfig();
            }

            // Keep the interval between one minute and one year. A value that is not a number resets to 24 hours.
            if (double.IsNaN(config.IntervalHours)) config.IntervalHours = 24.0;
            if (config.IntervalHours < 1.0 / 60.0) config.IntervalHours = 1.0 / 60.0;
            if (config.IntervalHours > 8760.0) config.IntervalHours = 8760.0;
            SaveConfig();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        #endregion

        #region Data

        private class ClaimRecord
        {
            public long LastClaim;   // Unix seconds, UTC; 0 = never claimed
            public int TotalClaims;
        }

        private class StoredData
        {
            public Dictionary<string, ClaimRecord> Claims = new Dictionary<string, ClaimRecord>();
        }

        private void LoadData()
        {
            try
            {
                data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
                if (data == null || data.Claims == null) data = new StoredData();
            }
            catch (Exception ex)
            {
                // Without a readable file we cannot prove who already claimed, so claims are paused.
                PrintError("Data file could not be read: " + ex.GetType().Name + ". Claims are paused and the file will not be overwritten.");
                data = new StoredData();
                dataSafeToSave = false;
            }
        }

        // Writes now, even if the dirty flag is false when force is true.
        private bool SaveData(bool force = false)
        {
            if (data == null || !dataSafeToSave) return false;
            if (!dirty && !force) return true;
            try
            {
                Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
            }
            catch (Exception ex)
            {
                PrintError("Data file could not be written: " + ex.GetType().Name);
                return false;
            }
            dirty = false;
            return true;
        }

        private static long Now()
        {
            return DateTimeOffset.UtcNow.ToUnixTimeSeconds();
        }

        private long IntervalSeconds()
        {
            return (long)Math.Round(config.IntervalHours * 3600.0);
        }

        // Seconds left before the player may claim again; 0 or less means "now".
        private long SecondsRemaining(ClaimRecord record, long now)
        {
            if (record == null || record.LastClaim <= 0) return 0;
            long remaining = record.LastClaim + IntervalSeconds() - now;
            // If the server clock moved backwards the stored time may be in the future: cap it.
            if (remaining > IntervalSeconds()) remaining = IntervalSeconds();
            return remaining;
        }

        #endregion

        #region Localization

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to use this command.",
                ["NotReady"] = "Your next reward is ready in {0}.",
                ["Ready"] = "Your reward is ready. Type /daily to claim it.",
                ["NeedSpace"] = "You need at least {0} free inventory slots. Make space and try again.",
                ["Claimed"] = "Daily reward claimed: {0} item type(s). Come back in {1}.",
                ["ClaimFailed"] = "The reward could not be given. Your claim was not used.",
                ["Paused"] = "Daily rewards are paused. Please tell a server admin.",
                ["Dead"] = "You cannot claim while dead or asleep.",
                ["ResetUsage"] = "Usage: /dailyreset <SteamID>",
                ["ResetDone"] = "Claim timer for {0} was cleared.",
                ["NoRecord"] = "No record found."
            }, this, "en");
        }

        private string Msg(string key, string userId, params object[] args)
        {
            string template = lang.GetMessage(key, this, userId);
            return args.Length == 0 ? template : string.Format(template, args);
        }

        private void Reply(BasePlayer player, string key, params object[] args)
        {
            if (player == null || !player.IsConnected) return;
            player.ChatMessage(Msg(key, player.UserIDString, args));
        }

        #endregion

        #region Lifecycle

        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
            permission.RegisterPermission(PermAdmin, this);
        }

        private void OnServerInitialized()
        {
            LoadData();
            ValidateRewards();
        }

        private void OnServerSave()
        {
            SaveData();
        }

        private void Unload()
        {
            SaveData();
            claimsInProgress.Clear();
        }

        // Copies only the usable config entries into validRewards and warns about the rest.
        private void ValidateRewards()
        {
            validRewards.Clear();
            foreach (RewardEntry entry in config.Rewards)
            {
                if (entry == null || string.IsNullOrWhiteSpace(entry.Shortname))
                {
                    PrintWarning("Skipping a reward with no item shortname.");
                    continue;
                }
                string shortname = entry.Shortname.Trim().ToLowerInvariant();
                if (entry.Amount < 1 || entry.Amount > MaxAmountPerReward)
                {
                    PrintWarning("Skipping '" + shortname + "': Amount must be between 1 and " + MaxAmountPerReward + ".");
                    continue;
                }
                if (!ItemExists(shortname))
                {
                    PrintWarning("Skipping '" + shortname + "': no item with that shortname.");
                    continue;
                }
                validRewards.Add(new RewardEntry { Shortname = shortname, Amount = entry.Amount });
            }
            if (validRewards.Count == 0) PrintWarning("No valid rewards are configured. /daily will do nothing.");
        }

        #endregion

        #region Commands

        [ChatCommand("daily")]
        private void CmdDaily(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                Reply(player, "NoPermission");
                return;
            }
            if (data == null || !dataSafeToSave || validRewards.Count == 0)
            {
                Reply(player, "Paused");
                return;
            }

            string id = player.UserIDString;
            long now = Now();
            ClaimRecord record;
            data.Claims.TryGetValue(id, out record);

            // "/daily status" only reports the timer.
            if (args.Length > 0 && string.Equals(args[0], "status", StringComparison.OrdinalIgnoreCase))
            {
                long left = SecondsRemaining(record, now);
                if (left > 0) Reply(player, "NotReady", FormatDuration(left));
                else Reply(player, "Ready");
                return;
            }

            if (!player.IsConnected || !player.IsAlive() || player.IsSleeping())
            {
                Reply(player, "Dead");
                return;
            }

            long remaining = SecondsRemaining(record, now);
            if (remaining > 0)
            {
                Reply(player, "NotReady", FormatDuration(remaining));
                return;
            }

            if (FreeSlots(player) < validRewards.Count)
            {
                Reply(player, "NeedSpace", validRewards.Count);
                return;
            }

            if (!claimsInProgress.Add(id)) return; // already being processed
            try
            {
                // STEP 1: record the claim and save it BEFORE any item is created.
                long previousClaim = record != null ? record.LastClaim : 0;
                int previousTotal = record != null ? record.TotalClaims : 0;
                if (record == null)
                {
                    record = new ClaimRecord();
                    data.Claims[id] = record;
                }
                record.LastClaim = now;
                record.TotalClaims = previousTotal + 1;
                dirty = true;
                if (!SaveData(true))
                {
                    Reply(player, "Paused");
                    return;
                }

                // STEP 2: only now grant the items.
                int given = 0;
                foreach (RewardEntry reward in validRewards)
                {
                    if (GiveReward(player, reward.Shortname, reward.Amount)) given++;
                }

                // STEP 3: if nothing could be given, return the claim so the player can retry.
                if (given == 0)
                {
                    record.LastClaim = previousClaim;
                    record.TotalClaims = previousTotal;
                    dirty = true;
                    SaveData(true);
                    Reply(player, "ClaimFailed");
                    return;
                }

                Reply(player, "Claimed", given, FormatDuration(IntervalSeconds()));
            }
            finally
            {
                claimsInProgress.Remove(id);
            }
        }

        [ChatCommand("dailyreset")]
        private void CmdDailyReset(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                Reply(player, "NoPermission");
                return;
            }
            ulong parsed;
            if (args.Length != 1 || args[0].Length != 17 || !ulong.TryParse(args[0], out parsed))
            {
                Reply(player, "ResetUsage");
                return;
            }
            if (data != null && data.Claims.Remove(args[0]))
            {
                dirty = true;
                SaveData(true);
                Reply(player, "ResetDone", args[0]);
            }
            else
            {
                Reply(player, "NoRecord");
            }
        }

        #endregion

        #region Helpers

        private static string FormatDuration(long seconds)
        {
            if (seconds < 0) seconds = 0;
            long hours = seconds / 3600;
            long minutes = (seconds % 3600) / 60;
            if (hours > 0) return hours + "h " + minutes + "m";
            if (minutes > 0) return minutes + "m";
            return seconds + "s";
        }

        #endregion

        #region Game-member isolation (everything below needs checking in your IDE)

        // UNVERIFIED: ItemManager.FindItemDefinition(string shortname). The sources used for this project confirm the method name
        // but not the string overload or that it returns null for an unknown name. Confirm both.
        private bool ItemExists(string shortname)
        {
            return ItemManager.FindItemDefinition(shortname) != null;
        }

        // UNVERIFIED: ItemManager.CreateByName(string, int) returning null for an unknown name, and
        // BasePlayer.GiveItem(Item). Confirm what GiveItem does when the inventory is full (we avoid it
        // by checking FreeSlots first, but another plugin could fill the inventory in between).
        private bool GiveReward(BasePlayer player, string shortname, int amount)
        {
            Item item = ItemManager.CreateByName(shortname, amount);
            if (item == null) return false;
            player.GiveItem(item);
            return true;
        }

        // UNVERIFIED: player.inventory.containerMain / containerBelt exist (confirmed in the sources used for this project) but
        // their .capacity and .itemList members are not. Confirm them. Clothing slots are ignored.
        private int FreeSlots(BasePlayer player)
        {
            int free = 0;
            free += player.inventory.containerMain.capacity - player.inventory.containerMain.itemList.Count;
            free += player.inventory.containerBelt.capacity - player.inventory.containerBelt.itemList.Count;
            return free;
        }

        #endregion
    }
}
