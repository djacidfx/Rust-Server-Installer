// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// GatedCommands - Academy project P08 (intermediate)
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an independent, unofficial educational resource.
//
// What it does: several chat commands, each guarded by its own registered permission, plus a
// console command that lists which groups and users hold each permission.
// It shows: permission registration, a permission check on every privileged command,
// input validation for free text, localised messages, and a safe admin report.

using System;
using System.Collections.Generic;
using System.Text;
using System.Text.RegularExpressions;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("GatedCommands", "WildCat Studio", "1.0.0")]
    [Description("Chat commands guarded by permissions, with a console report of who may use them.")]
    public class GatedCommands : RustPlugin
    {
        #region Fields

        private const string PermPerks = "gatedcommands.perks";
        private const string PermShout = "gatedcommands.shout";
        private const string PermStaff = "gatedcommands.staff";
        private const string PermAdmin = "gatedcommands.admin";

        private const int MaxListedUsers = 25;
        private static readonly Regex ColorPattern = new Regex("^#[0-9a-fA-F]{6}$");

        // One row per gated command; the report and /gated read this table, so a new
        // command only needs one more row here plus its handler.
        private class Gate
        {
            public string Command;
            public string Permission;
        }

        private readonly List<Gate> _gates = new List<Gate>();
        private Configuration _config;
        private bool _configReadFailed;

        #endregion

        #region Configuration

        private class Configuration
        {
            // CUSTOMIZE: longest message accepted by /shout and /staffchat (20 - 300).
            [JsonProperty("Maximum message length")]
            public int MaxMessageLength = 120;

            // CUSTOMIZE: colour of the /shout prefix, as #RRGGBB.
            [JsonProperty("Shout color")]
            public string ShoutColor = "#ffaa00";

            // CUSTOMIZE: the text /perks shows.
            [JsonProperty("Perks text")]
            public string PerksText = "Supporters can use /shout. Ask an administrator how to become one.";
        }

        protected override void LoadDefaultConfig()
        {
            _config = new Configuration();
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
                _config = new Configuration();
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
            Configuration defaults = new Configuration();

            if (config.MaxMessageLength < 20 || config.MaxMessageLength > 300)
            {
                config.MaxMessageLength = Math.Max(20, Math.Min(300, config.MaxMessageLength));
                changed = true;
            }
            // Only a strict #RRGGBB value is accepted, so config text can never inject tags here.
            if (string.IsNullOrEmpty(config.ShoutColor) || !ColorPattern.IsMatch(config.ShoutColor))
            {
                config.ShoutColor = defaults.ShoutColor;
                changed = true;
            }
            if (string.IsNullOrWhiteSpace(config.PerksText))
            {
                config.PerksText = defaults.PerksText;
                changed = true;
            }
            else if (config.PerksText.Length > 300)
            {
                config.PerksText = config.PerksText.Substring(0, 300);
                changed = true;
            }
            return changed;
        }

        #endregion

        #region Localization

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to use this command.",
                ["Usage"] = "Usage: /{0} <message>",
                ["TooLong"] = "Your message is too long. The maximum is {0} characters.",
                ["PerksHeader"] = "Your perks:",
                ["Shout"] = "<color={0}>[Shout] {1}</color>: {2}",
                ["Staff"] = "<color=#55ccff>[Staff] {0}</color>: {1}",
                ["StaffSent"] = "Your message was sent to {0} staff member(s) online.",
                ["GatedHeader"] = "Commands you may use:",
                ["GatedNone"] = "You may not use any gated commands.",
                ["ReportDenied"] = "You may not use this console command."
            }, this);
        }

        // Looks up a message in the player's language and fills in {0}, {1}, ...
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
                // A translator broke a {0} placeholder in the lang file; show the raw text instead of failing.
                return text;
            }
        }

        #endregion

        #region Lifecycle

        private void Init()
        {
            permission.RegisterPermission(PermPerks, this);
            permission.RegisterPermission(PermShout, this);
            permission.RegisterPermission(PermStaff, this);
            permission.RegisterPermission(PermAdmin, this);

            _gates.Clear();
            _gates.Add(new Gate { Command = "perks", Permission = PermPerks });
            _gates.Add(new Gate { Command = "shout", Permission = PermShout });
            _gates.Add(new Gate { Command = "staffchat", Permission = PermStaff });
        }

        private void Unload()
        {
            _gates.Clear();
            _config = null;
        }

        #endregion

        #region Chat commands

        // /perks - needs gatedcommands.perks
        [ChatCommand("perks")]
        private void CmdPerks(BasePlayer player, string command, string[] args)
        {
            if (!Allowed(player, PermPerks))
            {
                return;
            }
            player.ChatMessage(Msg("PerksHeader", player.UserIDString));
            player.ChatMessage(_config.PerksText);
        }

        // /shout <message> - needs gatedcommands.shout; sends one line to everyone.
        [ChatCommand("shout")]
        private void CmdShout(BasePlayer player, string command, string[] args)
        {
            if (!Allowed(player, PermShout))
            {
                return;
            }
            string text = ReadMessage(player, command, args);
            if (text == null)
            {
                return;
            }
            PrintToChat(Msg("Shout", player.UserIDString, _config.ShoutColor, CleanText(player.displayName), text));
        }

        // /staffchat <message> - needs gatedcommands.staff; only other staff online see it.
        [ChatCommand("staffchat")]
        private void CmdStaffChat(BasePlayer player, string command, string[] args)
        {
            if (!Allowed(player, PermStaff))
            {
                return;
            }
            string text = ReadMessage(player, command, args);
            if (text == null)
            {
                return;
            }

            int sent = 0;
            string name = CleanText(player.displayName);
            foreach (BasePlayer other in BasePlayer.activePlayerList)
            {
                // Skip disconnected players and anyone without the permission.
                if (other == null || !other.IsConnected)
                {
                    continue;
                }
                if (!permission.UserHasPermission(other.UserIDString, PermStaff))
                {
                    continue;
                }
                other.ChatMessage(Msg("Staff", other.UserIDString, name, text));
                sent++;
            }
            player.ChatMessage(Msg("StaffSent", player.UserIDString, sent));
        }

        // /gated - no permission needed: tells players which gated commands they may use.
        [ChatCommand("gated")]
        private void CmdGated(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }
            List<string> allowed = new List<string>();
            foreach (Gate gate in _gates)
            {
                if (permission.UserHasPermission(player.UserIDString, gate.Permission))
                {
                    allowed.Add("/" + gate.Command);
                }
            }
            if (allowed.Count == 0)
            {
                player.ChatMessage(Msg("GatedNone", player.UserIDString));
                return;
            }
            player.ChatMessage(Msg("GatedHeader", player.UserIDString) + " " + string.Join(", ", allowed.ToArray()));
        }

        #endregion

        #region Console command

        // gated_list - only for an identified player holding gatedcommands.admin; every other caller is refused.
        [ConsoleCommand("gated_list")]
        private void CcmdList(ConsoleSystem.Arg arg)
        {
            if (!ConsoleCallerAllowed(arg))
            {
                Reply(arg, Msg("ReportDenied", null));
                return;
            }

            StringBuilder report = new StringBuilder();
            string[] groups = permission.GetGroups();
            foreach (Gate gate in _gates)
            {
                report.AppendLine("/" + gate.Command + "  (" + gate.Permission + ")");

                List<string> holders = new List<string>();
                foreach (string group in groups)
                {
                    // Asks the permission library whether this group holds the permission. Whether it
                    // also counts permissions inherited from a parent group is not verified here.
                    if (permission.GroupHasPermission(group, gate.Permission))
                    {
                        holders.Add(group);
                    }
                }
                report.AppendLine("  groups: " + (holders.Count == 0 ? "(none)" : string.Join(", ", holders.ToArray())));

                string[] users = permission.GetPermissionUsers(gate.Permission);
                int shown = Math.Min(users.Length, MaxListedUsers);
                report.Append("  users with a direct grant: " + users.Length);
                for (int i = 0; i < shown; i++)
                {
                    report.Append(i == 0 ? " -> " : ", ");
                    report.Append(users[i]);
                }
                if (users.Length > shown)
                {
                    report.Append(" ... and " + (users.Length - shown) + " more");
                }
                report.AppendLine();
            }
            Reply(arg, report.ToString());
        }

        // UNVERIFIED: the members of ConsoleSystem.Arg used below (Connection, Player(), ReplyWith)
        // come from the game's assemblies, not from the Oxide or Carbon notes. Confirm them in your
        // IDE. The rule implemented: only an identified player holding gatedcommands.admin is allowed.
        // A caller with no Connection or no player (the server console, RCON, or anything unexpected)
        // is always refused, because nothing here can prove who it is.

        private bool ConsoleCallerAllowed(ConsoleSystem.Arg arg)
        {
            if (arg == null)
            {
                return false;
            }
            if (arg.Connection == null)
            {
                return false;
            }
            BasePlayer caller = arg.Player();
            return caller != null && permission.UserHasPermission(caller.UserIDString, PermAdmin);
        }

        // UNVERIFIED: ConsoleSystem.Arg.ReplyWith(string) - confirm in your IDE.
        private void Reply(ConsoleSystem.Arg arg, string text)
        {
            if (arg != null)
            {
                arg.ReplyWith(text);
            }
        }

        #endregion

        #region Helpers

        // The permission gate. Every privileged chat command starts with this call.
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

        // Joins, cleans and length-checks the arguments. Returns null (after telling the player) when invalid.
        private string ReadMessage(BasePlayer player, string command, string[] args)
        {
            if (args == null || args.Length == 0)
            {
                player.ChatMessage(Msg("Usage", player.UserIDString, command));
                return null;
            }
            string text = CleanText(string.Join(" ", args));
            if (string.IsNullOrEmpty(text))
            {
                player.ChatMessage(Msg("Usage", player.UserIDString, command));
                return null;
            }
            if (text.Length > _config.MaxMessageLength)
            {
                player.ChatMessage(Msg("TooLong", player.UserIDString, _config.MaxMessageLength));
                return null;
            }
            return text;
        }

        // Removes control characters and the angle brackets that start rich-text tags,
        // so a player cannot add colours, sizes or fake prefixes to a broadcast.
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
