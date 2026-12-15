[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P17 Crafting speed control

Level: Intermediate · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

CraftSpeedControl was planned as a crafting-time plugin. The sources used for this course confirm the crafting hooks but no game member that holds how long an order takes, so changing crafting time cannot be done safely from verified hooks. This project therefore implements the closest verified behaviour: it decides which items may be crafted and how many per order, with permission tiers. It is honest about the gap rather than guessing at members.

## Features

- Blocks crafting of configured item shortnames.
- Limits the amount in a single craft order, with a separate higher limit for VIP players.
- A bypass permission for administrators.
- Refusal messages to the player, rate limited per player so repeated clicks do not spam chat.
- Shortnames are validated at load and unknown ones are reported.
- Counters for refused crafts, printed on unload.
- Translatable messages through the lang file.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/craftrules` | Any player | Shows the largest order the player may queue and the blocked items. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `craftspeedcontrol.bypass` | Skips all rules (blocked list and order limit). |
| `craftspeedcontrol.vip` | Uses the VIP order limit instead of the default one. |

## Configuration

File: `oxide/config/CraftSpeedControl.json` (Carbon: `carbon/configs/CraftSpeedControl.json`).

- **Blocked item shortnames**: lower-cased and trimmed at load; unknown names give a warning but stay in the set.
- **Maximum amount per craft order**: 0 means no limit; clamped to 0 to 10000.
- **Maximum amount per craft order for VIP**: same, for holders of the VIP permission.
- **Tell the player when a craft is refused**: send a chat message.
- **Seconds between refusal messages**: 1 to 600, per player.
- **Log every refused craft to the console**: off by default to keep the log quiet.

**CraftSpeedControl.config.example.json** (complete file)

```json
{
  "Blocked item shortnames": [
    "rocket.launcher"
  ],
  "Maximum amount per craft order (0 means no limit)": 10,
  "Maximum amount per craft order for VIP (0 means no limit)": 50,
  "Tell the player when a craft is refused": true,
  "Seconds between refusal messages": 5,
  "Log every refused craft to the console": false
}
```

## Dependencies

None.

## Installation

1. Copy `CraftSpeedControl.cs` into `oxide/plugins` (Carbon: `carbon/plugins`).
   - Windows (PowerShell): `Copy-Item .\CraftSpeedControl.cs "C:\rustserver\oxide\plugins\CraftSpeedControl.cs"`
   - Ubuntu (bash): `cp ./CraftSpeedControl.cs ~/rustserver/oxide/plugins/CraftSpeedControl.cs`
2. Check the console for the load message or a compiler error. If the compiler names `owner` or `targetItem`, see Known limitations.
3. Edit the generated configuration and reload.
4. Grant permissions: `oxide.grant group admin craftspeedcontrol.bypass` and `oxide.grant group vip craftspeedcontrol.vip` (Carbon: `c.grant group ...`).
5. Reload after changes: `oxide.reload CraftSpeedControl` (Carbon: `c.reload CraftSpeedControl`).

Replace the example paths with your own server folder.

## Customization

- Edit the blocked list, or empty it to use only order limits.
- Set an order limit to 0 for no limit at that tier.
- Rename the permissions by changing the two constants (keep the `craftspeedcontrol.` prefix).
- Extend `CmdRules` to show remaining quotas if you add counting.
- If you confirm a time member on `ItemCraftTask` in your IDE, add it in a separate, well-labelled method and test on a private server first. Do not publish before confirming.

## Expected behavior

If the plugin loads you should see a configuration file. Crafting a blocked item should be refused with a chat message and the item should not enter the queue. Ordering more than 10 of an item as a normal player should be refused; a player with the VIP permission should be allowed up to 50. A player with bypass should be refused nothing. Crafting time is unchanged.

## Known limitations

- It does not change crafting time. This is the main limitation and is deliberate.
- The player behind the crafter is found with `crafter.owner`, a guess not confirmed by the sources used for this project. If that member is wrong the plugin will not compile; fix `ResolvePlayer`. If it returned null, rules still apply but bypass, VIP and messages would not work.
- Only the first documented `CanCraft` form is handled. The second form (`PlayerBlueprints, ItemDefinition, int`) is not, because it carries no crafter, so a blocked item reached through that path may not be refused.
- Other plugins that return a bool from `CanCraft` can override this one; last non-null wins.
- How Oxide delivers the three-argument `CanCraft` call to a four-parameter method like this one is not confirmed. Check the console for hook errors after crafting on a test server.
- `ItemBlueprint.targetItem.shortname` is unconfirmed.

## Qualification status

- Source-reviewed only; not compiled; not executed on a Rust server.
- Oxide status: source-level compatible in intent, not run.
- Carbon status: not run.
- Unverified assumptions that matter here: `ItemCrafter.owner`; `ItemBlueprint.targetItem.shortname`; `ItemManager.FindItemDefinition`; `BasePlayer.ChatMessage`, `IsConnected` and `userID`; which `CanCraft` form fires for which kind of craft; and that Carbon calls `CanCraft` identically (Oxide docs do not mark Carbon equivalents).


## Source files

### CraftSpeedControl.config.example.json

```json
{
  "Blocked item shortnames": [
    "rocket.launcher"
  ],
  "Maximum amount per craft order (0 means no limit)": 10,
  "Maximum amount per craft order for VIP (0 means no limit)": 50,
  "Tell the player when a craft is refused": true,
  "Seconds between refusal messages": 5,
  "Log every refused craft to the console": false
}
```

### CraftSpeedControl.cs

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
    // CraftSpeedControl by WildCat Studio (unofficial; not made by or endorsed by Facepunch).
    // Source-reviewed only: not compiled, not executed on a Rust server.
    //
    // IMPORTANT LIMITATION: this plugin does NOT change how long crafting takes. The sources used
    // for this project confirm no member of ItemCraftTask or ItemBlueprint that holds a
    // crafting duration, so changing time cannot be done safely from verified hooks.
    // The closest verified behaviour is implemented instead: it decides WHAT may be queued
    // and HOW MUCH per order, per permission tier, using the CanCraft hook.
    [Info("CraftSpeedControl", "WildCat Studio", "1.0.0")]
    [Description("Controls crafting by allow/deny list and order size per permission tier. Does not change craft time.")]
    public class CraftSpeedControl : RustPlugin
    {
        private const string PermBypass = "craftspeedcontrol.bypass";
        private const string PermVip = "craftspeedcontrol.vip";

        private PluginConfig _config;
        private readonly HashSet<string> _blocked = new HashSet<string>();
        private readonly Dictionary<ulong, DateTime> _lastNotice = new Dictionary<ulong, DateTime>();
        private int _denied;

        private class PluginConfig
        {
            // CUSTOMIZE: items nobody (without bypass) may craft.
            [JsonProperty("Blocked item shortnames", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> Blocked = new List<string> { "rocket.launcher" };

            // CUSTOMIZE: the most items one craft order may contain. 0 means no limit.
            [JsonProperty("Maximum amount per craft order (0 means no limit)")]
            public int MaxAmount = 10;

            // CUSTOMIZE: the same limit for holders of craftspeedcontrol.vip. 0 means no limit.
            [JsonProperty("Maximum amount per craft order for VIP (0 means no limit)")]
            public int VipMaxAmount = 50;

            // CUSTOMIZE: tell the player why a craft was refused.
            [JsonProperty("Tell the player when a craft is refused")]
            public bool TellPlayer = true;

            // CUSTOMIZE: seconds between two refusal messages to the same player.
            [JsonProperty("Seconds between refusal messages")]
            public int NoticeSeconds = 5;

            [JsonProperty("Log every refused craft to the console")]
            public bool LogDenied = false;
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
                ["Blocked"] = "You cannot craft {0} on this server.",
                ["TooMany"] = "You can craft at most {0} at a time.",
                ["RulesHeader"] = "Crafting rules:",
                ["RulesLimit"] = "Largest order for you: {0}",
                ["RulesUnlimited"] = "Largest order for you: no limit",
                ["RulesBlocked"] = "Blocked items: {0}",
                ["RulesNoBlocked"] = "Blocked items: none"
            }, this, "en");
        }

        private void Init()
        {
            permission.RegisterPermission(PermBypass, this);
            permission.RegisterPermission(PermVip, this);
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

            _config.MaxAmount = Math.Max(0, Math.Min(10000, _config.MaxAmount));
            _config.VipMaxAmount = Math.Max(0, Math.Min(10000, _config.VipMaxAmount));
            _config.NoticeSeconds = Math.Max(1, Math.Min(600, _config.NoticeSeconds));
            if (_config.Blocked == null) { _config.Blocked = new List<string>(); }

            _blocked.Clear();
            foreach (string raw in _config.Blocked)
            {
                string name = (raw ?? string.Empty).Trim().ToLowerInvariant();
                if (name.Length == 0) { continue; }

                if (!IsKnownItem(name))
                {
                    PrintWarning("Blocked item shortname is not a known item and will never match: " + name);
                }

                _blocked.Add(name);
            }
        }

        private void Unload()
        {
            _lastNotice.Clear();
            Puts("CraftSpeedControl unloading. Crafts refused while loaded: " + _denied + ".");
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null) { _lastNotice.Remove(player.userID); }
        }

        // ---------------------------------------------------------------- hook

        // Signature as documented for Oxide: object CanCraft(ItemCrafter, ItemBlueprint, int, bool).
        // For CanCraft a bool return OVERRIDES the game: false denies, true forces allow.
        // So we only ever return false (deny) or null (no opinion). Never return true.
        private object CanCraft(ItemCrafter crafter, ItemBlueprint bp, int amount, bool free)
        {
            BasePlayer player = ResolvePlayer(crafter);
            if (player != null && permission.UserHasPermission(player.UserIDString, PermBypass)) { return null; }

            string shortname = GetTargetShortname(bp);
            if (shortname != null && _blocked.Contains(shortname)) { return Refuse(player, "Blocked", shortname); }

            int limit = LimitFor(player);
            if (limit > 0 && amount > limit) { return Refuse(player, "TooMany", limit); }

            return null;
        }

        // ---------------------------------------------------------------- command

        [ChatCommand("craftrules")]
        private void CmdRules(BasePlayer player, string command, string[] args)
        {
            if (player == null) { return; }

            string id = player.UserIDString;
            int limit = LimitFor(player);
            player.ChatMessage(Msg("RulesHeader", id));
            player.ChatMessage(limit > 0 ? Msg("RulesLimit", id, limit) : Msg("RulesUnlimited", id));

            if (_blocked.Count == 0)
            {
                player.ChatMessage(Msg("RulesNoBlocked", id));
            }
            else
            {
                List<string> names = new List<string>(_blocked);
                names.Sort(StringComparer.Ordinal);
                player.ChatMessage(Msg("RulesBlocked", id, string.Join(", ", names.ToArray())));
            }
        }

        // ---------------------------------------------------------------- helpers

        private int LimitFor(BasePlayer player)
        {
            bool vip = player != null && permission.UserHasPermission(player.UserIDString, PermVip);
            return vip ? _config.VipMaxAmount : _config.MaxAmount;
        }

        // Counts the refusal, tells the player at a limited rate and returns false (deny).
        private object Refuse(BasePlayer player, string messageKey, object detail)
        {
            _denied++;
            if (_config.LogDenied) { Puts("Craft refused (" + messageKey + "): " + detail); }

            if (_config.TellPlayer && player != null && player.IsConnected)
            {
                DateTime now = DateTime.UtcNow;
                DateTime last;
                if (!_lastNotice.TryGetValue(player.userID, out last) || (now - last).TotalSeconds >= _config.NoticeSeconds)
                {
                    _lastNotice[player.userID] = now;
                    player.ChatMessage(Msg(messageKey, player.UserIDString, detail));
                }
            }

            return false;
        }

        // UNVERIFIED: how to get the BasePlayer from an ItemCrafter. The member name "owner" is
        // a guess based on common plugins; the sources used for this project do not confirm it. Open ItemCrafter in
        // your IDE (F12) and fix this one method. Returning null is safe: the rules still apply,
        // but bypass and VIP checks and player messages are skipped.
        private static BasePlayer ResolvePlayer(ItemCrafter crafter)
        {
            return crafter != null ? crafter.owner : null;
        }

        // UNVERIFIED: ItemBlueprint.targetItem.shortname (also used by lesson L068). Confirm in your IDE.
        private static string GetTargetShortname(ItemBlueprint bp)
        {
            if (bp == null || bp.targetItem == null) { return null; }

            return bp.targetItem.shortname;
        }

        // UNVERIFIED: ItemManager.FindItemDefinition(string) Confirm in your IDE.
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

Repository folder: [academy/projects/P17-CraftSpeedControl](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P17-CraftSpeedControl)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
