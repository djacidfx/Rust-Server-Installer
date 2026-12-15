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
    [Info("CraftingRules", "WildCat Studio", "1.0.0")]
    [Description("Blocks chosen items from being crafted and limits the amount per craft order.")]
    public class CraftingRules : RustPlugin
    {
        private PluginConfig _config;
        private HashSet<string> _blocked = new HashSet<string>();
        private int _finishedCrafts;
        private int _deniedCrafts;

        private class PluginConfig
        {
            [JsonProperty("Blocked item shortnames", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> BlockedShortnames = new List<string> { "rocket.launcher" };

            [JsonProperty("Maximum amount per craft order (0 means no limit)")]
            public int MaxAmountPerOrder = 0;

            [JsonProperty("Log every denied craft to the console")]
            public bool LogDenied = true;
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

            if (_config.MaxAmountPerOrder < 0)
            {
                _config.MaxAmountPerOrder = 0;
            }

            _blocked.Clear();
            foreach (string name in _config.BlockedShortnames)
            {
                if (!string.IsNullOrWhiteSpace(name))
                {
                    _blocked.Add(name.Trim().ToLowerInvariant());
                }
            }
        }

        private void Unload()
        {
            Puts("CraftingRules unloading. Crafts finished: " + _finishedCrafts + ", crafts denied: " + _deniedCrafts + ".");
        }

        // Question asked before a craft order is accepted (crafter, blueprint, amount, free).
        // Return false to deny. Return null for "no opinion". Never return true here.
        private object CanCraft(ItemCrafter crafter, ItemBlueprint bp, int amount, bool free)
        {
            if (_config.MaxAmountPerOrder > 0 && amount > _config.MaxAmountPerOrder)
            {
                return Deny("order of " + amount + " is above the limit of " + _config.MaxAmountPerOrder);
            }

            if (_blocked.Count == 0 || bp == null || bp.targetItem == null)
            {
                return null;
            }

            if (_blocked.Contains(bp.targetItem.shortname))
            {
                return Deny(bp.targetItem.shortname + " is blocked");
            }

            return null;
        }

        // Second documented form of the same hook (blueprints, item definition, skin id).
        private object CanCraft(PlayerBlueprints blueprints, ItemDefinition definition, int skinItemId)
        {
            if (_blocked.Count == 0 || definition == null)
            {
                return null;
            }

            if (_blocked.Contains(definition.shortname))
            {
                return Deny(definition.shortname + " is blocked");
            }

            return null;
        }

        // Notification after an order has produced its item.
        private void OnItemCraftFinished(ItemCraftTask task, Item item, ItemCrafter crafter)
        {
            _finishedCrafts++;
        }

        private object Deny(string reason)
        {
            _deniedCrafts++;
            if (_config.LogDenied)
            {
                Puts("Craft denied: " + reason + ".");
            }

            return false;
        }
    }
}
