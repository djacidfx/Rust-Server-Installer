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
    [Info("DailyRewards", "WildCat Studio", "1.0.0")]
    [Description("Daily item reward with a saved cooldown, a streak bonus and a safe claim order.")]
    public class DailyRewards : RustPlugin
    {
        private const string PermUse = "dailyrewards.use";
        private const string PermAdmin = "dailyrewards.admin";
        private const string DataName = "DailyRewards";
        private const int HardMaxAmount = 10000;

        private PluginConfig _config;
        private StoredData _data;
        private bool _ready;

        private class RewardItem
        {
            [JsonProperty("Item shortname")]
            public string Shortname = "wood";

            [JsonProperty("Amount")]
            public int Amount = 500;
        }

        private class PluginConfig
        {
            [JsonProperty("Cooldown in hours (1 to 720)")]
            public int CooldownHours = 24;

            [JsonProperty("Streak continues if the next claim is within this many hours")]
            public int StreakWindowHours = 48;

            [JsonProperty("Extra percent per streak day")]
            public int BonusPercentPerDay = 10;

            [JsonProperty("Maximum streak days that count for the bonus")]
            public int MaxBonusDays = 6;

            [JsonProperty("Reward items", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<RewardItem> Items = new List<RewardItem>
            {
                new RewardItem { Shortname = "wood", Amount = 500 },
                new RewardItem { Shortname = "scrap", Amount = 20 }
            };
        }

        private class PlayerClaim
        {
            public long LastClaimUnix;
            public int Streak;
            public int TotalClaims;
        }

        private class StoredData
        {
            public Dictionary<string, PlayerClaim> Players = new Dictionary<string, PlayerClaim>();
        }

        protected override void LoadDefaultConfig()
        {
            _config = new PluginConfig();
        }

        protected override void SaveConfig()
        {
            if (_config != null)
            {
                Config.WriteObject(_config, true);
            }
        }

        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
            permission.RegisterPermission(PermAdmin, this);
        }

        private void Loaded()
        {
            try
            {
                _config = Config.ReadObject<PluginConfig>();
                if (_config == null)
                {
                    throw new InvalidOperationException("The configuration file was empty.");
                }
            }
            catch (Exception ex)
            {
                PrintWarning("Could not read the configuration, using defaults: " + ex.GetType().Name);
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                LoadDefaultConfig();
                SaveConfig();
            }

            ValidateConfig();

            try
            {
                _data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
                _ready = _data != null && _data.Players != null;
            }
            catch (Exception ex)
            {
                // Do NOT start with empty data: that would give every player a free claim.
                PrintError("Claim data could not be read, claims are disabled until it is fixed: " + ex.GetType().Name);
                _ready = false;
            }
        }

        private void ValidateConfig()
        {
            _config.CooldownHours = Math.Max(1, Math.Min(720, _config.CooldownHours));
            _config.StreakWindowHours = Math.Max(_config.CooldownHours, _config.StreakWindowHours);
            _config.BonusPercentPerDay = Math.Max(0, Math.Min(100, _config.BonusPercentPerDay));
            _config.MaxBonusDays = Math.Max(0, Math.Min(30, _config.MaxBonusDays));

            if (_config.Items == null)
            {
                _config.Items = new List<RewardItem>();
            }

            foreach (RewardItem item in _config.Items)
            {
                if (item.Amount < 0)
                {
                    item.Amount = 0;
                }

                if (item.Amount > HardMaxAmount)
                {
                    PrintWarning("Amount for " + item.Shortname + " was above " + HardMaxAmount + "; using " + HardMaxAmount + ".");
                    item.Amount = HardMaxAmount;
                }
            }
        }

        [ChatCommand("reward")]
        private void CmdReward(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to claim a reward.");
                return;
            }

            if (!_ready)
            {
                player.ChatMessage("Rewards are temporarily unavailable. Please tell an administrator.");
                return;
            }

            string id = player.UserIDString;
            long now = UnixNow();
            long cooldown = _config.CooldownHours * 3600L;

            PlayerClaim claim;
            bool known = _data.Players.TryGetValue(id, out claim);
            if (!known)
            {
                claim = new PlayerClaim();
            }

            long elapsed = now - claim.LastClaimUnix;
            if (known && elapsed < cooldown)
            {
                // A negative value means the saved time is in the future (the clock moved back).
                long remaining = elapsed < 0 ? cooldown : cooldown - elapsed;
                player.ChatMessage("You can claim again in " + FormatSpan(remaining) + ".");
                return;
            }

            // --- Check and record in one uninterrupted step, BEFORE granting. ---
            PlayerClaim previous = known
                ? new PlayerClaim { LastClaimUnix = claim.LastClaimUnix, Streak = claim.Streak, TotalClaims = claim.TotalClaims }
                : null;

            bool continuesStreak = known && elapsed <= _config.StreakWindowHours * 3600L;
            claim.Streak = continuesStreak ? claim.Streak + 1 : 1;
            claim.TotalClaims++;
            claim.LastClaimUnix = now;
            _data.Players[id] = claim;
            SaveData();

            int granted = GrantRewards(player, claim.Streak);
            if (granted == 0)
            {
                // Nothing could be given: undo the record so the player loses nothing.
                if (previous == null)
                {
                    _data.Players.Remove(id);
                }
                else
                {
                    _data.Players[id] = previous;
                }

                SaveData();
                PrintWarning("No reward item could be created for " + id + ". Check the item shortnames in the configuration.");
                player.ChatMessage("The reward could not be given. Your claim was not used.");
                return;
            }

            Puts("Reward granted to " + id + " (streak " + claim.Streak + ", " + granted + " item types).");
            player.ChatMessage("Reward claimed! Streak: " + claim.Streak + " day(s).");
        }

        [ChatCommand("reward_reset")]
        private void CmdRewardReset(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            ulong parsed;
            if (!_ready || args.Length != 1 || !ulong.TryParse(args[0], out parsed))
            {
                player.ChatMessage("Usage: /reward_reset <steamid>");
                return;
            }

            string id = parsed.ToString();
            if (_data.Players.Remove(id))
            {
                SaveData();
                Puts(player.displayName + " reset the reward record of " + id + ".");
                player.ChatMessage("Reward record cleared for " + id + ".");
            }
            else
            {
                player.ChatMessage("No record was stored for " + id + ".");
            }
        }

        private int GrantRewards(BasePlayer player, int streak)
        {
            int bonusDays = Math.Min(Math.Max(streak - 1, 0), _config.MaxBonusDays);
            int percent = 100 + bonusDays * _config.BonusPercentPerDay;
            int granted = 0;

            foreach (RewardItem entry in _config.Items)
            {
                if (entry == null || string.IsNullOrWhiteSpace(entry.Shortname) || entry.Amount <= 0)
                {
                    continue;
                }

                long scaled = (long)entry.Amount * percent / 100;
                int amount = (int)Math.Min(scaled, HardMaxAmount);

                Item item = ItemManager.CreateByName(entry.Shortname.Trim(), amount);
                if (item == null)
                {
                    PrintWarning("Unknown item shortname in configuration: " + entry.Shortname);
                    continue;
                }

                player.GiveItem(item);
                granted++;
            }

            return granted;
        }

        private void SaveData()
        {
            Interface.Oxide.DataFileSystem.WriteObject(DataName, _data, true);
        }

        private static long UnixNow()
        {
            return (long)(DateTime.UtcNow - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalSeconds;
        }

        private static string FormatSpan(long seconds)
        {
            TimeSpan span = TimeSpan.FromSeconds(seconds);
            return (int)span.TotalHours + "h " + span.Minutes + "m";
        }
    }
}
