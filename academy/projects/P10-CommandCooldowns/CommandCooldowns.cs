// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// CommandCooldowns - Academy project P10 (intermediate)
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an independent, unofficial educational resource.
//
// What it does: a small reusable cooldown helper (the nested class CooldownTracker) that two
// demo commands use: /tip and /callstaff. Copy CooldownTracker into your own plugins to limit
// how often a player may run a command.
// It shows: a monotonic clock, per-player and per-command cooldown records, a bypass permission,
// cleanup when a player disconnects (running cooldowns are kept) and when the plugin unloads, and the rule
// "validate first, then spend the cooldown".

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Text;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("CommandCooldowns", "WildCat Studio", "1.0.0")]
    [Description("A reusable per-player command cooldown helper, demonstrated by /tip and /callstaff.")]
    public class CommandCooldowns : RustPlugin
    {
        #region Cooldown helper (reusable)

        // Remembers, for each player and each command key, the moment the cooldown ends.
        // Times are plain seconds on the caller's clock, so the class has no game dependencies.
        private sealed class CooldownTracker
        {
            private readonly Dictionary<string, Dictionary<string, double>> _until =
                new Dictionary<string, Dictionary<string, double>>();

            // Returns true and starts the cooldown when the player may run the command now.
            // Returns false and the seconds still to wait when the cooldown is running.
            // A length of 0 or less means "no cooldown".
            public bool TryUse(string playerId, string key, double now, double seconds, out double remaining)
            {
                remaining = 0;
                if (string.IsNullOrEmpty(playerId) || string.IsNullOrEmpty(key))
                {
                    return false;   // refuse unknown callers instead of guessing
                }
                if (seconds <= 0)
                {
                    return true;
                }

                Dictionary<string, double> keys;
                if (!_until.TryGetValue(playerId, out keys))
                {
                    keys = new Dictionary<string, double>();
                    _until[playerId] = keys;
                }

                double end;
                if (keys.TryGetValue(key, out end) && end > now)
                {
                    remaining = end - now;
                    return false;
                }
                keys[key] = now + seconds;
                return true;
            }

            // Forgets everything about one player (call when they disconnect).
            public void Clear(string playerId)
            {
                if (playerId != null)
                {
                    _until.Remove(playerId);
                }
            }

            // Forgets a player's finished cooldowns but keeps the ones still running, so leaving and
            // rejoining cannot be used to skip a wait. Call it when a player disconnects.
            public void Release(string playerId, double now)
            {
                Dictionary<string, double> keys;
                if (playerId == null || !_until.TryGetValue(playerId, out keys))
                {
                    return;
                }

                List<string> done = new List<string>();
                foreach (KeyValuePair<string, double> entry in keys)
                {
                    if (entry.Value <= now)
                    {
                        done.Add(entry.Key);
                    }
                }
                foreach (string key in done)
                {
                    keys.Remove(key);
                }
                if (keys.Count == 0)
                {
                    _until.Remove(playerId);
                }
            }

            // Forgets everyone (call from Unload).
            public void ClearAll()
            {
                _until.Clear();
            }

            // Removes finished cooldowns; useful if you also keep records for players who stay online for days.
            public void Prune(double now)
            {
                List<string> emptyPlayers = new List<string>();
                foreach (KeyValuePair<string, Dictionary<string, double>> player in _until)
                {
                    List<string> done = new List<string>();
                    foreach (KeyValuePair<string, double> entry in player.Value)
                    {
                        if (entry.Value <= now)
                        {
                            done.Add(entry.Key);
                        }
                    }
                    foreach (string key in done)
                    {
                        player.Value.Remove(key);
                    }
                    if (player.Value.Count == 0)
                    {
                        emptyPlayers.Add(player.Key);
                    }
                }
                foreach (string id in emptyPlayers)
                {
                    _until.Remove(id);
                }
            }

            public int PlayerCount
            {
                get { return _until.Count; }
            }
        }

        #endregion

        #region Fields

        private const string PermUse = "commandcooldowns.use";
        private const string PermStaff = "commandcooldowns.staff";
        private const string PermBypass = "commandcooldowns.bypass";

        private const string KeyTip = "tip";
        private const string KeyCall = "callstaff";

        private Configuration _config;
        private bool _configReadFailed;
        private CooldownTracker _cooldowns = new CooldownTracker();
        private readonly Stopwatch _clock = Stopwatch.StartNew();   // keeps counting even if the system clock changes
        private readonly System.Random _random = new System.Random();
        private Timer _pruneTimer;

        // Seconds since the plugin loaded.
        private double Now
        {
            get { return _clock.Elapsed.TotalSeconds; }
        }

        #endregion

        #region Configuration

        private class Configuration
        {
            // CUSTOMIZE: seconds a player must wait between /tip uses (0 - 3600; 0 = no cooldown).
            [JsonProperty("Tip cooldown in seconds")]
            public int TipCooldown = 15;

            // CUSTOMIZE: seconds between /callstaff uses (0 - 3600).
            [JsonProperty("Call staff cooldown in seconds")]
            public int CallCooldown = 120;

            // CUSTOMIZE: longest /callstaff message (10 - 200).
            [JsonProperty("Maximum call message length")]
            public int MaxCallLength = 100;

            [JsonProperty("Tips")]
            public List<string> Tips = new List<string>();

            public static Configuration CreateDefault()
            {
                Configuration config = new Configuration();
                // CUSTOMIZE: the tips /tip chooses from.
                config.Tips.Add("A furnace burns wood slowly; load it before you log out.");
                config.Tips.Add("Sleeping bags let you respawn close to your base.");
                config.Tips.Add("Keep a few bandages in your belt for emergencies.");
                return config;
            }
        }

        protected override void LoadDefaultConfig()
        {
            _config = Configuration.CreateDefault();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();
            _configReadFailed = false;
            try
            {
                _config = Config.ReadObject<Configuration>();
            }
            catch (Exception ex)
            {
                _configReadFailed = true;
                PrintWarning("The configuration file could not be read (" + ex.GetType().Name + "). Using defaults until it is fixed.");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
            }
            if (_config == null)
            {
                _config = Configuration.CreateDefault();
            }
            if (Validate(_config))
            {
                SaveConfig();
            }
        }

        protected override void SaveConfig()
        {
            if (_config == null || _configReadFailed)
            {
                return;
            }
            Config.WriteObject(_config, true);
        }

        private bool Validate(Configuration config)
        {
            bool changed = false;
            changed |= Clamp(ref config.TipCooldown, 0, 3600);
            changed |= Clamp(ref config.CallCooldown, 0, 3600);
            changed |= Clamp(ref config.MaxCallLength, 10, 200);

            List<string> tips = new List<string>();
            if (config.Tips != null)
            {
                foreach (string tip in config.Tips)
                {
                    if (!string.IsNullOrWhiteSpace(tip))
                    {
                        tips.Add(tip.Trim());
                    }
                }
            }
            if (tips.Count == 0)
            {
                tips = Configuration.CreateDefault().Tips;
            }
            if (config.Tips == null || tips.Count != config.Tips.Count)
            {
                changed = true;
            }
            config.Tips = tips;
            return changed;
        }

        private static bool Clamp(ref int value, int min, int max)
        {
            int original = value;
            value = Math.Max(min, Math.Min(max, value));
            return value != original;
        }

        #endregion

        #region Localization

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to use this command.",
                ["Cooldown"] = "Please wait {0} more second(s) before using /{1} again.",
                ["Tip"] = "Tip: {0}",
                ["CallUsage"] = "Usage: /callstaff <message>",
                ["CallTooLong"] = "Your message is too long. The maximum is {0} characters.",
                ["CallNoStaff"] = "No staff members are online right now.",
                ["CallSent"] = "Your call was sent to {0} staff member(s).",
                ["CallReceived"] = "<color=#ff8855>[Staff call]</color> {0}: {1}"
            }, this);
        }

        private string Msg(string key, string userId, params object[] args)
        {
            string text = lang.GetMessage(key, this, userId);
            if (args == null || args.Length == 0)
            {
                return text;
            }
            try
            {
                return string.Format(text, args);
            }
            catch (FormatException)
            {
                return text;
            }
        }

        #endregion

        #region Lifecycle

        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
            permission.RegisterPermission(PermStaff, this);
            permission.RegisterPermission(PermBypass, this);
        }

        private void OnServerInitialized()
        {
            // Housekeeping: drop finished cooldowns every five minutes.
            _pruneTimer = timer.Every(300f, () => _cooldowns.Prune(Now));
        }

        private void Unload()
        {
            if (_pruneTimer != null)
            {
                timer.Destroy(ref _pruneTimer);
            }
            _cooldowns.ClearAll();
            _config = null;
        }

        #endregion

        #region Hooks

        // Drop a leaving player's finished cooldowns. Running ones are kept (the five-minute prune removes
        // them later), so reconnecting does not reset a wait.
        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null)
            {
                _cooldowns.Release(player.UserIDString, Now);
            }
        }

        #endregion

        #region Commands

        // /tip - shows a random tip. Cooldown: "Tip cooldown in seconds".
        [ChatCommand("tip")]
        private void CmdTip(BasePlayer player, string command, string[] args)
        {
            if (!Allowed(player, PermUse))
            {
                return;
            }
            if (!SpendCooldown(player, KeyTip, _config.TipCooldown))
            {
                return;
            }
            string tip = _config.Tips[_random.Next(_config.Tips.Count)];
            player.ChatMessage(Msg("Tip", player.UserIDString, tip));
        }

        // /callstaff <message> - tells online staff that help is needed. Cooldown: "Call staff cooldown in seconds".
        [ChatCommand("callstaff")]
        private void CmdCallStaff(BasePlayer player, string command, string[] args)
        {
            if (!Allowed(player, PermUse))
            {
                return;
            }

            // 1. Validate the input first, so a typing mistake does not use up the cooldown.
            string text = args == null ? string.Empty : CleanText(string.Join(" ", args));
            if (text.Length == 0)
            {
                player.ChatMessage(Msg("CallUsage", player.UserIDString));
                return;
            }
            if (text.Length > _config.MaxCallLength)
            {
                player.ChatMessage(Msg("CallTooLong", player.UserIDString, _config.MaxCallLength));
                return;
            }

            // 2. Find who would receive it; if nobody, say so and do not use the cooldown either.
            List<BasePlayer> staff = new List<BasePlayer>();
            foreach (BasePlayer other in BasePlayer.activePlayerList)
            {
                if (other != null && other.IsConnected && permission.UserHasPermission(other.UserIDString, PermStaff))
                {
                    staff.Add(other);
                }
            }
            if (staff.Count == 0)
            {
                player.ChatMessage(Msg("CallNoStaff", player.UserIDString));
                return;
            }

            // 3. Only now check and start the cooldown.
            if (!SpendCooldown(player, KeyCall, _config.CallCooldown))
            {
                return;
            }

            string name = CleanText(player.displayName);
            foreach (BasePlayer member in staff)
            {
                member.ChatMessage(Msg("CallReceived", member.UserIDString, name, text));
            }
            player.ChatMessage(Msg("CallSent", player.UserIDString, staff.Count));
        }

        #endregion

        #region Helpers

        private bool Allowed(BasePlayer player, string perm)
        {
            if (player == null || _config == null)
            {
                return false;
            }
            if (!permission.UserHasPermission(player.UserIDString, perm))
            {
                player.ChatMessage(Msg("NoPermission", player.UserIDString));
                return false;
            }
            return true;
        }

        // Checks the cooldown for this player and command. Tells the player how long to wait when blocked.
        private bool SpendCooldown(BasePlayer player, string key, int seconds)
        {
            // Players with the bypass permission are never limited (for administrators and tests).
            if (permission.UserHasPermission(player.UserIDString, PermBypass))
            {
                return true;
            }
            double remaining;
            if (_cooldowns.TryUse(player.UserIDString, key, Now, seconds, out remaining))
            {
                return true;
            }
            // TryUse also returns false for an unknown caller; remaining is 0 then.
            int wait = (int)Math.Ceiling(remaining);
            if (wait > 0)
            {
                player.ChatMessage(Msg("Cooldown", player.UserIDString, wait, key));
            }
            return false;
        }

        // Removes control characters and angle brackets so players cannot add rich-text tags.
        private static string CleanText(string input)
        {
            if (string.IsNullOrEmpty(input))
            {
                return string.Empty;
            }
            StringBuilder builder = new StringBuilder(input.Length);
            foreach (char c in input)
            {
                if (char.IsControl(c) || c == '<' || c == '>')
                {
                    continue;
                }
                builder.Append(c);
            }
            return builder.ToString().Trim();
        }

        #endregion
    }
}
