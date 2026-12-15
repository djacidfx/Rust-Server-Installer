[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P13 Starter kits

Level: Intermediate · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

StarterKits gives server owners named kits made of items. Each kit has its own permission, so you decide which groups may claim which kit. A kit with cooldown `0` can be claimed once per wipe; any other cooldown is in seconds.

The plugin checks permission, player state, cooldown and free inventory space before it records the claim. The claim is saved before the items are created, and handed back if nothing could be given.

## Features

- Any number of kits defined in the configuration, validated at start-up.
- One permission per kit: `starterkits.kit.<name>` (for example `starterkits.kit.starter`).
- Once-per-wipe or cooldown behaviour per kit.
- Inventory-space check so items are not lost.
- Claims cleared automatically by the `OnNewSave` hook and manually by `/kitreset`.
- English messages through the Lang API.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/kit` | Any player | Lists the kits the player has permission for. |
| `/kit <name>` | Players with `starterkits.kit.<name>` | Claims that kit if the claim rules allow it. |
| `/kitreset <SteamID>` | Players with `starterkits.admin` | Clears that player's claims. |
| `/kitreset all` | Players with `starterkits.admin` | Clears every claim (use after a wipe). |

## Permissions

| Permission | Purpose |
| --- | --- |
| `starterkits.kit.<name>` | Registered once for each valid kit in the configuration. Allows claiming that kit. |
| `starterkits.admin` | Allows `/kitreset`. |

## Configuration

File: `oxide/config/StarterKits.json` (Carbon: `carbon/configs/StarterKits.json`). Generated defaults:

```json
{
  "Kits": {
    "starter": {
      "Cooldown seconds (0 = once per wipe)": 0,
      "Items": [
        { "Item shortname": "wood", "Amount": 1000 },
        { "Item shortname": "stones", "Amount": 500 },
        { "Item shortname": "bandage", "Amount": 5 }
      ]
    },
    "daily_supplies": {
      "Cooldown seconds (0 = once per wipe)": 86400,
      "Items": [
        { "Item shortname": "scrap", "Amount": 50 }
      ]
    }
  }
}
```

| Setting | Meaning |
| --- | --- |
| Kit key (`starter`) | The kit name. Use only `a-z`, `0-9` and `_`, up to 24 characters. It becomes part of the permission. |
| `Cooldown seconds (0 = once per wipe)` | `0` for one claim per wipe, otherwise seconds between claims. Negative values reject the kit. |
| `Items` | 1 to 24 entries with `Item shortname` and `Amount` (1 to 100000). Shortnames are checked against the game's item list; one bad item rejects the whole kit and a warning names it. |

Data file: `oxide/data/StarterKits.json` (Carbon: `carbon/data/`). See `StarterKits.data.example.json`.

## Dependencies

None.

## Installation

1. Copy `StarterKits.cs` to `oxide/plugins` (Carbon: `carbon/plugins`). Windows example: `C:\rustserver\oxide\plugins`; Ubuntu example: `/home/rust/server/oxide/plugins`.
2. Wait for the automatic load or run `oxide.reload StarterKits` (Carbon: `c.reload StarterKits`).
3. Read the console line `Loaded N kit(s).` and fix any warnings in the configuration, then reload.
4. Grant kit permissions: `oxide.grant group default starterkits.kit.starter` and `oxide.grant group vip starterkits.kit.daily_supplies`; admins: `oxide.grant user <SteamID> starterkits.admin` (Carbon: `c.grant ...`).
5. In game, type `/kit` then `/kit starter`.

## Customization

- Add kits and items in the configuration; permissions appear after the next reload.
- Change a kit from once-per-wipe to hourly by setting `3600`.
- Give a kit automatically on first spawn: move the claim steps out of `CmdKit` into their own method, then call it from `OnPlayerRespawned` (a hook listed in the Oxide hook documentation). Check the timing of that hook on your build first.
- Add clothing or weapons by adding their shortnames. Equipping items into wear or belt slots is not implemented.
- Add a second language through the Lang API.

## Expected behavior

If the plugin loads you should see `Loaded N kit(s).`. A player with the right permission typing `/kit starter` should receive each item and a confirmation. A repeated claim of a once-per-wipe kit should say it was already claimed. A player without the permission should be refused before any claim is recorded. With a nearly full inventory the plugin should name how many free slots are needed and keep the claim unused.

## Known limitations

- Free-slot counting uses main and belt slots, one slot per item entry; it ignores stacking and the clothing slots.
- Items are given with the game's own add-to-inventory call; where an item lands (belt, main) is the game's choice.
- Wipe detection relies on `OnNewSave`; if the hook runs before the plugin is loaded, claims are not cleared and an admin must run `/kitreset all`.
- A kit with one invalid item is rejected completely.
- Weapons spawn without attachments or ammo; skins and condition are not set.
- Partial failure keeps the claim consumed.
- Permissions for removed kits stay registered until the plugin is reloaded or the server restarted.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here (isolated in the region `Game-member isolation` of the code):

- `ItemManager.FindItemDefinition(string)` returns `null` for unknown names.
- `ItemManager.CreateByName(string, int)` and `BasePlayer.GiveItem(Item)` exist and behave as assumed, including with a full inventory.
- `ItemContainer.capacity` and `ItemContainer.itemList` exist as used.
- `BasePlayer.IsAlive()`, `IsSleeping()`, `IsConnected` and `ChatMessage` come from the game assemblies.
- Timing of `OnNewSave` relative to plugin load after a wipe (hook name and parameter are from the Oxide hook documentation).
- Carbon behaviour of all of the above is not verified.


## Source files

### StarterKits.config.example.json

```json
{
  "Kits": {
    "starter": {
      "Cooldown seconds (0 = once per wipe)": 0,
      "Items": [
        { "Item shortname": "wood", "Amount": 1000 },
        { "Item shortname": "stones", "Amount": 500 },
        { "Item shortname": "bandage", "Amount": 5 }
      ]
    },
    "daily_supplies": {
      "Cooldown seconds (0 = once per wipe)": 86400,
      "Items": [
        { "Item shortname": "scrap", "Amount": 50 }
      ]
    }
  }
}
```

### StarterKits.cs

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// StarterKits - P13 of the Rust Plugin Academy (WildCat Studio, unofficial).
// Framework: Oxide RustPlugin. Carbon runs Oxide-style plugins; this project has not verified that.
// Status: source-reviewed only. Not compiled, not executed on a Rust server, not runtime-qualified.
//
// What it does: server owners define kits in the configuration. Every kit has its own permission
// (starterkits.kit.<name>). A player with that permission can claim the kit with /kit <name>, once per
// wipe (cooldown 0) or once per cooldown. A kit is refused when the inventory has too little space.

using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("StarterKits", "WildCat Studio", "1.0.0")]
    [Description("Permission-gated item kits claimed once per wipe or per cooldown.")]
    public class StarterKits : RustPlugin
    {
        #region Constants and fields

        private const string PermAdmin = "starterkits.admin";
        private const string PermKitPrefix = "starterkits.kit."; // the full permission is this + the kit name
        private const string DataName = "StarterKits";
        private const int MaxAmountPerItem = 100000;
        private const int MaxItemsPerKit = 24;

        private Configuration config;
        private StoredData data;
        private bool dataSafeToSave = true;
        private bool dirty;

        // Kits that passed validation, keyed by lower-case name.
        private readonly Dictionary<string, KitDefinition> activeKits = new Dictionary<string, KitDefinition>();
        private readonly HashSet<string> claimsInProgress = new HashSet<string>();

        #endregion

        #region Configuration

        private class KitItem
        {
            [JsonProperty("Item shortname")]
            public string Shortname = "wood";

            [JsonProperty("Amount")]
            public int Amount = 100;
        }

        private class KitDefinition
        {
            // CUSTOMIZE: 0 means the kit can be claimed once per wipe. Any other number is a cooldown in seconds.
            [JsonProperty("Cooldown seconds (0 = once per wipe)")]
            public int CooldownSeconds = 0;

            [JsonProperty("Items")]
            public List<KitItem> Items = new List<KitItem>();
        }

        private class Configuration
        {
            // CUSTOMIZE: kit names use only a-z, 0-9 and underscore (1 to 24 characters).
            [JsonProperty("Kits")]
            public Dictionary<string, KitDefinition> Kits = new Dictionary<string, KitDefinition>
            {
                ["starter"] = new KitDefinition
                {
                    CooldownSeconds = 0,
                    Items = new List<KitItem>
                    {
                        new KitItem { Shortname = "wood", Amount = 1000 },
                        new KitItem { Shortname = "stones", Amount = 500 },
                        new KitItem { Shortname = "bandage", Amount = 5 }
                    }
                },
                ["daily_supplies"] = new KitDefinition
                {
                    CooldownSeconds = 86400,
                    Items = new List<KitItem>
                    {
                        new KitItem { Shortname = "scrap", Amount = 50 }
                    }
                }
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
                if (config.Kits == null) config.Kits = new Dictionary<string, KitDefinition>();
            }
            catch (Exception ex)
            {
                PrintWarning("Configuration could not be read (" + ex.GetType().Name + "). Using defaults.");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                LoadDefaultConfig();
            }
            SaveConfig();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        #endregion

        #region Data

        private class StoredData
        {
            // player id -> kit name -> Unix seconds of the last claim
            public Dictionary<string, Dictionary<string, long>> Claims = new Dictionary<string, Dictionary<string, long>>();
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
                PrintError("Data file could not be read: " + ex.GetType().Name + ". Kits are paused and the file will not be overwritten.");
                data = new StoredData();
                dataSafeToSave = false;
            }
        }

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

        private long LastClaim(string userId, string kit)
        {
            Dictionary<string, long> perKit;
            long value;
            if (data.Claims.TryGetValue(userId, out perKit) && perKit.TryGetValue(kit, out value)) return value;
            return 0;
        }

        private void SetLastClaim(string userId, string kit, long value)
        {
            Dictionary<string, long> perKit;
            if (!data.Claims.TryGetValue(userId, out perKit))
            {
                perKit = new Dictionary<string, long>();
                data.Claims[userId] = perKit;
            }
            if (value <= 0) perKit.Remove(kit);
            else perKit[kit] = value;
            dirty = true;
        }

        #endregion

        #region Localization

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to use this command.",
                ["NoKitPermission"] = "You may not use the kit '{0}'.",
                ["UnknownKit"] = "There is no kit called '{0}'.",
                ["NoKits"] = "You have no kits available.",
                ["ListHeader"] = "Your kits: {0}",
                ["UsageKit"] = "Usage: /kit <name>",
                ["AlreadyClaimed"] = "You already claimed '{0}' this wipe.",
                ["NotReady"] = "Kit '{0}' is ready again in {1}.",
                ["NeedSpace"] = "You need at least {0} free inventory slots for '{1}'.",
                ["Dead"] = "You cannot claim a kit while dead or asleep.",
                ["Claimed"] = "Kit '{0}' received ({1} item type(s)).",
                ["ClaimFailed"] = "The kit could not be given. Your claim was not used.",
                ["Paused"] = "Kits are paused. Please tell a server admin.",
                ["ResetUsage"] = "Usage: /kitreset <SteamID|all>",
                ["ResetDone"] = "Claims cleared for {0}.",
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
            permission.RegisterPermission(PermAdmin, this);
        }

        private void OnServerInitialized()
        {
            LoadData();
            BuildKits();
        }

        // Signature as documented for Oxide: void OnNewSave(string strFilename). Fires when a new save is created (wipe).
        // UNVERIFIED: whether the hook can run before this plugin has loaded after a wipe. If it does, use
        // /kitreset all after the wipe instead.
        private void OnNewSave(string filename)
        {
            if (data == null) LoadData();
            if (data == null || !dataSafeToSave) return;
            data.Claims.Clear();
            dirty = true;
            SaveData(true);
            Puts("New save detected: all kit claims were cleared.");
        }

        private void OnServerSave()
        {
            SaveData();
        }

        private void Unload()
        {
            SaveData();
            claimsInProgress.Clear();
            activeKits.Clear();
        }

        // Validates every configured kit, registers its permission and stores the usable ones.
        private void BuildKits()
        {
            activeKits.Clear();
            foreach (KeyValuePair<string, KitDefinition> pair in config.Kits)
            {
                string name = (pair.Key ?? "").Trim().ToLowerInvariant();
                KitDefinition kit = pair.Value;
                if (!IsValidKitName(name))
                {
                    PrintWarning("Skipping kit '" + pair.Key + "': use only a-z, 0-9 and underscore, 1 to 24 characters.");
                    continue;
                }
                if (kit == null || kit.Items == null || kit.Items.Count == 0 || kit.Items.Count > MaxItemsPerKit)
                {
                    PrintWarning("Skipping kit '" + name + "': it needs between 1 and " + MaxItemsPerKit + " items.");
                    continue;
                }
                if (kit.CooldownSeconds < 0)
                {
                    PrintWarning("Skipping kit '" + name + "': cooldown cannot be negative.");
                    continue;
                }

                KitDefinition clean = new KitDefinition { CooldownSeconds = kit.CooldownSeconds, Items = new List<KitItem>() };
                bool ok = true;
                foreach (KitItem item in kit.Items)
                {
                    string shortname = item == null || item.Shortname == null ? "" : item.Shortname.Trim().ToLowerInvariant();
                    if (item == null || item.Amount < 1 || item.Amount > MaxAmountPerItem || !ItemExists(shortname))
                    {
                        PrintWarning("Skipping kit '" + name + "': invalid item '" + shortname + "'.");
                        ok = false;
                        break;
                    }
                    clean.Items.Add(new KitItem { Shortname = shortname, Amount = item.Amount });
                }
                if (!ok) continue;

                activeKits[name] = clean;
                permission.RegisterPermission(PermKitPrefix + name, this);
            }
            Puts("Loaded " + activeKits.Count + " kit(s).");
        }

        private static bool IsValidKitName(string name)
        {
            if (string.IsNullOrEmpty(name) || name.Length > 24) return false;
            foreach (char c in name)
            {
                bool allowed = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_';
                if (!allowed) return false;
            }
            return true;
        }

        #endregion

        #region Commands

        [ChatCommand("kit")]
        private void CmdKit(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (data == null || !dataSafeToSave)
            {
                Reply(player, "Paused");
                return;
            }

            // /kit with no argument lists the kits this player may use.
            if (args.Length == 0)
            {
                List<string> mine = new List<string>();
                foreach (string name in activeKits.Keys)
                {
                    if (permission.UserHasPermission(player.UserIDString, PermKitPrefix + name)) mine.Add(name);
                }
                if (mine.Count == 0) Reply(player, "NoKits");
                else Reply(player, "ListHeader", string.Join(", ", mine.ToArray()));
                return;
            }

            string kitName = args[0].Trim().ToLowerInvariant();
            KitDefinition kit;
            if (!IsValidKitName(kitName) || !activeKits.TryGetValue(kitName, out kit))
            {
                Reply(player, "UnknownKit", args[0].Length > 24 ? "?" : args[0]);
                return;
            }
            // The permission check comes before anything else that reveals or changes state.
            if (!permission.UserHasPermission(player.UserIDString, PermKitPrefix + kitName))
            {
                Reply(player, "NoKitPermission", kitName);
                return;
            }
            if (!player.IsConnected || !player.IsAlive() || player.IsSleeping())
            {
                Reply(player, "Dead");
                return;
            }

            string id = player.UserIDString;
            long now = Now();
            long last = LastClaim(id, kitName);
            if (last > 0)
            {
                if (kit.CooldownSeconds == 0)
                {
                    Reply(player, "AlreadyClaimed", kitName);
                    return;
                }
                long remaining = last + kit.CooldownSeconds - now;
                if (remaining > kit.CooldownSeconds) remaining = kit.CooldownSeconds; // clock moved backwards
                if (remaining > 0)
                {
                    Reply(player, "NotReady", kitName, FormatDuration(remaining));
                    return;
                }
            }

            if (FreeSlots(player) < kit.Items.Count)
            {
                Reply(player, "NeedSpace", kit.Items.Count, kitName);
                return;
            }

            string key = id + ":" + kitName;
            if (!claimsInProgress.Add(key)) return;
            try
            {
                // Record and save first, then give the items (update-before-grant).
                SetLastClaim(id, kitName, now);
                if (!SaveData(true))
                {
                    Reply(player, "Paused");
                    return;
                }

                int given = 0;
                foreach (KitItem item in kit.Items)
                {
                    if (GiveItem(player, item.Shortname, item.Amount)) given++;
                }

                if (given == 0)
                {
                    SetLastClaim(id, kitName, last); // hand the claim back
                    SaveData(true);
                    Reply(player, "ClaimFailed");
                    return;
                }
                Reply(player, "Claimed", kitName, given);
            }
            finally
            {
                claimsInProgress.Remove(key);
            }
        }

        [ChatCommand("kitreset")]
        private void CmdKitReset(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                Reply(player, "NoPermission");
                return;
            }
            if (data == null || !dataSafeToSave)
            {
                Reply(player, "Paused");
                return;
            }
            if (args.Length != 1)
            {
                Reply(player, "ResetUsage");
                return;
            }

            if (string.Equals(args[0], "all", StringComparison.OrdinalIgnoreCase))
            {
                data.Claims.Clear();
            }
            else
            {
                ulong parsed;
                if (args[0].Length != 17 || !ulong.TryParse(args[0], out parsed))
                {
                    Reply(player, "ResetUsage");
                    return;
                }
                data.Claims.Remove(args[0]);
            }
            dirty = true;
            SaveData(true);
            Reply(player, "ResetDone", args[0].Length > 17 ? "?" : args[0]);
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

        // UNVERIFIED: ItemManager.FindItemDefinition(string) with a string argument returning null for unknown names.
        private bool ItemExists(string shortname)
        {
            return ItemManager.FindItemDefinition(shortname) != null;
        }

        // UNVERIFIED: ItemManager.CreateByName(string, int) returning null for an unknown shortname, and
        // BasePlayer.GiveItem(Item). What GiveItem does with a full inventory is not confirmed.
        private bool GiveItem(BasePlayer player, string shortname, int amount)
        {
            Item item = ItemManager.CreateByName(shortname, amount);
            if (item == null) return false;
            player.GiveItem(item);
            return true;
        }

        // UNVERIFIED: ItemContainer.capacity and ItemContainer.itemList. containerMain and containerBelt are
        // named in the sources used for this project; their members are not. The wear container is ignored on purpose.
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

### StarterKits.data.example.json

```json
{
  "Claims": {
    "76561198000000001": {
      "starter": 1765800000,
      "daily_supplies": 1765886400
    }
  }
}
```

Repository folder: [academy/projects/P13-StarterKits](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P13-StarterKits)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
