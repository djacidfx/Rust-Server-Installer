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
