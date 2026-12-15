namespace Carbon.Plugins
{
    [Info("CarbonGreeter", "Your Name", "0.1.0")]
    [Description("Carbon-only example: a chat command with a permission and a cooldown.")]
    public class CarbonGreeter : CarbonPlugin
    {
        private const string UsePermission = "carbongreeter.use";

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        [ChatCommand("greet"), Permission(UsePermission), Cooldown(10000)]
        private void GreetCommand(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("Greetings, " + player.displayName + ".");
        }
    }
}
