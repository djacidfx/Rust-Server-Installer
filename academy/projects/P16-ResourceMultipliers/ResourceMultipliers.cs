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
