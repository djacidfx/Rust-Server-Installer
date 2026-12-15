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
