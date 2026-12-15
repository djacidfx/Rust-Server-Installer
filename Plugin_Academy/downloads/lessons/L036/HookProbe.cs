// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// Licence: GPL-3.0-only as part of the Rust Server Installer repository. See the Academy licence register for any separate licence.
// ---- end notice ----
namespace Oxide.Plugins
{
    [Info("Hook Probe", "YourName", "1.0.0")]
    [Description("Prints one line each time a few documented hooks fire, to practise matching hook signatures.")]
    public class HookProbe : RustPlugin
    {
        private void OnServerInitialized()
        {
            Puts("HookProbe is listening for connection and respawn hooks.");
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null)
            {
                return;
            }

            Puts($"OnPlayerConnected received player '{player.displayName}'.");
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null)
            {
                return;
            }

            Puts($"OnPlayerDisconnected received player '{player.displayName}' and reason '{reason}'.");
        }

        private void OnPlayerRespawned(BasePlayer player)
        {
            if (player == null)
            {
                return;
            }

            Puts($"OnPlayerRespawned received player '{player.displayName}'.");
        }
    }
}
