namespace Carbon.Plugins
{
    [Info("CarbonDemo", "Academy", "1.0.0")]
    [Description("Shows the Carbon command attributes: permission and cooldown.")]
    public class CarbonDemo : CarbonPlugin
    {
        private const string UsePermission = "carbondemo.use";

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        private void OnServerInitialized()
        {
            Puts("CarbonDemo loaded.");
        }

        [ChatCommand("carbonhello"), Permission(UsePermission), Cooldown(10_000)]
        private void CmdCarbonHello(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("Hello " + player.displayName + ". This command is only available on Carbon.");
        }
    }
}
