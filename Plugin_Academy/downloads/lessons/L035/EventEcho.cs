// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
namespace Oxide.Plugins
{
    [Info("Event Echo", "YourName", "1.0.0")]
    [Description("Prints a line when the plugin loads, when players connect or disconnect, and when it unloads.")]
    public class EventEcho : RustPlugin
    {
        private int connects;
        private int disconnects;

        private void Init()
        {
            Puts("Init: the plugin has just been created.");
        }

        private void OnServerInitialized()
        {
            Puts("OnServerInitialized: the server is ready for players.");
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null)
            {
                return;
            }

            connects++;
            Puts($"Connected: {player.displayName} (connections seen: {connects}).");
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null)
            {
                return;
            }

            disconnects++;
            Puts($"Disconnected: {player.displayName}, reason: {reason} (disconnections seen: {disconnects}).");
        }

        private void Unload()
        {
            Puts($"Unload: saw {connects} connections and {disconnects} disconnections.");
        }
    }
}
