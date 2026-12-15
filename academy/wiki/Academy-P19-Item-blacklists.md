[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P19 Item blacklists

Level: Intermediate · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

ItemBlacklist keeps chosen items out of play by refusing to craft them and refusing to move them between inventory slots and containers. Administrators manage the list in game or in the configuration file. A bypass permission lets staff handle blacklisted items.

## Features

- Blocks crafting through `CanCraft` and moving through `CanMoveItem`; each can be turned off.
- Shortnames are validated for characters and length, and checked against the game's item list.
- `/blacklist list | add | remove` for administrators; changes are saved to the configuration.
- Messages to the player, rate limited per player.
- A bypass permission and a separate admin permission.
- Cheap hot path: the move hook returns immediately when nothing is listed or the item is not listed.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/blacklist list` | `itemblacklist.admin` | Lists blacklisted shortnames. |
| `/blacklist add <shortname>` | `itemblacklist.admin` | Adds a known item shortname and saves the configuration. |
| `/blacklist remove <shortname>` | `itemblacklist.admin` | Removes a shortname and saves the configuration. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `itemblacklist.bypass` | Ignored by both the craft and the move rules. |
| `itemblacklist.admin` | May use `/blacklist`. |

## Configuration

File: `oxide/config/ItemBlacklist.json` (Carbon: `carbon/configs/ItemBlacklist.json`).

- **Blacklisted item shortnames**: internal names such as `rocket.launcher`, not display names. Lower-cased and trimmed; malformed entries are ignored with a warning; unknown names are kept but warned about. At most 200 entries are used.
- **Block crafting** and **Block moving**: switch each rule.
- **Seconds between messages**: 1 to 600.

**ItemBlacklist.config.example.json** (complete file)

```json
{
  "Blacklisted item shortnames": [
    "rocket.launcher",
    "explosive.timed"
  ],
  "Block crafting": true,
  "Block moving": true,
  "Seconds between messages": 5
}
```

## Dependencies

None.

## Installation

1. Copy `ItemBlacklist.cs` into `oxide/plugins` (Carbon: `carbon/plugins`).
   - Windows (PowerShell): `Copy-Item .\ItemBlacklist.cs "C:\rustserver\oxide\plugins\ItemBlacklist.cs"`
   - Ubuntu (bash): `cp ./ItemBlacklist.cs ~/rustserver/oxide/plugins/ItemBlacklist.cs`
2. Check the console for the load message or a compiler error.
3. Edit the generated configuration if you like.
4. Grant permissions: `oxide.grant group admin itemblacklist.admin` and `oxide.grant group admin itemblacklist.bypass` (Carbon: `c.grant group ...`).
5. Reload after file edits: `oxide.reload ItemBlacklist` (Carbon: `c.reload ItemBlacklist`).

Replace the example paths with your own server folder.

## Customization

- Fill the list with your own shortnames, or switch off moving to block crafting only.
- Change the message texts in `oxide/lang/en/ItemBlacklist.json`.
- Change `MaxListed` or the message interval.
- Add rules per container type once you have confirmed the container members in your IDE.

## Expected behavior

If the plugin loads you should see a configuration file. A normal player trying to craft a blacklisted item should be refused with a message; trying to drag a blacklisted item to another slot should snap back with a message. A holder of the bypass permission should be unaffected. `/blacklist add foo` should answer that the item is unknown; `/blacklist add wood` should add it and write the file.

## Known limitations

- Moving blocks every move of a listed item, including organising the inventory and dropping through the move route; items already owned stay in place but cannot be rearranged. Items can still enter inventories by other routes (looting without the move path, admin spawns, other plugins).
- Only the first documented `CanCraft` form is handled; the `(PlayerBlueprints, ItemDefinition, int)` form carries no crafter and is not implemented. How Oxide delivers that three-argument call to this four-parameter method is not confirmed; check the console for hook errors after crafting on a test server.
- `CanMoveItem` is a hot hook; keep the list short.
- The player is found with `ItemCrafter.owner` and `PlayerInventory.baseEntity`, both unconfirmed. If they are wrong the plugin will not compile or will treat the player as unknown; the blacklist still applies but bypass and messages do not.
- `/blacklist add` writes the whole configuration file, so comments added by hand are lost (JSON has none anyway).

## Qualification status

- Source-reviewed only; not compiled; not executed on a Rust server.
- Oxide status: source-level compatible in intent, not run.
- Carbon status: not run.
- Unverified assumptions that matter here: `ItemCrafter.owner`; `PlayerInventory.baseEntity`; `ItemBlueprint.targetItem.shortname`; `Item.info.shortname`; `ItemManager.FindItemDefinition`; `BasePlayer.ChatMessage` and `IsConnected`; the exact `CanMoveItem` parameter types on your Rust build; and that Carbon fires `CanCraft` and `CanMoveItem` identically.


## Source files

### ItemBlacklist.config.example.json

```json
{
  "Blacklisted item shortnames": [
    "rocket.launcher",
    "explosive.timed"
  ],
  "Block crafting": true,
  "Block moving": true,
  "Seconds between messages": 5
}
```

### ItemBlacklist.cs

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
    // ItemBlacklist by WildCat Studio (unofficial; not made by or endorsed by Facepunch).
    // Source-reviewed only: not compiled, not executed on a Rust server.
    [Info("ItemBlacklist", "WildCat Studio", "1.0.0")]
    [Description("Blocks configured items from being crafted or moved, with shortname validation and an admin bypass.")]
    public class ItemBlacklist : RustPlugin
    {
        private const string PermBypass = "itemblacklist.bypass";
        private const string PermAdmin = "itemblacklist.admin";
        private const int MaxListed = 200;

        private PluginConfig _config;
        private readonly HashSet<string> _blocked = new HashSet<string>();
        private readonly Dictionary<ulong, DateTime> _lastNotice = new Dictionary<ulong, DateTime>();

        private class PluginConfig
        {
            // CUSTOMIZE: item shortnames to blacklist (not display names).
            [JsonProperty("Blacklisted item shortnames", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> Items = new List<string> { "rocket.launcher", "explosive.timed" };

            // CUSTOMIZE: refuse to craft blacklisted items.
            [JsonProperty("Block crafting")]
            public bool BlockCrafting = true;

            // CUSTOMIZE: refuse to move blacklisted items between slots and containers.
            [JsonProperty("Block moving")]
            public bool BlockMoving = true;

            // CUSTOMIZE: seconds between two messages to the same player.
            [JsonProperty("Seconds between messages")]
            public int NoticeSeconds = 5;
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
                ["CraftBlocked"] = "{0} cannot be crafted on this server.",
                ["MoveBlocked"] = "{0} cannot be moved on this server.",
                ["NoPermission"] = "You do not have permission to use this command.",
                ["Usage"] = "Usage: /blacklist list | add <shortname> | remove <shortname>",
                ["ListHeader"] = "Blacklisted items ({0}): {1}",
                ["ListEmpty"] = "The blacklist is empty.",
                ["BadName"] = "'{0}' is not a valid item shortname.",
                ["UnknownItem"] = "'{0}' is not an item the game knows.",
                ["Added"] = "Added {0} to the blacklist.",
                ["AlreadyListed"] = "{0} is already on the blacklist.",
                ["Removed"] = "Removed {0} from the blacklist.",
                ["NotListed"] = "{0} is not on the blacklist.",
                ["ListFull"] = "The blacklist is full ({0} entries)."
            }, this, "en");
        }

        private void Init()
        {
            permission.RegisterPermission(PermBypass, this);
            permission.RegisterPermission(PermAdmin, this);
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

            _config.NoticeSeconds = Math.Max(1, Math.Min(600, _config.NoticeSeconds));
            if (_config.Items == null) { _config.Items = new List<string>(); }

            RebuildSet();
        }

        private void Unload()
        {
            _lastNotice.Clear();
            _blocked.Clear();
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null) { _lastNotice.Remove(player.userID); }
        }

        // ---------------------------------------------------------------- hooks

        // Signature as documented for Oxide: object CanCraft(ItemCrafter, ItemBlueprint, int, bool).
        // A bool return overrides the game: false denies, true FORCES allow. Return false or null only.
        private object CanCraft(ItemCrafter crafter, ItemBlueprint bp, int amount, bool free)
        {
            if (!_config.BlockCrafting || _blocked.Count == 0) { return null; }

            string shortname = GetBlueprintShortname(bp);
            if (shortname == null || !_blocked.Contains(shortname)) { return null; }

            BasePlayer player = GetCrafterPlayer(crafter);
            if (player != null && permission.UserHasPermission(player.UserIDString, PermBypass)) { return null; }

            Notify(player, "CraftBlocked", shortname);
            return false;
        }

        // Signature as documented for Oxide: object CanMoveItem(Item, PlayerInventory, ItemContainerId, int, int, ItemMoveModifier).
        // ANY non-null return cancels the move. This hook is HOT (every inventory move), so the
        // cheapest checks come first and the permission lookup only happens for listed items.
        private object CanMoveItem(Item item, PlayerInventory playerLoot, ItemContainerId targetContainer, int targetSlot, int amount, ItemMoveModifier modifier)
        {
            if (!_config.BlockMoving || _blocked.Count == 0 || item == null) { return null; }

            string shortname = GetItemShortname(item);
            if (shortname == null || !_blocked.Contains(shortname)) { return null; }

            BasePlayer player = GetInventoryPlayer(playerLoot);
            if (player != null && permission.UserHasPermission(player.UserIDString, PermBypass)) { return null; }

            Notify(player, "MoveBlocked", shortname);
            return false;
        }

        // ---------------------------------------------------------------- command

        [ChatCommand("blacklist")]
        private void CmdBlacklist(BasePlayer player, string command, string[] args)
        {
            if (player == null) { return; }

            string id = player.UserIDString;
            if (!permission.UserHasPermission(id, PermAdmin))
            {
                player.ChatMessage(Msg("NoPermission", id));
                return;
            }

            if (args == null || args.Length == 0 || args.Length > 2)
            {
                player.ChatMessage(Msg("Usage", id));
                return;
            }

            string action = args[0].ToLowerInvariant();
            if (action == "list" && args.Length == 1)
            {
                List<string> names = new List<string>(_blocked);
                names.Sort(StringComparer.Ordinal);
                player.ChatMessage(names.Count == 0
                    ? Msg("ListEmpty", id)
                    : Msg("ListHeader", id, names.Count, string.Join(", ", names.ToArray())));
                return;
            }

            if ((action != "add" && action != "remove") || args.Length != 2)
            {
                player.ChatMessage(Msg("Usage", id));
                return;
            }

            string name = args[1].Trim().ToLowerInvariant();
            if (!IsValidShortname(name))
            {
                player.ChatMessage(Msg("BadName", id, TrimForChat(args[1])));
                return;
            }

            if (action == "add")
            {
                if (!IsKnownItem(name))
                {
                    player.ChatMessage(Msg("UnknownItem", id, name));
                }
                else if (_blocked.Contains(name))
                {
                    player.ChatMessage(Msg("AlreadyListed", id, name));
                }
                else if (_blocked.Count >= MaxListed)
                {
                    player.ChatMessage(Msg("ListFull", id, MaxListed));
                }
                else
                {
                    _config.Items.Add(name);
                    RebuildSet();
                    SaveConfig();
                    player.ChatMessage(Msg("Added", id, name));
                }

                return;
            }

            if (!_blocked.Contains(name))
            {
                player.ChatMessage(Msg("NotListed", id, name));
                return;
            }

            _config.Items.RemoveAll(entry => string.Equals((entry ?? string.Empty).Trim(), name, StringComparison.OrdinalIgnoreCase));
            RebuildSet();
            SaveConfig();
            player.ChatMessage(Msg("Removed", id, name));
        }

        // ---------------------------------------------------------------- helpers

        // Builds the fast lookup set from the configured list, dropping bad entries with a warning.
        private void RebuildSet()
        {
            _blocked.Clear();
            foreach (string raw in _config.Items)
            {
                string name = (raw ?? string.Empty).Trim().ToLowerInvariant();
                if (name.Length == 0) { continue; }

                if (!IsValidShortname(name))
                {
                    PrintWarning("Ignoring malformed shortname in the configuration: " + TrimForChat(name));
                    continue;
                }

                if (!IsKnownItem(name))
                {
                    PrintWarning("Shortname is not a known item and will never match: " + name);
                }

                if (_blocked.Count < MaxListed) { _blocked.Add(name); }
            }
        }

        // Letters, digits, dot, underscore and hyphen only, at most 64 characters.
        private static bool IsValidShortname(string name)
        {
            if (string.IsNullOrEmpty(name) || name.Length > 64) { return false; }

            foreach (char c in name)
            {
                bool ok = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '.' || c == '_' || c == '-';
                if (!ok) { return false; }
            }

            return true;
        }

        private static string TrimForChat(string text)
        {
            string cleaned = (text ?? string.Empty).Replace("<", string.Empty).Replace(">", string.Empty);
            return cleaned.Length > 32 ? cleaned.Substring(0, 32) : cleaned;
        }

        private void Notify(BasePlayer player, string key, string shortname)
        {
            if (player == null || !player.IsConnected) { return; }

            DateTime now = DateTime.UtcNow;
            DateTime last;
            if (_lastNotice.TryGetValue(player.userID, out last) && (now - last).TotalSeconds < _config.NoticeSeconds)
            {
                return;
            }

            _lastNotice[player.userID] = now;
            player.ChatMessage(Msg(key, player.UserIDString, shortname));
        }

        // UNVERIFIED: ItemCrafter.owner is a guess; the sources used for this project do not confirm how to get the
        // player from an ItemCrafter. Confirm in your IDE. Null means no bypass and no message,
        // so the blacklist still applies (the safe failure).
        private static BasePlayer GetCrafterPlayer(ItemCrafter crafter)
        {
            return crafter != null ? crafter.owner : null;
        }

        // UNVERIFIED: PlayerInventory.baseEntity as the owning player. Confirm in your IDE.
        private static BasePlayer GetInventoryPlayer(PlayerInventory inventory)
        {
            return inventory != null ? inventory.baseEntity : null;
        }

        // UNVERIFIED: ItemBlueprint.targetItem.shortname. Confirm in your IDE.
        private static string GetBlueprintShortname(ItemBlueprint bp)
        {
            return bp != null && bp.targetItem != null ? bp.targetItem.shortname : null;
        }

        // UNVERIFIED: Item.info.shortname. Confirm in your IDE.
        private static string GetItemShortname(Item item)
        {
            return item.info != null ? item.info.shortname : null;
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

Repository folder: [academy/projects/P19-ItemBlacklist](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P19-ItemBlacklist)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
