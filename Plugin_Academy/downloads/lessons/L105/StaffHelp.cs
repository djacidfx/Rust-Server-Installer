// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("StaffHelp", "WildCat Studio", "1.0.0")]
    [Description("Shows how to name commands, keep usage text in the lang file and list only the commands a caller may run.")]
    public class StaffHelp : RustPlugin
    {
        private const string PermPing = "staffhelp.ping";
        private const string PermEcho = "staffhelp.echo";
        private const int MaxEchoLength = 100;

        // Each row: command word, permission, lang key for its usage line.
        private static readonly string[][] Commands =
        {
            new[] { "staff_ping", PermPing, "UsagePing" },
            new[] { "staff_echo", PermEcho, "UsageEcho" }
        };

        private void Init()
        {
            permission.RegisterPermission(PermPing, this);
            permission.RegisterPermission(PermEcho, this);
        }

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to use this command.",
                ["HelpHeader"] = "Commands you can use:",
                ["HelpNone"] = "You cannot use any staff commands.",
                ["UsagePing"] = "/staff_ping - check that the plugin is running",
                ["UsageEcho"] = "/staff_echo <text> - repeat your text back to you (1 to {0} characters)",
                ["Pong"] = "pong",
                ["EchoTooLong"] = "That text is too long. The limit is {0} characters.",
                ["Echo"] = "You said: {0}"
            }, this, "en");
        }

        [ChatCommand("staff_help")]
        private void CmdHelp(BasePlayer player, string command, string[] args)
        {
            string id = player.UserIDString;
            int shown = 0;

            player.ChatMessage(Msg("HelpHeader", id));
            foreach (string[] entry in Commands)
            {
                if (!permission.UserHasPermission(id, entry[1]))
                {
                    continue;
                }
                player.ChatMessage(Msg(entry[2], id, MaxEchoLength));
                shown++;
            }

            if (shown == 0)
            {
                player.ChatMessage(Msg("HelpNone", id));
            }
        }

        [ChatCommand("staff_ping")]
        private void CmdPing(BasePlayer player, string command, string[] args)
        {
            string id = player.UserIDString;
            if (!permission.UserHasPermission(id, PermPing))
            {
                player.ChatMessage(Msg("NoPermission", id));
                return;
            }

            player.ChatMessage(Msg("Pong", id));
        }

        [ChatCommand("staff_echo")]
        private void CmdEcho(BasePlayer player, string command, string[] args)
        {
            string id = player.UserIDString;
            if (!permission.UserHasPermission(id, PermEcho))
            {
                player.ChatMessage(Msg("NoPermission", id));
                return;
            }

            if (args == null || args.Length == 0)
            {
                player.ChatMessage(Msg("UsageEcho", id, MaxEchoLength));
                return;
            }

            string text = string.Join(" ", args).Replace("<", string.Empty).Trim();
            if (text.Length == 0)
            {
                player.ChatMessage(Msg("UsageEcho", id, MaxEchoLength));
                return;
            }

            if (text.Length > MaxEchoLength)
            {
                player.ChatMessage(Msg("EchoTooLong", id, MaxEchoLength));
                return;
            }

            player.ChatMessage(Msg("Echo", id, text));
        }

        private string Msg(string key, string userId, params object[] values)
        {
            string template = lang.GetMessage(key, this, userId);
            try
            {
                return string.Format(template, values);
            }
            catch (System.FormatException)
            {
                PrintWarning("Bad placeholder in language message '" + key + "'.");
                return template;
            }
        }
    }
}
