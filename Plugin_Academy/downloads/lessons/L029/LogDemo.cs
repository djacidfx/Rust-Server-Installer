// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;

namespace Oxide.Plugins
{
    [Info("Log Demo", "YourName", "1.0.0")]
    [Description("Shows the three logging levels and safe error handling.")]
    public class LogDemo : RustPlugin
    {
        private int commandCount;

        private void Init()
        {
            // Information: normal start-up.
            Puts("Log Demo is starting.");
        }

        private void OnServerInitialized()
        {
            // Puts with a format string: {0} is replaced by the first value.
            Puts("The server is ready. Commands used so far: {0}", commandCount);
        }

        [ChatCommand("logdemo")]
        private void LogDemoCommand(BasePlayer player, string command, string[] args)
        {
            commandCount++;

            if (args.Length == 0)
            {
                Puts("logdemo used by " + player.displayName + " with no argument.");
                player.ChatMessage("Logged. Try /logdemo 7 or /logdemo abc.");
                return;
            }

            int number;
            if (!int.TryParse(args[0], out number))
            {
                // Something odd, but the plugin can carry on.
                PrintWarning("logdemo: the argument was not a whole number.");
                player.ChatMessage("Please type a whole number, for example /logdemo 7.");
                return;
            }

            Puts("logdemo: number {0} was typed.", number);
            player.ChatMessage("Thank you. The number is " + number + ".");
        }

        [ChatCommand("logdemo_fail")]
        private void LogDemoFailCommand(BasePlayer player, string command, string[] args)
        {
            try
            {
                // A deliberate mistake: 10 divided by zero throws an error.
                int zero = 0;
                int result = 10 / zero;
                player.ChatMessage("Result: " + result);
            }
            catch (Exception ex)
            {
                // Report the problem and keep the plugin running.
                PrintError("logdemo_fail failed: " + ex.GetType().Name);
                player.ChatMessage("Something went wrong. An administrator has been told in the console.");
            }
        }

        private void Unload()
        {
            Puts("Log Demo is stopping after {0} command uses.", commandCount);
        }
    }
}
