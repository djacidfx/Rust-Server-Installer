// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// Licence: GPL-3.0-only as part of the Rust Server Installer repository. See the Academy licence register for any separate licence.
// ---- end notice ----
namespace Oxide.Plugins
{
    [Info("EmptyPlugin", "YourName", "1.0.0")]
    [Description("A plugin that does nothing yet, used to practise loading and unloading.")]
    public class EmptyPlugin : RustPlugin
    {
        // Runs first, as soon as the plugin has compiled.
        private void Init()
        {
            Puts("EmptyPlugin: Init was called.");
        }

        // Runs after Init; a good place to read configuration and language data.
        private void Loaded()
        {
            Puts("EmptyPlugin: Loaded was called.");
        }

        // Runs when the server is fully started, or right after a reload on a running server.
        private void OnServerInitialized()
        {
            Puts("EmptyPlugin: the server is ready.");
        }

        // Runs when the plugin is unloaded or reloaded.
        private void Unload()
        {
            Puts("EmptyPlugin: Unload was called.");
        }
    }
}
