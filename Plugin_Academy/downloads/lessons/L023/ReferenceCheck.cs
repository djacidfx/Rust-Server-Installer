// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
namespace Oxide.Plugins
{
    [Info("ReferenceCheck", "YourName", "1.0.0")]
    [Description("Prints how many players are online when the server starts, to prove the references work.")]
    public class ReferenceCheck : RustPlugin
    {
        private void OnServerInitialized()
        {
            int online = 0;
            foreach (BasePlayer player in BasePlayer.activePlayerList)
            {
                online++;
            }

            Puts("ReferenceCheck: " + online + " player(s) online.");
        }
    }
}
