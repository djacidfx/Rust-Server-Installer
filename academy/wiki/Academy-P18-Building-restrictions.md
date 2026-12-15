[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P18 Building restrictions

Level: Intermediate · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

BuildingLimits stops a player from placing more than a set number of pieces. The limit depends on permissions: a default, and two higher tiers. It uses the `CanBuild` hook, which cancels placement silently, so the plugin tells the player why. It counts placements made, not pieces currently standing; see Known limitations.

## Features

- A default limit and two tier limits; the highest limit the player holds applies.
- A bypass permission for administrators.
- A message when the limit is reached, rate limited per player.
- Counts stored in a data file, saved on server save and on unload, and reset on wipe (optional).
- An admin command to reset one player's count, with safe partial-name matching.
- All settings clamped. A malformed configuration file falls back to defaults with a warning. A malformed data file is never overwritten: counts then stay in memory only and an error is logged.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/buildcount` | Any player | Shows how many pieces you have placed and your limit. |
| `/buildlimit_reset <name or id>` | Holders of `buildinglimits.admin` | Resets one player's count. Accepts an online player's name (exact or partial) or an id that has a stored count. If several names match, nothing is reset and up to five matches are listed. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `buildinglimits.bypass` | No limit. |
| `buildinglimits.admin` | May use `/buildlimit_reset`. |
| `buildinglimits.tier1` | Uses the tier 1 limit. |
| `buildinglimits.tier2` | Uses the tier 2 limit. |

## Configuration

File: `oxide/config/BuildingLimits.json` (Carbon: `carbon/configs/BuildingLimits.json`).

- **Default placement limit**: for players with no tier permission; clamped 1 to 100000.
- **Limit for buildinglimits.tier1** and **tier2**: same clamp. The highest applicable value wins, never lower than the default.
- **Seconds between limit messages**: 1 to 600.
- **Reset counts on wipe**: clear all counts when the `OnNewSave` hook fires.

**BuildingLimits.config.example.json** (complete file)

```json
{
  "Default placement limit": 200,
  "Limit for buildinglimits.tier1": 400,
  "Limit for buildinglimits.tier2": 800,
  "Seconds between limit messages": 5,
  "Reset counts on wipe": true
}
```

Data file `oxide/data/BuildingLimits.json` (Carbon: `carbon/data/BuildingLimits.json`); example in `BuildingLimits.data.example.json`:

**BuildingLimits.data.example.json** (complete file)

```json
{
  "Counts": {
    "76561198000000001": 42,
    "76561198000000002": 200
  }
}
```

## Dependencies

None.

## Installation

1. Copy `BuildingLimits.cs` into `oxide/plugins` (Carbon: `carbon/plugins`).
   - Windows (PowerShell): `Copy-Item .\BuildingLimits.cs "C:\rustserver\oxide\plugins\BuildingLimits.cs"`
   - Ubuntu (bash): `cp ./BuildingLimits.cs ~/rustserver/oxide/plugins/BuildingLimits.cs`
2. Check the console for the load message or a compiler error.
3. Edit the generated configuration. For a first test set the default limit to a small number such as 3.
4. Grant permissions: `oxide.grant group admin buildinglimits.admin`, `oxide.grant group admin buildinglimits.bypass`, `oxide.grant group vip buildinglimits.tier1` (Carbon: `c.grant group ...`).
5. Reload: `oxide.reload BuildingLimits` (Carbon: `c.reload BuildingLimits`).

Replace the example paths with your own server folder.

## Customization

- Change the three limits, or add a tier by following the `PermTier1` pattern in `Init` and `LimitFor`.
- Turn off **Reset counts on wipe** if you manage wipes yourself.
- Change message texts in the lang file `oxide/lang/en/BuildingLimits.json`.
- Add decrementing counts if you confirm a way to detect removed pieces (see limitations).

## Expected behavior

If the plugin loads you should see a configuration file. With the limit at 3, the fourth placement by a normal player should be refused, with a chat message saying the limit was reached, and `/buildcount` should show 3 of 3. A player with the bypass permission should place freely. An admin using `/buildlimit_reset` with a partial name matching exactly one player should clear that player's count. After a server save or unload the data file should contain the counts.

## Known limitations

- It counts pieces placed, not pieces standing. Destroying or demolishing something does not give the slot back. Resetting is done by wipe or by the admin command. A standing-pieces count would need an owner field on entities or an expensive scan; the sources used for this course confirm neither.
- Every placement counts, walls and deployables alike.
- `CanBuild` cancels silently, so the plugin's message is the only feedback.
- Placement by something other than a player (for example another plugin spawning entities) is not counted.
- Finding the player from the `Planner` uses `GetOwnerPlayer()`, unconfirmed by the sources used for this project.
- `OnNewSave` timing at boot is unconfirmed.
- Players who leave keep their count in the data file indefinitely until reset or wipe.

## Qualification status

- Source-reviewed only; not compiled; not executed on a Rust server.
- Oxide status: source-level compatible in intent, not run.
- Carbon status: not run.
- Unverified assumptions that matter here: `Planner.GetOwnerPlayer()`; `BasePlayer.ChatMessage`, `userID`, `UserIDString`, `displayName`; that `OnEntityBuilt` fires once per placed piece; when `OnNewSave` fires relative to plugin load; and that Carbon fires `CanBuild`, `OnEntityBuilt` and `OnNewSave` with the same arguments (Oxide docs do not mark Carbon equivalents).


## Source files

### BuildingLimits.config.example.json

```json
{
  "Default placement limit": 200,
  "Limit for buildinglimits.tier1": 400,
  "Limit for buildinglimits.tier2": 800,
  "Seconds between limit messages": 5,
  "Reset counts on wipe": true
}
```

### BuildingLimits.cs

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
using Oxide.Core;
using UnityEngine;

namespace Oxide.Plugins
{
    // BuildingLimits by WildCat Studio (unofficial; not made by or endorsed by Facepunch).
    // Source-reviewed only: not compiled, not executed on a Rust server.
    //
    // This plugin counts how many pieces each player has PLACED (a placement quota), not how many
    // are still standing. It never reads who owns an existing entity, so it avoids game members
    // the sources used for this project do not confirm. The count resets on a new map save or by an admin command.
    [Info("BuildingLimits", "WildCat Studio", "1.0.0")]
    [Description("Limits how many things a player may place, with per-permission limits and clear messages.")]
    public class BuildingLimits : RustPlugin
    {
        private const string PermBypass = "buildinglimits.bypass";
        private const string PermAdmin = "buildinglimits.admin";
        private const string PermTier1 = "buildinglimits.tier1";
        private const string PermTier2 = "buildinglimits.tier2";
        private const string DataName = "BuildingLimits";

        private PluginConfig _config;
        private StoredData _data;
        private bool _dirty;
        private bool _dataSafeToSave = true; // false when the data file could not be read: never overwrite it
        private readonly Dictionary<ulong, DateTime> _lastNotice = new Dictionary<ulong, DateTime>();

        private class PluginConfig
        {
            // CUSTOMIZE: placements allowed for players with no tier permission.
            [JsonProperty("Default placement limit")]
            public int DefaultLimit = 200;

            // CUSTOMIZE: limit for holders of buildinglimits.tier1.
            [JsonProperty("Limit for buildinglimits.tier1")]
            public int Tier1Limit = 400;

            // CUSTOMIZE: limit for holders of buildinglimits.tier2.
            [JsonProperty("Limit for buildinglimits.tier2")]
            public int Tier2Limit = 800;

            // CUSTOMIZE: seconds between two "limit reached" messages to one player.
            [JsonProperty("Seconds between limit messages")]
            public int NoticeSeconds = 5;

            // CUSTOMIZE: reset every count when a new map save is created (wipe).
            [JsonProperty("Reset counts on wipe")]
            public bool ResetOnWipe = true;
        }

        private class StoredData
        {
            // Key: player id as text. Value: pieces placed.
            public Dictionary<string, int> Counts = new Dictionary<string, int>();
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
                ["LimitReached"] = "You have reached your building limit of {0} placed pieces.",
                ["Count"] = "You have placed {0} of {1} pieces.",
                ["CountUnlimited"] = "You have placed {0} pieces. You have no limit.",
                ["NoPermission"] = "You do not have permission to use this command.",
                ["ResetUsage"] = "Usage: /buildlimit_reset <name or id>",
                ["NotFound"] = "No player matches '{0}'.",
                ["Ambiguous"] = "More than one player matches '{0}': {1}. Type more of the name.",
                ["ResetDone"] = "Reset the placement count of {0}."
            }, this, "en");
        }

        private void Init()
        {
            permission.RegisterPermission(PermBypass, this);
            permission.RegisterPermission(PermAdmin, this);
            permission.RegisterPermission(PermTier1, this);
            permission.RegisterPermission(PermTier2, this);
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

            _config.DefaultLimit = Clamp(_config.DefaultLimit, 1, 100000);
            _config.Tier1Limit = Clamp(_config.Tier1Limit, 1, 100000);
            _config.Tier2Limit = Clamp(_config.Tier2Limit, 1, 100000);
            _config.NoticeSeconds = Clamp(_config.NoticeSeconds, 1, 600);

            try
            {
                _data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            }
            catch (Exception ex)
            {
                PrintError("Could not read the data file. Counts are kept in memory only and the file will NOT be overwritten: " + ex.GetType().Name);
                _data = null;
                _dataSafeToSave = false;
            }

            if (_data == null || _data.Counts == null) { _data = new StoredData(); }
        }

        private void Unload()
        {
            SaveData();
            _lastNotice.Clear();
        }

        private void OnServerSave()
        {
            SaveData();
        }

        // Hook as documented for Oxide: fires when a new save file is created (a wipe or new map).
        // UNVERIFIED: exactly when it fires relative to plugin load at boot. The admin reset
        // command exists in case counts are not cleared when you expect.
        private void OnNewSave(string strFilename)
        {
            if (_config != null && _config.ResetOnWipe && _data != null)
            {
                _data.Counts.Clear();
                _dirty = true;
                SaveData();
            }
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null) { _lastNotice.Remove(player.userID); }
        }

        // ---------------------------------------------------------------- hooks

        // Signature as documented for Oxide: object CanBuild(Planner, Construction, Construction.Target).
        // ANY non-null return cancels placement, silently, with no client message. So we message
        // the player ourselves and return false. Return null to leave the decision alone.
        private object CanBuild(Planner planner, Construction construction, Construction.Target target)
        {
            BasePlayer player = GetPlanner(planner);
            if (player == null || permission.UserHasPermission(player.UserIDString, PermBypass)) { return null; }

            int limit = LimitFor(player);
            if (GetCount(player.UserIDString) < limit) { return null; }

            Notify(player, "LimitReached", limit);
            return false;
        }

        // Signature as documented for Oxide: void OnEntityBuilt(Planner, GameObject). Runs after placement.
        private void OnEntityBuilt(Planner planner, GameObject gameObject)
        {
            BasePlayer player = GetPlanner(planner);
            if (player == null) { return; }

            string id = player.UserIDString;
            _data.Counts[id] = GetCount(id) + 1;
            _dirty = true;
        }

        // ---------------------------------------------------------------- commands

        [ChatCommand("buildcount")]
        private void CmdCount(BasePlayer player, string command, string[] args)
        {
            if (player == null) { return; }

            string id = player.UserIDString;
            if (permission.UserHasPermission(id, PermBypass))
            {
                player.ChatMessage(Msg("CountUnlimited", id, GetCount(id)));
                return;
            }

            player.ChatMessage(Msg("Count", id, GetCount(id), LimitFor(player)));
        }

        [ChatCommand("buildlimit_reset")]
        private void CmdReset(BasePlayer player, string command, string[] args)
        {
            if (player == null) { return; }

            string id = player.UserIDString;
            if (!permission.UserHasPermission(id, PermAdmin)) { player.ChatMessage(Msg("NoPermission", id)); return; }

            if (args == null || args.Length != 1 || args[0].Length > 64)
            {
                player.ChatMessage(Msg("ResetUsage", id));
                return;
            }

            string query = args[0].Trim();
            string targetId = null;
            string targetName = null;

            // Exact id that already has a count (works for offline players).
            if (_data.Counts.ContainsKey(query))
            {
                targetId = query;
                targetName = query;
            }
            else
            {
                List<BasePlayer> matches = FindOnline(query);
                if (matches.Count == 0) { player.ChatMessage(Msg("NotFound", id, query)); return; }

                if (matches.Count > 1)
                {
                    List<string> names = new List<string>();
                    for (int i = 0; i < matches.Count && i < 5; i++)
                    {
                        names.Add(matches[i].displayName);
                    }

                    player.ChatMessage(Msg("Ambiguous", id, query, string.Join(", ", names.ToArray())));
                    return;
                }

                targetId = matches[0].UserIDString;
                targetName = matches[0].displayName;
            }

            _data.Counts.Remove(targetId);
            _dirty = true;
            SaveData();
            player.ChatMessage(Msg("ResetDone", id, targetName));
        }

        // ---------------------------------------------------------------- helpers

        // The highest limit among the tiers the player holds, or the default.
        private int LimitFor(BasePlayer player)
        {
            int limit = _config.DefaultLimit;
            string id = player.UserIDString;
            if (permission.UserHasPermission(id, PermTier1)) { limit = Math.Max(limit, _config.Tier1Limit); }

            if (permission.UserHasPermission(id, PermTier2)) { limit = Math.Max(limit, _config.Tier2Limit); }

            return limit;
        }

        private int GetCount(string id)
        {
            int count;
            return _data.Counts.TryGetValue(id, out count) ? count : 0;
        }

        private void Notify(BasePlayer player, string key, object detail)
        {
            DateTime now = DateTime.UtcNow;
            DateTime last;
            if (_lastNotice.TryGetValue(player.userID, out last) && (now - last).TotalSeconds < _config.NoticeSeconds)
            {
                return;
            }

            _lastNotice[player.userID] = now;
            player.ChatMessage(Msg(key, player.UserIDString, detail));
        }

        // Exact name first, then a "contains" match. Never guesses between several players.
        private static List<BasePlayer> FindOnline(string query)
        {
            List<BasePlayer> exact = new List<BasePlayer>();
            List<BasePlayer> partial = new List<BasePlayer>();
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate == null || string.IsNullOrEmpty(candidate.displayName)) { continue; }

                if (candidate.UserIDString == query || string.Equals(candidate.displayName, query, StringComparison.OrdinalIgnoreCase))
                {
                    exact.Add(candidate);
                }
                else if (candidate.displayName.IndexOf(query, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    partial.Add(candidate);
                }
            }

            return exact.Count > 0 ? exact : partial;
        }

        // UNVERIFIED: Planner.GetOwnerPlayer() is the usual way to find who is placing, but the
        // sources used for this project do not confirm it. Confirm in your IDE (F12 on Planner). Returning null makes
        // both hooks do nothing, which is the safe failure.
        private static BasePlayer GetPlanner(Planner planner)
        {
            return planner != null ? planner.GetOwnerPlayer() : null;
        }

        private void SaveData()
        {
            if (!_dirty || _data == null || !_dataSafeToSave) { return; }

            Interface.Oxide.DataFileSystem.WriteObject(DataName, _data);
            _dirty = false;
        }

        private static int Clamp(int value, int min, int max)
        {
            return Math.Max(min, Math.Min(max, value));
        }

        private string Msg(string key, string userId, params object[] args)
        {
            string text = lang.GetMessage(key, this, userId);
            return args.Length == 0 ? text : string.Format(text, args);
        }
    }
}
```

### BuildingLimits.data.example.json

```json
{
  "Counts": {
    "76561198000000001": 42,
    "76561198000000002": 200
  }
}
```

Repository folder: [academy/projects/P18-BuildingLimits](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P18-BuildingLimits)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
