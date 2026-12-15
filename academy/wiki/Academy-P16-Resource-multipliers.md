[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P16 Resource multipliers

Level: Intermediate · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

ResourceMultipliers changes how much a player receives when hitting trees, rocks and ore nodes. Each resource has its own multiplier, and players with a tier permission get an extra factor on top. Every number is clamped so a typing mistake in the configuration cannot hand out absurd stacks.

## Features

- A multiplier per item shortname (for example `wood`, `stones`) and a default for everything else.
- Two permission tiers, `vip` and `elite`; the highest tier a player holds applies.
- Optional multiplication of the bonus item a node gives at the end.
- A combined ceiling, clamped settings, and a hard stack ceiling of 100000.
- Shortnames in the configuration are checked against the game's item list at load; unknown names are ignored with a console warning.
- A short permission cache, cleared whenever a user permission or a user's group membership changes, so the hot gather hook stays cheap. (Changes to a group's own permissions are not detected; see Known limitations.)
- Messages are in the lang file, so owners can translate them.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/rates` | Any player | Shows the player's tier factor, each configured resource multiplier and the default. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `resourcemultipliers.vip` | Applies the `vip` tier multiplier from the configuration. |
| `resourcemultipliers.elite` | Applies the `elite` tier multiplier. If a player holds both, the higher value wins. |

## Configuration

The file is `oxide/config/ResourceMultipliers.json` (Carbon: `carbon/configs/ResourceMultipliers.json`). Settings:

- **Default multiplier**: used for any gathered item not listed. Clamped to 0.1 to 50.
- **Resource multipliers (item shortname)**: item shortname to multiplier, each clamped to 0.1 to 50. Names are lower-cased; unknown names are dropped with a warning.
- **Permission tier multipliers**: only the keys `vip` and `elite` are read. Clamped to 0.1 to 50.
- **Apply to bonus items**: whether `OnDispenserBonus` items are multiplied too.
- **Maximum combined multiplier**: ceiling for resource rate times tier rate (1 to 100).
- **Permission cache seconds**: how long a player's tier is remembered (5 to 3600).

Default file as the plugin generates it (also in `ResourceMultipliers.config.example.json`):

**ResourceMultipliers.config.example.json** (complete file)

```json
{
  "Default multiplier": 1.0,
  "Resource multipliers (item shortname)": {
    "wood": 2.0,
    "stones": 2.0,
    "metal.ore": 1.5,
    "sulfur.ore": 1.5
  },
  "Permission tier multipliers": {
    "vip": 1.5,
    "elite": 2.0
  },
  "Apply to bonus items": true,
  "Maximum combined multiplier": 20.0,
  "Permission cache seconds": 60
}
```

## Dependencies

None. The plugin uses only Oxide's own libraries (`permission`, `lang`, `Config`) and Newtonsoft.Json, which Oxide supplies.

## Installation

1. Copy `ResourceMultipliers.cs` into `oxide/plugins` (Carbon: `carbon/plugins`).
   - Windows (PowerShell): `Copy-Item .\ResourceMultipliers.cs "C:\rustserver\oxide\plugins\ResourceMultipliers.cs"`
   - Ubuntu (bash): `cp ./ResourceMultipliers.cs ~/rustserver/oxide/plugins/ResourceMultipliers.cs`
2. Watch the server console for the load message or a compiler error. The file name must stay `ResourceMultipliers.cs`.
3. Open the generated configuration file, adjust the numbers, and save it.
4. Grant tiers: `oxide.grant user <steamid> resourcemultipliers.vip` or `oxide.grant group vip resourcemultipliers.vip` (Carbon: `c.grant user ...` or `c.grant group ...`).
5. Reload after any change: `oxide.reload ResourceMultipliers` (Carbon: `c.reload ResourceMultipliers`).

Replace the example paths with your own server folder.

## Customization

- Change the numbers under **Resource multipliers**, or add more shortnames such as `hq.metal.ore`.
- Lower **Maximum combined multiplier** if VIP and resource rates stack too high.
- Turn off **Apply to bonus items** for a flat rate.
- Rename the tiers: change the two permission constants and the two dictionary keys in `TierRate`.
- Translate messages by adding `oxide/lang/<code>/ResourceMultipliers.json`.

## Expected behavior

If the plugin loads you should see a configuration file appear. Chopping a tree as an ordinary player should give about two times the normal wood with the defaults; a player with `resourcemultipliers.elite` should get roughly 4 times. `/rates` should print the tier factor and the list. A shortname that does not exist should produce a console warning at load, not an error.

## Known limitations

- Only gathering through `OnDispenserGather` and `OnDispenserBonus` is covered. Picking up collectibles, farming and mining quarry output use other hooks and are not multiplied.
- Amounts are whole numbers. The result is rounded and never below 1, so a small multiplier cannot reduce a hit to nothing.
- Another plugin that also edits gather amounts can stack with this one or fight it. Oxide logs conflicts only for returned values, and this plugin always returns null.
- The tier cache can be stale for up to the cache time after a permission is granted to or revoked from a whole group, because the plugin does not subscribe to a group-permission hook. Reloading the plugin clears the cache at once.
- Reading `item.info.shortname`, `item.amount` and writing `item.amount` rely on game members that Oxide does not document.

## Qualification status

- Source-reviewed only; not compiled; not executed on a Rust server.
- Oxide status: source-level compatible in intent, not run.
- Carbon status: not run.
- Unverified assumptions that matter here: that changing `item.amount` inside `OnDispenserGather` before returning null makes the game give the changed amount (the Oxide hook documentation say the item already exists); the members `Item.info.shortname` and `Item.amount`; `ItemManager.FindItemDefinition(string)`; `BasePlayer.ChatMessage` and `BasePlayer.userID`; that Carbon fires `OnDispenserGather` and `OnDispenserBonus` with the same arguments (the Oxide docs do not mark Carbon equivalents).


## Source files

### ResourceMultipliers.config.example.json

```json
{
  "Default multiplier": 1.0,
  "Resource multipliers (item shortname)": {
    "wood": 2.0,
    "stones": 2.0,
    "metal.ore": 1.5,
    "sulfur.ore": 1.5
  },
  "Permission tier multipliers": {
    "vip": 1.5,
    "elite": 2.0
  },
  "Apply to bonus items": true,
  "Maximum combined multiplier": 20.0,
  "Permission cache seconds": 60
}
```

### ResourceMultipliers.cs

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    // ResourceMultipliers by WildCat Studio (unofficial; not made by or endorsed by Facepunch).
    // Source-reviewed only: not compiled, not executed on a Rust server.
    [Info("ResourceMultipliers", "WildCat Studio", "1.0.0")]
    [Description("Multiplies gathered resources per resource type and per permission tier, with clamped settings.")]
    public class ResourceMultipliers : RustPlugin
    {
        private const string PermVip = "resourcemultipliers.vip";
        private const string PermElite = "resourcemultipliers.elite";

        // Hard ceiling for one gathered stack, whatever the configuration says.
        private const int MaxStackAfterMultiply = 100000;

        private PluginConfig _config;

        // Remembers each player's permission multiplier for a short time, because
        // OnDispenserGather runs on every hit and permission lookups are not free.
        private readonly Dictionary<ulong, CachedRate> _rateCache = new Dictionary<ulong, CachedRate>();

        private class CachedRate
        {
            public float Value;
            public DateTime Expires;
        }

        private class PluginConfig
        {
            // CUSTOMIZE: the rate used for any resource that is not listed below.
            [JsonProperty("Default multiplier")]
            public float DefaultMultiplier = 1.0f;

            // CUSTOMIZE: item shortnames of resources and their multipliers.
            [JsonProperty("Resource multipliers (item shortname)", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public Dictionary<string, float> ResourceMultipliers = new Dictionary<string, float>
            {
                { "wood", 2.0f },
                { "stones", 2.0f },
                { "metal.ore", 1.5f },
                { "sulfur.ore", 1.5f }
            };

            // CUSTOMIZE: extra rate for players holding a tier permission.
            // Only the two keys "vip" and "elite" are used. The highest held tier applies.
            [JsonProperty("Permission tier multipliers", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public Dictionary<string, float> TierMultipliers = new Dictionary<string, float>
            {
                { "vip", 1.5f },
                { "elite", 2.0f }
            };

            // CUSTOMIZE: also multiply the bonus item (for example the final ore from a node).
            [JsonProperty("Apply to bonus items")]
            public bool ApplyToBonus = true;

            // CUSTOMIZE: the combined rate (resource x tier) never goes above this.
            [JsonProperty("Maximum combined multiplier")]
            public float MaxCombined = 20.0f;

            // CUSTOMIZE: seconds a player's tier is remembered before it is looked up again.
            [JsonProperty("Permission cache seconds")]
            public int CacheSeconds = 60;
        }

        // ---------------------------------------------------------------- lifecycle

        protected override void LoadDefaultConfig()
        {
            _config = new PluginConfig();
        }

        protected override void SaveConfig()
        {
            if (_config != null) { Config.WriteObject(_config, true); }
        }

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["RatesHeader"] = "Gather rates (your tier factor: x{0}):",
                ["RatesLine"] = "{0}: x{1}",
                ["RatesDefault"] = "Other resources: x{0}"
            }, this, "en");
        }

        private void Init()
        {
            permission.RegisterPermission(PermVip, this);
            permission.RegisterPermission(PermElite, this);
        }

        private void Loaded()
        {
            try
            {
                _config = Config.ReadObject<PluginConfig>();
                if (_config == null) { throw new InvalidOperationException("The configuration file was empty."); }
            }
            catch (Exception ex)
            {
                PrintWarning("Could not read the configuration, using defaults: " + ex.GetType().Name);
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                LoadDefaultConfig();
                SaveConfig();
            }

            ValidateConfig();
        }

        private void Unload()
        {
            _rateCache.Clear();
        }

        // Clamp every number and drop bad entries. Warn so the owner can fix the file.
        private void ValidateConfig()
        {
            _config.DefaultMultiplier = ClampRate(_config.DefaultMultiplier);
            _config.MaxCombined = Math.Max(1f, Math.Min(100f, _config.MaxCombined));
            _config.CacheSeconds = Math.Max(5, Math.Min(3600, _config.CacheSeconds));

            if (_config.ResourceMultipliers == null)
            {
                _config.ResourceMultipliers = new Dictionary<string, float>();
            }

            if (_config.TierMultipliers == null) { _config.TierMultipliers = new Dictionary<string, float>(); }

            // Rebuild the dictionary with lower-case, trimmed, known shortnames only.
            Dictionary<string, float> cleaned = new Dictionary<string, float>();
            foreach (KeyValuePair<string, float> pair in _config.ResourceMultipliers)
            {
                string name = (pair.Key ?? string.Empty).Trim().ToLowerInvariant();
                if (name.Length == 0) { continue; }

                if (!IsKnownItem(name))
                {
                    PrintWarning("Ignoring unknown item shortname in the configuration: " + name);
                    continue;
                }

                cleaned[name] = ClampRate(pair.Value);
            }

            _config.ResourceMultipliers = cleaned;
        }

        private static float ClampRate(float value)
        {
            if (float.IsNaN(value) || float.IsInfinity(value)) { return 1f; }

            return Math.Max(0.1f, Math.Min(50f, value));
        }

        // ---------------------------------------------------------------- hooks

        // Signature as documented for Oxide: object OnDispenserGather(ResourceDispenser, BasePlayer, Item).
        // The item already exists; we change its amount and return null so the game hands it out.
        // Returning non-null would stop the default hand-out, so never return a value here.
        private object OnDispenserGather(ResourceDispenser dispenser, BasePlayer player, Item item)
        {
            Multiply(player, item);
            return null;
        }

        // Signature as documented for Oxide: object OnDispenserBonus(ResourceDispenser, BasePlayer, Item).
        // Returning an Item would REPLACE the bonus item. We only edit the amount and return null.
        private object OnDispenserBonus(ResourceDispenser dispenser, BasePlayer player, Item item)
        {
            if (_config.ApplyToBonus) { Multiply(player, item); }

            return null;
        }

        // Permission changes make cached tiers stale, so forget them (verified void hooks).
        private void OnUserPermissionGranted(string playerId, string permissionName)
        {
            _rateCache.Clear();
        }

        private void OnUserPermissionRevoked(string playerId, string permissionName)
        {
            _rateCache.Clear();
        }

        private void OnUserGroupAdded(string playerId, string groupName)
        {
            _rateCache.Clear();
        }

        private void OnUserGroupRemoved(string playerId, string groupName)
        {
            _rateCache.Clear();
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null) { _rateCache.Remove(player.userID); }
        }

        // ---------------------------------------------------------------- command

        [ChatCommand("rates")]
        private void CmdRates(BasePlayer player, string command, string[] args)
        {
            if (player == null) { return; }

            string id = player.UserIDString;
            player.ChatMessage(Msg("RatesHeader", id, TierRate(player).ToString("0.##")));

            List<string> names = new List<string>(_config.ResourceMultipliers.Keys);
            names.Sort(StringComparer.Ordinal);
            foreach (string name in names)
            {
                player.ChatMessage(Msg("RatesLine", id, name, _config.ResourceMultipliers[name].ToString("0.##")));
            }

            player.ChatMessage(Msg("RatesDefault", id, _config.DefaultMultiplier.ToString("0.##")));
        }

        // ---------------------------------------------------------------- helpers

        private void Multiply(BasePlayer player, Item item)
        {
            if (player == null || item == null) { return; }

            string shortname = GetShortname(item);
            if (shortname == null) { return; }

            float resourceRate;
            if (!_config.ResourceMultipliers.TryGetValue(shortname, out resourceRate))
            {
                resourceRate = _config.DefaultMultiplier;
            }

            float rate = Math.Min(_config.MaxCombined, resourceRate * TierRate(player));
            if (Math.Abs(rate - 1f) < 0.001f) { return; }

            int current = GetAmount(item);
            int scaled = (int)Math.Round(current * (double)rate, MidpointRounding.AwayFromZero);
            scaled = Math.Max(1, Math.Min(MaxStackAfterMultiply, scaled));
            SetAmount(item, scaled);
        }

        // The highest tier permission the player holds, cached for a short time.
        private float TierRate(BasePlayer player)
        {
            CachedRate cached;
            DateTime now = DateTime.UtcNow;
            if (_rateCache.TryGetValue(player.userID, out cached) && cached.Expires > now) { return cached.Value; }

            float best = 1f;
            float value;
            if (permission.UserHasPermission(player.UserIDString, PermElite) && _config.TierMultipliers.TryGetValue("elite", out value))
            {
                best = Math.Max(best, ClampRate(value));
            }

            if (permission.UserHasPermission(player.UserIDString, PermVip) && _config.TierMultipliers.TryGetValue("vip", out value))
            {
                best = Math.Max(best, ClampRate(value));
            }

            _rateCache[player.userID] = new CachedRate { Value = best, Expires = now.AddSeconds(_config.CacheSeconds) };
            return best;
        }

        // UNVERIFIED: Item.info.shortname and Item.amount come from the game's own assemblies
        // and are not documented by Oxide. Confirm them in your IDE. They are used only in the
        // three small methods below so a game update means changing one place.
        private static string GetShortname(Item item)
        {
            return item.info != null ? item.info.shortname : null;
        }

        private static int GetAmount(Item item)
        {
            return item.amount;
        }

        private static void SetAmount(Item item, int amount)
        {
            item.amount = amount;
        }

        // UNVERIFIED: ItemManager.FindItemDefinition(string) is seen in a third-party plugin
        // Confirm the exact signature in your IDE.
        private static bool IsKnownItem(string shortname)
        {
            return ItemManager.FindItemDefinition(shortname) != null;
        }

        private string Msg(string key, string userId, params object[] args)
        {
            string text = lang.GetMessage(key, this, userId);
            return args.Length == 0 ? text : string.Format(text, args);
        }
    }
}
```

Repository folder: [academy/projects/P16-ResourceMultipliers](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P16-ResourceMultipliers)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
