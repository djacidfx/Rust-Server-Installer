// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// PlayerHud - a small CUI heads-up display that refreshes on a timer.
// Framework: Oxide RustPlugin style (Carbon reuses the Oxide CUI namespace; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is unofficial and is not affiliated with Facepunch, Oxide or Carbon.
using System;
using System.Collections.Generic;
using System.Globalization;
using Newtonsoft.Json;
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("PlayerHud", "WildCat Studio", "1.0.0")]
    [Description("Shows a small configurable HUD line (online players, health, clock) and refreshes it on a timer.")]
    public class PlayerHud : RustPlugin
    {
        #region Constants and state

        private const string PermUse = "playerhud.use";
        private const string RootName = "PlayerHud_Root";
        private const string LabelName = "PlayerHud_Label";

        // CUSTOMIZE: the CUI layer the HUD is attached to. "Hud" is the default parent in the Oxide
        // source; the Oxide docs also show "Overlay", which draws in front of most UI.
        private const string Layer = "Hud";

        private ConfigData _config;
        private Timer _tick;

        // Player id -> the text currently shown. A player is in this dictionary only while
        // our UI exists on their screen.
        private readonly Dictionary<ulong, string> _shown = new Dictionary<ulong, string>();

        // Players who typed /hud off. Kept in memory only (see Known limitations in the README).
        private readonly HashSet<ulong> _hidden = new HashSet<ulong>();

        #endregion

        #region Configuration

        private class ConfigData
        {
            // CUSTOMIZE: choose what the HUD shows.
            [JsonProperty("Show online player count")]
            public bool ShowOnline = true;

            [JsonProperty("Show health")]
            public bool ShowHealth = true;

            [JsonProperty("Show server clock")]
            public bool ShowClock = true;

            // CUSTOMIZE: .NET time format, for example "HH:mm" or "hh:mm tt".
            [JsonProperty("Clock format")]
            public string ClockFormat = "HH:mm";

            // CUSTOMIZE: how often the HUD is refreshed. Lower values cost more.
            [JsonProperty("Update interval (seconds)")]
            public float UpdateSeconds = 2f;

            [JsonProperty("Separator")]
            public string Separator = " | ";

            // CUSTOMIZE: position and size as fractions of the screen (x y).
            [JsonProperty("Anchor min (x y)")]
            public string AnchorMin = "0.01 0.95";

            [JsonProperty("Anchor max (x y)")]
            public string AnchorMax = "0.30 0.99";

            [JsonProperty("Background color (r g b a)")]
            public string BackgroundColor = "0 0 0 0.45";

            [JsonProperty("Text color (r g b a)")]
            public string TextColor = "1 1 1 1";

            [JsonProperty("Font size")]
            public int FontSize = 14;
        }

        protected override void LoadDefaultConfig()
        {
            _config = new ConfigData();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(_config, true);
        }

        private void LoadSettings()
        {
            bool parsed = true;
            try
            {
                _config = Config.ReadObject<ConfigData>();
            }
            catch (Exception ex)
            {
                parsed = false;
                _config = null;
                PrintWarning("Could not read the config file: " + ex.GetType().Name);
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
            }
            if (_config == null)
            {
                _config = new ConfigData();
                parsed = false;
            }

            _config.UpdateSeconds = Mathf.Clamp(_config.UpdateSeconds, 1f, 60f);
            _config.FontSize = Mathf.Clamp(_config.FontSize, 8, 30);
            if (_config.Separator == null || _config.Separator.Length > 10) _config.Separator = " | ";
            _config.AnchorMin = PairOr(_config.AnchorMin, "0.01 0.95");
            _config.AnchorMax = PairOr(_config.AnchorMax, "0.30 0.99");
            _config.BackgroundColor = QuadOr(_config.BackgroundColor, "0 0 0 0.45");
            _config.TextColor = QuadOr(_config.TextColor, "1 1 1 1");

            // A bad clock format would throw every tick, so test it once here.
            try
            {
                DateTime.Now.ToString(_config.ClockFormat ?? "", CultureInfo.InvariantCulture);
                if (string.IsNullOrWhiteSpace(_config.ClockFormat) || _config.ClockFormat.Length > 20) throw new FormatException();
            }
            catch (FormatException)
            {
                PrintWarning("Invalid clock format; using HH:mm.");
                _config.ClockFormat = "HH:mm";
            }

            if (parsed) SaveConfig();
        }

        // Accept exactly N space-separated numbers, otherwise use the fallback.
        private static string NumbersOr(string value, int count, string fallback)
        {
            if (string.IsNullOrWhiteSpace(value)) return fallback;
            string[] parts = value.Trim().Split(' ');
            if (parts.Length != count) return fallback;
            foreach (string part in parts)
            {
                float number;
                if (!float.TryParse(part, NumberStyles.Float, CultureInfo.InvariantCulture, out number)) return fallback;
                if (number < 0f || number > 1f) return fallback; // anchors and colour channels are fractions from 0 to 1
            }
            return value.Trim();
        }

        private static string PairOr(string value, string fallback) { return NumbersOr(value, 2, fallback); }
        private static string QuadOr(string value, string fallback) { return NumbersOr(value, 4, fallback); }

        #endregion

        #region Localization

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to use the HUD.",
                ["Online"] = "Online: {0}",
                ["Health"] = "HP: {0}",
                ["Clock"] = "Time: {0}",
                ["HudOn"] = "HUD shown.",
                ["HudOff"] = "HUD hidden. Type /hud to show it again.",
                ["Usage"] = "Usage: /hud [on|off]"
            }, this, "en");
        }

        private string Msg(BasePlayer player, string key, params object[] args)
        {
            string text = lang.GetMessage(key, this, player != null ? player.UserIDString : null);
            return args != null && args.Length > 0 ? string.Format(text, args) : text;
        }

        #endregion

        #region Lifecycle

        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
        }

        private void Loaded()
        {
            LoadSettings();
        }

        // Also called on a runtime reload when the server is already running, so players who are
        // online at that moment get the HUD without reconnecting.
        private void OnServerInitialized()
        {
            if (_tick != null) _tick.Destroy();
            _tick = timer.Every(_config.UpdateSeconds, UpdateAll);
            UpdateAll();
        }

        private void Unload()
        {
            if (_tick != null) _tick.Destroy();
            foreach (BasePlayer player in BasePlayer.activePlayerList)
            {
                if (player != null) RemoveHud(player);
            }
            _shown.Clear();
            _hidden.Clear();
        }

        // Documented Oxide hook: void OnPlayerDisconnected(BasePlayer basePlayer, string strReason)
        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            _shown.Remove(player.userID); // the client's UI disappears with the connection
            _hidden.Remove(player.userID);
        }

        // Documented Oxide hook: void OnPlayerSleepEnded(BasePlayer instance)
        // Shows the HUD as soon as a player wakes up instead of waiting for the next timer tick.
        private void OnPlayerSleepEnded(BasePlayer player)
        {
            if (player != null) Refresh(player, CountOnline());
        }

        #endregion

        #region Commands

        [ChatCommand("hud")]
        private void CmdHud(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                Say(player, Msg(player, "NoPermission"));
                return;
            }
            if (args != null && args.Length > 1)
            {
                Say(player, Msg(player, "Usage"));
                return;
            }

            bool show;
            if (args == null || args.Length == 0) show = _hidden.Contains(player.userID); // toggle
            else if (args[0].Equals("on", StringComparison.OrdinalIgnoreCase)) show = true;
            else if (args[0].Equals("off", StringComparison.OrdinalIgnoreCase)) show = false;
            else
            {
                Say(player, Msg(player, "Usage"));
                return;
            }

            if (show)
            {
                _hidden.Remove(player.userID);
                Refresh(player, CountOnline());
                Say(player, Msg(player, "HudOn"));
            }
            else
            {
                _hidden.Add(player.userID);
                RemoveHud(player);
                Say(player, Msg(player, "HudOff"));
            }
        }

        #endregion

        #region Updating

        // Runs every UpdateSeconds on the main thread. The online count is computed once per tick
        // and shared, and a player's UI is only re-sent when its text actually changed.
        private void UpdateAll()
        {
            int online = CountOnline();
            foreach (BasePlayer player in BasePlayer.activePlayerList)
            {
                if (player != null) Refresh(player, online);
            }
        }

        private void Refresh(BasePlayer player, int online)
        {
            if (!ShouldShow(player))
            {
                RemoveHud(player);
                return;
            }

            string text = BuildText(player, online);
            if (text.Length == 0) // every item is switched off in the config: show nothing, not an empty box
            {
                RemoveHud(player);
                return;
            }
            string current;
            if (_shown.TryGetValue(player.userID, out current) && current == text) return; // nothing changed

            RemoveHud(player);
            if (CuiHelper.AddUi(player, BuildUi(text))) _shown[player.userID] = text;
        }

        // A player sees the HUD when connected, awake, alive, allowed, and not opted out.
        // The permission is looked up on every refresh, so a revoked permission takes effect
        // at the next tick without any extra code.
        // UNVERIFIED: IsSleeping() and IsAlive() come from the game assembly; IsAlive() appears in
        // Oxide's own source, IsSleeping() is not confirmed. Confirm both in your IDE.
        private bool ShouldShow(BasePlayer player)
        {
            return player.IsConnected
                && player.IsAlive()
                && !player.IsSleeping()
                && !_hidden.Contains(player.userID)
                && permission.UserHasPermission(player.UserIDString, PermUse);
        }

        private string BuildText(BasePlayer player, int online)
        {
            var parts = new List<string>();
            if (_config.ShowOnline) parts.Add(Msg(player, "Online", online));
            if (_config.ShowHealth) parts.Add(Msg(player, "Health", Mathf.CeilToInt(player.health)));
            if (_config.ShowClock) parts.Add(Msg(player, "Clock", DateTime.Now.ToString(_config.ClockFormat, CultureInfo.InvariantCulture)));
            return string.Join(_config.Separator, parts.ToArray());
        }

        private CuiElementContainer BuildUi(string text)
        {
            var container = new CuiElementContainer();
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = _config.BackgroundColor },
                RectTransform = new CuiRectTransformComponent { AnchorMin = _config.AnchorMin, AnchorMax = _config.AnchorMax }
            }, Layer, RootName);
            container.Add(new CuiLabel
            {
                Text = new CuiTextComponent
                {
                    Text = text,
                    FontSize = _config.FontSize,
                    Align = TextAnchor.MiddleCenter,
                    Color = _config.TextColor
                },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0 0", AnchorMax = "1 1" }
            }, RootName, LabelName);
            return container;
        }

        // Removes our UI from one player (safe to call when nothing is shown).
        private void RemoveHud(BasePlayer player)
        {
            if (!_shown.Remove(player.userID)) return;
            CuiHelper.DestroyUi(player, LabelName);
            CuiHelper.DestroyUi(player, RootName);
        }

        #endregion

        #region Helpers

        private int CountOnline()
        {
            int count = 0;
            foreach (BasePlayer player in BasePlayer.activePlayerList)
            {
                if (player != null) count++;
            }
            return count;
        }

        // UNVERIFIED: BasePlayer.ChatMessage(string) is widely used but is not confirmed by the
        // Oxide or Carbon documentation. Confirm in your IDE.
        private void Say(BasePlayer player, string text)
        {
            if (player == null || !player.IsConnected) return;
            player.ChatMessage(text);
        }

        #endregion
    }
}
