namespace Oxide.Plugins
{
    [Info("DeployProbe", "YourName", "1.0.0")]
    [Description("Prints its version when it loads and when it unloads, to show that a deployment reached the server.")]
    public class DeployProbe : RustPlugin
    {
        private const string PluginVersion = "1.0.0";

        private void OnServerInitialized()
        {
            Puts("DeployProbe " + PluginVersion + " is running.");
        }

        private void Unload()
        {
            Puts("DeployProbe " + PluginVersion + " is unloading.");
        }
    }
}
