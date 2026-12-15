// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// DependenciesTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: talking to another plugin through [PluginReference], and still working when
// that plugin is missing, loaded late or unloaded.
// Framework:    Oxide-style RustPlugin. Carbon also loads Oxide-style source plugins,
//               but this project has not verified that (including its handling of the
//               dependency comment line described below).
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// Search for "CUSTOMIZE:" to find every place you are expected to change.
//
// OPTIONAL versus HARD dependency:
//  - This template treats the other plugin as OPTIONAL: it works without it.
//  - To make a dependency mandatory on Oxide, put a comment line at the top of the file that
//    starts with the word Requires, a colon and the plugin name (see the Oxide attributes guide).
//    Then the plugin refuses to start when that plugin is not installed. This template does not
//    include that line on purpose.
// The example partner plugin is "Economics", which exists on uMod. Its method names and
// signatures below are NOT verified by this project: see the UNVERIFIED notes.

using System;
using Oxide.Core.Plugins;

namespace Oxide.Plugins
{
    [Info("DependenciesTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: optional use of another plugin through PluginReference.")]
    public class DependenciesTemplate : RustPlugin
    {
        // The field name must equal the other plugin's name. Oxide fills it in when that plugin is
        // loaded and sets it back to null when it unloads. It is null whenever the plugin is absent.
        // CUSTOMIZE: the partner plugin's exact name.
        [PluginReference]
        private Plugin Economics;

        private void OnServerInitialized()
        {
            // Check dependencies here or later, not in Init(): the reference may not be set yet in Init().
            if (Economics == null)
                Puts("Economics is not loaded. Balance features are switched off until it loads.");
            else
                Puts("Economics found. Balance features are on.");
        }

        // Hooks fired by Oxide when ANY plugin loads or unloads. Handy for logging.
        // Note: Oxide sets or clears the [PluginReference] field itself.
        private void OnPluginLoaded(Plugin plugin)
        {
            if (plugin != null && plugin.Name == "Economics") Puts("Economics loaded.");
        }

        private void OnPluginUnloaded(Plugin plugin)
        {
            if (plugin != null && plugin.Name == "Economics") Puts("Economics unloaded. Balance features are off.");
        }

        [ChatCommand("mybalance")]
        private void BalanceCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            // 1. The plugin may be missing. Always test before use.
            if (Economics == null)
            {
                player.ChatMessage("Balances are not available right now.");
                return;
            }

            // 2. The call may fail or return something unexpected. Be defensive.
            double balance;
            if (!TryGetBalance(player.UserIDString, out balance))
            {
                player.ChatMessage("Your balance could not be read.");
                return;
            }
            player.ChatMessage("Your balance: " + balance.ToString("0.##"));
        }

        // All contact with the other plugin lives in ONE method, so when its API changes you fix
        // one place. Call(name, args) finds a public method by name and runs it.
        // UNVERIFIED: the method name "Balance", the argument type (string id here) and the numeric
        // result type belong to the Economics plugin, not to Oxide. Read the partner plugin's page
        // and source, then adjust. The conversion below tolerates several numeric result types.
        private bool TryGetBalance(string userId, out double balance)
        {
            balance = 0;
            if (Economics == null) return false;
            try
            {
                object result = Economics.Call("Balance", userId);
                if (result == null) return false;
                balance = Convert.ToDouble(result);
                return true;
            }
            catch (Exception ex)
            {
                // The other plugin threw, or the result was not a number.
                PrintWarning("Economics call failed: " + ex.GetType().Name);
                PrintWarning("Check that the Economics plugin is loaded and that its API matches the calls in this plugin.");
                return false;
            }
        }

        // Finding a plugin by name without a field: plugins.Find returns null when it is not loaded.
        [ConsoleCommand("dependenciestemplate.status")]
        private void StatusConsoleCommand(ConsoleSystem.Arg arg)
        {
            // Read-only status, so no permission is needed here; keep privileged actions out of it.
            Plugin found = plugins.Find("Economics");
            arg.ReplyWith("Economics via plugins.Find: " + (found != null ? "loaded" : "not loaded"));
        }
    }
}
