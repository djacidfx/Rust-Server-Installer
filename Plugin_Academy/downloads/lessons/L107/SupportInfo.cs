// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;

namespace Oxide.Plugins
{
    [Info("SupportInfo", "WildCat Studio", "1.0.0")]
    [Description("Prints a safe diagnostic block that server owners can paste into a bug report.")]
    public class SupportInfo : RustPlugin
    {
        private const string PermissionAdmin = "supportinfo.admin";
        private const string PluginVersion = "1.0.0";

#if CARBON
        private const string Framework = "Carbon";
#elif OXIDE
        private const string Framework = "Oxide";
#else
        private const string Framework = "unknown framework";
#endif

        private void Init()
        {
            permission.RegisterPermission(PermissionAdmin, this);
        }

        [ChatCommand("support_info")]
        private void CommandSupportInfo(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermissionAdmin))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            string[] lines = BuildReport();
            for (int i = 0; i < lines.Length; i++)
            {
                player.ChatMessage(lines[i]);
                Puts(lines[i]);
            }
        }

        private string[] BuildReport()
        {
            string economics = plugins.Exists("Economics") ? "yes" : "no";

            return new string[]
            {
                "SupportInfo report",
                "Plugin version: " + PluginVersion,
                "Framework: " + Framework,
                "Time (UTC): " + DateTime.UtcNow.ToString("yyyy-MM-dd HH:mm"),
                "Players online: " + BasePlayer.activePlayerList.Count,
                "Optional plugin Economics loaded: " + economics,
                "Not included: names, Steam IDs, IP addresses, passwords, webhook addresses.",
                "Please also add the output of oxide.version or c.version."
            };
        }
    }
}
