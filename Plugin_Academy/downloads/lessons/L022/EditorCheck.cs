// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// Licence: GPL-3.0-only as part of the Rust Server Installer repository. See the Academy licence register for any separate licence.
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
