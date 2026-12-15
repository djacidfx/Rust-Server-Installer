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
