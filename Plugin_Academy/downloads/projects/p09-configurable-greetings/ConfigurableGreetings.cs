// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// ConfigurableGreetings - Academy project P09 (intermediate)
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an independent, unofficial educational resource.
//
// What it does: greets a player shortly after they connect. The text depends on the player's
// permissions or groups and is written by the administrator in the configuration file.
// It shows: a configuration with lists, validation of every value, remembering what was
// wrong (so an administrator can ask for a report), and recovery from malformed JSON
// without destroying the administrator's file.

using System;
using System.Collections.Generic;
using System.Text;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("ConfigurableGreetings", "WildCat Studio", "1.0.0")]
    [Description("Greets players on connect with text chosen by permission or group, from a validated config.")]
    public class ConfigurableGreetings : RustPlugin
    {
        #region Fields

        private const string PermAdmin = "configurablegreetings.admin";

        // Greeting permissions in the config must start with this prefix (the plugin name, lower case, and a dot).
        private const string PermPrefix = "configurablegreetings.";

        private Configuration _config;
        private bool _configReadFailed;
        private readonly List<string> _issues = new List<string>();   // problems found while loading the config

        #endregion

        #region Configuration

        private class PermissionGreeting
        {
            // CUSTOMIZE: must start with "configurablegreetings."
            [JsonProperty("Permission")]
            public string Permission = string.Empty;

            [JsonProperty("Message")]
            public string Message = string.Empty;
        }

        private class GroupGreeting
        {
            // CUSTOMIZE: the name of an Oxide/Carbon permission group, for example "admin".
            [JsonProperty("Group")]
            public string Group = string.Empty;

            [JsonProperty("Message")]
            public string Message = string.Empty;
        }

        private class Configuration
        {
            [JsonProperty("Greet players when they connect")]
            public bool Enabled = true;

            // CUSTOMIZE: seconds to wait after connecting before the greeting appears (0 - 60).
            [JsonProperty("Delay in seconds")]
            public float DelaySeconds = 5f;

            // CUSTOMIZE: longest greeting accepted (20 - 300 characters).
            [JsonProperty("Maximum greeting length")]
            public int MaxLength = 200;

            // Used when no rule below matches. {name} is replaced by the player's name.
            [JsonProperty("Default greeting")]
            public string DefaultGreeting = "Welcome, {name}! Have a great time on the server.";

            // Checked first, from top to bottom. The first rule the player matches wins.
            [JsonProperty("Permission greetings")]
            public List<PermissionGreeting> PermissionGreetings = new List<PermissionGreeting>();

            // Checked second, from top to bottom.
            [JsonProperty("Group greetings")]
            public List<GroupGreeting> GroupGreetings = new List<GroupGreeting>();

            public static Configuration CreateDefault()
            {
                Configuration config = new Configuration();
                // CUSTOMIZE: example rules; change, add or delete them.
                config.PermissionGreetings.Add(new PermissionGreeting
                {
                    Permission = "configurablegreetings.vip",
                    Message = "Welcome back, {name}. Thank you for supporting the server!"
                });
                config.GroupGreetings.Add(new GroupGreeting
                {
                    Group = "admin",
                    Message = "Administrator {name} is online."
                });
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
            _issues.Clear();

            try
            {
                _config = Config.ReadObject<Configuration>();
            }
            catch (Exception ex)
            {
                // Malformed JSON: run on defaults in memory, keep the file as it is, remember why.
                _configReadFailed = true;
                _issues.Add("The configuration file is not valid JSON, so the defaults are in use. Fix the file and reload the plugin.");
                PrintWarning("The configuration file could not be read (" + ex.GetType().Name + "). The file was NOT overwritten.");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                _config = null;
            }

            if (_config == null)
            {
                _config = Configuration.CreateDefault();
            }

            if (Validate(_config) && !_configReadFailed)
            {
                SaveConfig();
            }
            foreach (string issue in _issues)
            {
                PrintWarning(issue);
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

        // Repairs what can be repaired, drops what cannot, and records every problem in _issues.
        private bool Validate(Configuration config)
        {
            bool changed = false;
            Configuration defaults = Configuration.CreateDefault();

            // "!(x >= min)" also catches NaN.
            if (!(config.DelaySeconds >= 0f) || config.DelaySeconds > 60f)
            {
                config.DelaySeconds = config.DelaySeconds > 60f ? 60f : 0f;
                _issues.Add("'Delay in seconds' must be 0 to 60; it was corrected.");
                changed = true;
            }
            if (config.MaxLength < 20 || config.MaxLength > 300)
            {
                config.MaxLength = Math.Max(20, Math.Min(300, config.MaxLength));
                _issues.Add("'Maximum greeting length' must be 20 to 300; it was corrected.");
                changed = true;
            }
            if (string.IsNullOrWhiteSpace(config.DefaultGreeting))
            {
                config.DefaultGreeting = defaults.DefaultGreeting;
                _issues.Add("'Default greeting' was empty; the default text was restored.");
                changed = true;
            }
            else
            {
                config.DefaultGreeting = Fit(config.DefaultGreeting, config.MaxLength, ref changed);
            }

            if (config.PermissionGreetings == null)
            {
                config.PermissionGreetings = new List<PermissionGreeting>();
                changed = true;
            }
            if (config.GroupGreetings == null)
            {
                config.GroupGreetings = new List<GroupGreeting>();
                changed = true;
            }

            // Permission rules: keep only well-formed ones.
            List<PermissionGreeting> permissionRules = new List<PermissionGreeting>();
            foreach (PermissionGreeting rule in config.PermissionGreetings)
            {
                if (rule == null || string.IsNullOrWhiteSpace(rule.Message) || string.IsNullOrWhiteSpace(rule.Permission))
                {
                    _issues.Add("A permission greeting without a permission or a message was removed.");
                    changed = true;
                    continue;
                }
                string name = rule.Permission.Trim().ToLowerInvariant();
                if (!name.StartsWith(PermPrefix, StringComparison.Ordinal) || name.Length == PermPrefix.Length)
                {
                    _issues.Add("Permission '" + rule.Permission + "' was removed: it must start with '" + PermPrefix + "'.");
                    changed = true;
                    continue;
                }
                rule.Permission = name;
                rule.Message = Fit(rule.Message, config.MaxLength, ref changed);
                permissionRules.Add(rule);
            }
            config.PermissionGreetings = permissionRules;

            // Group rules.
            List<GroupGreeting> groupRules = new List<GroupGreeting>();
            foreach (GroupGreeting rule in config.GroupGreetings)
            {
                if (rule == null || string.IsNullOrWhiteSpace(rule.Message) || string.IsNullOrWhiteSpace(rule.Group))
                {
                    _issues.Add("A group greeting without a group or a message was removed.");
                    changed = true;
                    continue;
                }
                rule.Group = rule.Group.Trim();
                rule.Message = Fit(rule.Message, config.MaxLength, ref changed);
                groupRules.Add(rule);
            }
            config.GroupGreetings = groupRules;
            return changed;
        }

        // Trims text and cuts it to the allowed length.
        private static string Fit(string text, int max, ref bool changed)
        {
            string result = text.Trim();
            if (result.Length > max)
            {
                result = result.Substring(0, max);
                changed = true;
            }
            return result;
        }

        #endregion

        #region Localization

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to use this command.",
                ["PreviewHeader"] = "Your greeting would be:",
                ["StatusSummary"] = "Greetings: {0} permission rule(s), {1} group rule(s), delay {2} s.",
                ["StatusOk"] = "No problems were found in the configuration.",
                ["StatusIssue"] = "Problem: {0}",
                ["StatusMissingGroup"] = "Warning: group '{0}' does not exist (yet)."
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
            permission.RegisterPermission(PermAdmin, this);
        }

        // The configuration is ready here, so the permissions it names can be registered.
        private void Loaded()
        {
            foreach (PermissionGreeting rule in _config.PermissionGreetings)
            {
                permission.RegisterPermission(rule.Permission, this);
            }
        }

        private void Unload()
        {
            // Oxide destroys a plugin's timers when it unloads (source-confirmed for Oxide, not verified for Carbon).
            // If a greeting still fires late, SendGreeting does nothing because _config is null.
            _config = null;
            _issues.Clear();
        }

        #endregion

        #region Hooks

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null || _config == null || !_config.Enabled)
            {
                return;
            }
            if (_config.DelaySeconds <= 0f)
            {
                SendGreeting(player);
                return;
            }
            // Wait a moment: a player who has only just connected may still be loading.
            timer.Once(_config.DelaySeconds, () => SendGreeting(player));
        }

        #endregion

        #region Greeting logic

        private void SendGreeting(BasePlayer player)
        {
            // The player may have left during the delay.
            if (player == null || !player.IsConnected || _config == null)
            {
                return;
            }
            player.ChatMessage(BuildGreeting(player));
        }

        private string BuildGreeting(BasePlayer player)
        {
            string id = player.UserIDString;
            string template = _config.DefaultGreeting;

            bool found = false;
            foreach (PermissionGreeting rule in _config.PermissionGreetings)
            {
                if (permission.UserHasPermission(id, rule.Permission))
                {
                    template = rule.Message;
                    found = true;
                    break;
                }
            }
            if (!found)
            {
                foreach (GroupGreeting rule in _config.GroupGreetings)
                {
                    if (permission.UserHasGroup(id, rule.Group))
                    {
                        template = rule.Message;
                        break;
                    }
                }
            }
            return template.Replace("{name}", CleanName(player.displayName));
        }

        // Player names are typed by players: remove control characters and rich-text brackets, limit the length.
        private static string CleanName(string name)
        {
            if (string.IsNullOrEmpty(name))
            {
                return "player";
            }
            StringBuilder builder = new StringBuilder(name.Length);
            foreach (char c in name)
            {
                if (char.IsControl(c) || c == '<' || c == '>')
                {
                    continue;
                }
                builder.Append(c);
            }
            string cleaned = builder.ToString().Trim();
            if (cleaned.Length > 32)
            {
                cleaned = cleaned.Substring(0, 32);
            }
            return cleaned.Length == 0 ? "player" : cleaned;
        }

        #endregion

        #region Commands

        // /greeting - everyone: shows the greeting you would receive. Reads only your own data.
        [ChatCommand("greeting")]
        private void CmdGreeting(BasePlayer player, string command, string[] args)
        {
            if (player == null || _config == null)
            {
                return;
            }
            player.ChatMessage(Msg("PreviewHeader", player.UserIDString));
            player.ChatMessage(BuildGreeting(player));
        }

        // /greeting_status - administrators: shows the rule counts and every problem found when the config loaded.
        [ChatCommand("greeting_status")]
        private void CmdStatus(BasePlayer player, string command, string[] args)
        {
            if (player == null || _config == null)
            {
                return;
            }
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                player.ChatMessage(Msg("NoPermission", player.UserIDString));
                return;
            }

            string id = player.UserIDString;
            player.ChatMessage(Msg("StatusSummary", id, _config.PermissionGreetings.Count, _config.GroupGreetings.Count, _config.DelaySeconds));
            if (_issues.Count == 0)
            {
                player.ChatMessage(Msg("StatusOk", id));
            }
            for (int i = 0; i < _issues.Count && i < 8; i++)
            {
                player.ChatMessage(Msg("StatusIssue", id, _issues[i]));
            }
            foreach (GroupGreeting rule in _config.GroupGreetings)
            {
                if (!permission.GroupExists(rule.Group))
                {
                    player.ChatMessage(Msg("StatusMissingGroup", id, rule.Group));
                }
            }
        }

        #endregion
    }
}
