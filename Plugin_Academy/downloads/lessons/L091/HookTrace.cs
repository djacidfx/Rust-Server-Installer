// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Diagnostics;

namespace Oxide.Plugins
{
    [Info("HookTrace", "WildCat Studio", "1.0.0")]
    [Description("Temporary tracing for hook debugging. Remove when finished.")]
    public class HookTrace : RustPlugin
    {
        private const string UsePermission = "hooktrace.use";
        private const long SlowMilliseconds = 5;

        private bool verbose;
        private int connectCount;
        private int disconnectCount;

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        private void OnServerInitialized()
        {
            Puts("HookTrace ready. Verbose logging is off.");
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            Stopwatch watch = Stopwatch.StartNew();

            connectCount++;
            if (verbose)
            {
                Puts("OnPlayerConnected called. Connects so far: {0}", connectCount);
            }

            watch.Stop();
            ReportIfSlow("OnPlayerConnected", watch.ElapsedMilliseconds);
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            Stopwatch watch = Stopwatch.StartNew();

            disconnectCount++;
            if (verbose)
            {
                Puts("OnPlayerDisconnected called. Disconnects so far: {0}", disconnectCount);
            }

            watch.Stop();
            ReportIfSlow("OnPlayerDisconnected", watch.ElapsedMilliseconds);
        }

        private void ReportIfSlow(string hookName, long milliseconds)
        {
            if (milliseconds >= SlowMilliseconds)
            {
                PrintWarning("HookTrace: " + hookName + " handler took " + milliseconds + " ms");
            }
        }

        [ChatCommand("hooktrace")]
        private void CmdHookTrace(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }

            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (args == null || args.Length < 1)
            {
                player.ChatMessage("Usage: /hooktrace <on|off|status>");
                return;
            }

            string option = args[0].ToLowerInvariant();

            if (option == "on")
            {
                verbose = true;
                player.ChatMessage("HookTrace verbose logging is on.");
            }
            else if (option == "off")
            {
                verbose = false;
                player.ChatMessage("HookTrace verbose logging is off.");
            }
            else if (option == "status")
            {
                player.ChatMessage("Verbose: " + verbose + ". Connects: " + connectCount + ". Disconnects: " + disconnectCount + ".");
            }
            else
            {
                player.ChatMessage("Usage: /hooktrace <on|off|status>");
            }
        }
    }
}
