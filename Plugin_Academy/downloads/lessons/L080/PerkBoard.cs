// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using Oxide.Core.Plugins;

namespace Oxide.Plugins
{
    [Info("PerkBoard", "WildCat Studio", "1.0.0")]
    [Description("Shows a player's points from PointsProvider when that plugin is present.")]
    public class PerkBoard : RustPlugin
    {
        private const string ProviderName = "PointsProvider";

        // Oxide fills this field when a plugin named PointsProvider is loaded
        // and sets it back to null when that plugin is removed.
        [PluginReference]
        private Plugin PointsProvider;

        private void OnServerInitialized()
        {
            if (GetProvider() == null)
            {
                PrintWarning("PointsProvider is not loaded. /perks will say points are unavailable.");
                return;
            }

            Puts("PointsProvider found. /perks is ready.");
        }

        private void OnPluginLoaded(Plugin plugin)
        {
            if (plugin == null || plugin.Name != ProviderName)
            {
                return;
            }

            Puts("PointsProvider was loaded. /perks is ready.");
        }

        private void OnPluginUnloaded(Plugin plugin)
        {
            if (plugin == null || plugin.Name != ProviderName)
            {
                return;
            }

            PrintWarning("PointsProvider was unloaded. /perks is paused until it returns.");
        }

        [ChatCommand("perks")]
        private void CmdPerks(BasePlayer player, string command, string[] args)
        {
            Plugin provider = GetProvider();
            if (provider == null)
            {
                player.ChatMessage("Points are not available right now. Try again later.");
                return;
            }

            object result = provider.Call("GetPointsV1", player.UserIDString);
            if (!(result is int))
            {
                player.ChatMessage("The points service did not answer. Please tell an administrator.");
                PrintWarning("GetPointsV1 returned an unexpected value from PointsProvider.");
                return;
            }

            int points = (int)result;
            player.ChatMessage("You have " + points + " points.");
        }

        // Use the reference if Oxide has set it; otherwise look the plugin up by name.
        private Plugin GetProvider()
        {
            if (PointsProvider != null)
            {
                return PointsProvider;
            }

            return plugins.Find(ProviderName);
        }
    }
}
