namespace Oxide.Plugins
{
    [Info("HelloPlan", "Your Name", "0.1.0")]
    [Description("Greets players who have permission, as the plan describes.")]
    public class HelloPlan : RustPlugin
    {
        private const string UsePermission = "helloplan.use";

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        private void OnServerInitialized()
        {
            Puts("HelloPlan is ready. Grant helloplan.use to allow /hello.");
        }

        [ChatCommand("hello")]
        private void HelloCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            player.ChatMessage("Hello, " + player.displayName + "!");
        }
    }
}
