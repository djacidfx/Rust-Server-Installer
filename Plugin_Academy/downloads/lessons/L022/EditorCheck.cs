// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
namespace Oxide.Plugins
{
    [Info("EditorCheck", "YourName", "1.0.0")]
    [Description("Prints one line when the server has started, to check the editor setup.")]
    public class EditorCheck : RustPlugin
    {
        private void OnServerInitialized()
        {
            Puts("EditorCheck: the server has finished starting.");
        }
    }
}
