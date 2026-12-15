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

        // Runs after Init, just before the plugin is registered as loaded.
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
