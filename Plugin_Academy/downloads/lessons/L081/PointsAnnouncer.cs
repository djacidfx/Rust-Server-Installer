// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using Oxide.Core.Plugins;

namespace Oxide.Plugins
{
    [Info("PointsAnnouncer", "WildCat Studio", "1.0.0")]
    [Description("Buys a perk through PointsProvider and announces point changes.")]
    public class PointsAnnouncer : RustPlugin
    {
        private const int PerkCost = 50;
        private const int SupportedApiVersion = 1;

        [PluginReference]
        private Plugin PointsProvider;

        private void OnServerInitialized()
        {
            CheckApiVersion();
        }

        private void OnPluginLoaded(Plugin plugin)
        {
            if (plugin != null && plugin.Name == "PointsProvider")
            {
                // Wait one frame so the provider has finished loading before we ask it questions.
                NextFrame(CheckApiVersion);
            }
        }

        // A custom hook. PointsProvider announces it with Interface.CallHook.
        // Signature agreed between the two plugins: userId, new balance, change.
        private void OnPointsChanged(string userId, int newBalance, int change)
        {
            BasePlayer player = FindOnlinePlayer(userId);
            if (player == null)
            {
                return;
            }

            string sign = change >= 0 ? "+" : "";
            player.ChatMessage("Points " + sign + change + ". You now have " + newBalance + ".");
        }

        [ChatCommand("buyperk")]
        private void CmdBuyPerk(BasePlayer player, string command, string[] args)
        {
            Plugin provider = PointsProvider != null ? PointsProvider : plugins.Find("PointsProvider");
            if (provider == null)
            {
                player.ChatMessage("Points are not available right now.");
                return;
            }

            object answer = provider.Call("TrySpendPointsV1", player.UserIDString, PerkCost);
            if (!(answer is bool))
            {
                player.ChatMessage("The points service did not answer. Please tell an administrator.");
                return;
            }

            if ((bool)answer)
            {
                player.ChatMessage("Perk purchased for " + PerkCost + " points. (This example grants nothing else.)");
            }
            else
            {
                player.ChatMessage("You need " + PerkCost + " points to buy this perk.");
            }
        }

        private void CheckApiVersion()
        {
            Plugin provider = PointsProvider != null ? PointsProvider : plugins.Find("PointsProvider");
            if (provider == null)
            {
                PrintWarning("PointsProvider is not loaded. /buyperk is unavailable.");
                return;
            }

            object version = provider.Call("PointsApiVersion");
            if (!(version is int) || (int)version != SupportedApiVersion)
            {
                PrintWarning("PointsProvider reports an unsupported API version. /buyperk may not behave as expected.");
                return;
            }

            Puts("PointsProvider API version " + SupportedApiVersion + " found.");
        }

        private BasePlayer FindOnlinePlayer(string userId)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate.UserIDString == userId)
                {
                    return candidate;
                }
            }

            return null;
        }
    }
}
