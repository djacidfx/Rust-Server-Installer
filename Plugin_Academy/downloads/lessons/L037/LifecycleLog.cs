namespace Oxide.Plugins
{
    [Info("Lifecycle Log", "Academy", "1.0.0")]
    [Description("Prints a line at each stage of the plugin and server lifecycle.")]
    public class LifecycleLog : RustPlugin
    {
        private const float HeartbeatSeconds = 60f;

        private Timer heartbeat;
        private int heartbeatCount;

        private void Init()
        {
            Puts("Init: set up variables here. Other plugins are not available yet.");
        }

        private void Loaded()
        {
            Puts("Loaded: read configuration and data files here.");
        }

        private void OnServerInitialized(bool serverInitialized)
        {
            Puts($"OnServerInitialized: the server is ready (value passed in: {serverInitialized}). Players online: {BasePlayer.activePlayerList.Count}.");

            heartbeat = timer.Every(HeartbeatSeconds, () =>
            {
                heartbeatCount++;
                Puts($"Heartbeat {heartbeatCount}: {BasePlayer.activePlayerList.Count} players online.");
            });
        }

        private void OnServerSave()
        {
            Puts("OnServerSave: an automatic save is starting. Save plugin data here.");
        }

        private void OnNewSave(string strFilename)
        {
            Puts($"OnNewSave: a new save was created ({strFilename}). Reset wipe-only data here.");
        }

        private void OnServerShutdown()
        {
            Puts("OnServerShutdown: the server is shutting down.");
        }

        private void Unload()
        {
            if (heartbeat != null)
            {
                heartbeat.Destroy();
                heartbeat = null;
            }

            Puts($"Unload: the plugin is being removed after {heartbeatCount} heartbeats.");
        }
    }
}
