[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P12 Daily rewards

Level: Intermediate · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

DailyRewards lets a player type `/daily` to receive a list of items from the configuration. A player can claim again only after the configured interval (24 hours by default). The claim time is stored in a data file, so it survives restarts and reloads.

The key lesson is ordering: the plugin writes the new claim time to disk first and only then creates the items. If the server stops between the two steps the player loses one reward, never gains two. If no item can be given the claim is handed back.

## Features

- Rewards read from the configuration; item shortnames and amounts are validated at start-up and invalid entries are skipped with a warning.
- Claim interval in hours, limited to between one minute and one year.
- Inventory-space check before the claim is consumed.
- `/daily status` shows the remaining time without claiming.
- If the data file cannot be read the plugin pauses claims instead of risking duplicates.
- English messages through the Lang API.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/daily` | Players with `dailyrewards.use` | Claims the reward if the interval has passed. |
| `/daily status` | Players with `dailyrewards.use` | Shows whether the reward is ready and how long is left. |
| `/dailyreset <SteamID>` | Players with `dailyrewards.admin` | Clears that player's timer so they can claim again. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `dailyrewards.use` | Allows claiming and checking status. |
| `dailyrewards.admin` | Allows `/dailyreset`. |

## Configuration

File: `oxide/config/DailyRewards.json` (Carbon: `carbon/configs/DailyRewards.json`). Generated defaults:

```json
{
  "Claim interval (hours)": 24.0,
  "Rewards": [
    { "Item shortname": "scrap", "Amount": 100 },
    { "Item shortname": "wood", "Amount": 500 }
  ]
}
```

| Setting | Meaning |
| --- | --- |
| `Claim interval (hours)` | Time between claims. Decimals are allowed (`0.5` is 30 minutes). Values below one minute are raised to one minute and values above 8760 (one year) are lowered to 8760. |
| `Rewards` | List of items. Each needs `Item shortname` (for example `scrap`) and `Amount` (1 to 100000). Shortnames are lower-cased and checked against the game's item list when the plugin starts. |

Data file: `oxide/data/DailyRewards.json` (Carbon: `carbon/data/`). See `DailyRewards.data.example.json`.

## Dependencies

None.

## Installation

1. Copy `DailyRewards.cs` to `oxide/plugins` (Carbon: `carbon/plugins`). Windows example: `C:\rustserver\oxide\plugins`; Ubuntu example: `/home/rust/server/oxide/plugins`.
2. Wait for the automatic load or run `oxide.reload DailyRewards` (Carbon: `c.reload DailyRewards`).
3. Edit `oxide/config/DailyRewards.json` and reload again to apply changes.
4. Grant permissions: `oxide.grant group default dailyrewards.use` and `oxide.grant user <SteamID> dailyrewards.admin` (Carbon: `c.grant ...`).
5. In game, type `/daily`.

## Customization

- Change what is given and how much in `Rewards`.
- Change the interval to a weekly reward with `168`.
- Give VIP groups a shorter interval: copy the plugin, rename the class and file, and change the permission prefix.
- Add a streak bonus by storing a streak counter in `ClaimRecord` and scaling `Amount`.
- Use `/dailyreset` from the server console by adding a `[ConsoleCommand]` wrapper.

## Expected behavior

If the plugin loads you should see warnings only for invalid reward entries. A permitted player typing `/daily` with free slots should receive each valid item and a confirmation message. A second `/daily` should say how long remains. After a server restart the timer should still apply. A player with a full inventory should be told how many slots are needed and keep their claim.

## Known limitations

- Free-slot checking counts main and belt slots only and assumes every reward needs its own slot; it can be stricter than necessary when items would stack.
- If another plugin fills the inventory between the check and the grant, what happens to the surplus items is not confirmed.
- The timer is measured against the server clock in UTC; a clock change can shorten or lengthen one interval (a backwards change is capped at one interval).
- Partial failure (some items granted, some not) keeps the claim consumed.
- There is no wipe handling; use `/dailyreset` or delete the data file after a wipe.
- Item skins and condition are not set.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here (all isolated in the region `Game-member isolation` of the code):

- `ItemManager.FindItemDefinition(string)` exists with a string overload and returns `null` for unknown names.
- `ItemManager.CreateByName(string, int)` and `BasePlayer.GiveItem(Item)` exist; behaviour of `GiveItem` on a full inventory is unknown.
- `ItemContainer.capacity` and `ItemContainer.itemList` exist as used.
- `BasePlayer.IsAlive()`, `IsSleeping()`, `IsConnected`, `ChatMessage` come from the game assemblies.
- Carbon behaviour of all of the above is not verified.


## Source files

### DailyRewards.config.example.json

```json
{
  "Claim interval (hours)": 24.0,
  "Rewards": [
    {
      "Item shortname": "scrap",
      "Amount": 100
    },
    {
      "Item shortname": "wood",
      "Amount": 500
    }
  ]
}
```

### DailyRewards.cs

```csharp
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
```

### DailyRewards.data.example.json

```json
{
  "Claims": {
    "76561198000000001": {
      "LastClaim": 1765886400,
      "TotalClaims": 5
    }
  }
}
```

Repository folder: [academy/projects/P12-DailyRewards](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P12-DailyRewards)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
