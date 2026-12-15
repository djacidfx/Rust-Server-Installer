// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;

namespace Oxide.Plugins
{
    [Info("CompatGuard", "WildCat Studio", "1.0.0")]
    [Description("Reports the framework it runs on and whether a key hook has fired, to help check plugins after a Rust update.")]
    public class CompatGuard : RustPlugin
    {
        private const string PermissionAdmin = "compatguard.admin";

        // Edit this note each time you test: the Rust build and the framework version.
        private const string TestedNote = "EDIT ME: Rust build and framework version you tested.";

#if CARBON && STAGING
        private const string Framework = "Carbon (staging build)";
#elif CARBON
        private const string Framework = "Carbon";
#elif OXIDE
        private const string Framework = "Oxide";
#else
        private const string Framework = "an unknown framework";
#endif

        private DateTime loadedAtUtc;
        private DateTime lastConnectUtc = DateTime.MinValue;
        private int connectCount;

        private void Init()
        {
            permission.RegisterPermission(PermissionAdmin, this);
        }

        private void OnServerInitialized()
        {
            loadedAtUtc = DateTime.UtcNow;
            Puts("CompatGuard v1.0.0 is running on " + Framework + ". " + TestedNote);

            if (Framework == "an unknown framework")
            {
                PrintWarning("No known framework symbol was defined when this plugin was compiled.");
            }
        }

        // Canary: if this stops being called after an update, the hook signature may have changed.
        private void OnPlayerConnected(BasePlayer player)
        {
            connectCount++;
            lastConnectUtc = DateTime.UtcNow;
        }

        [ChatCommand("compat_status")]
        private void CommandStatus(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermissionAdmin))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            player.ChatMessage("Framework: " + Framework);
            player.ChatMessage("Loaded (UTC): " + loadedAtUtc.ToString("yyyy-MM-dd HH:mm"));
            player.ChatMessage("OnPlayerConnected calls since load: " + connectCount);

            if (connectCount == 0)
            {
                player.ChatMessage("No connect has been seen since the plugin loaded. Connect with a test account to check the hook.");
            }
            else
            {
                player.ChatMessage("Last connect (UTC): " + lastConnectUtc.ToString("yyyy-MM-dd HH:mm"));
            }

            player.ChatMessage(TestedNote);
        }
    }
}
