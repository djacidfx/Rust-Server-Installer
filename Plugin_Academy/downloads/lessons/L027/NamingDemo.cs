namespace Oxide.Plugins
{
    [Info("Naming Demo", "YourName", "1.0.0")]
    [Description("Shows how plugin metadata and names fit together.")]
    public class NamingDemo : RustPlugin
    {
        // Permission name: lower-case plugin name, a dot, then the action.
        private const string UsePermission = "namingdemo.use";

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
            Puts("Registered permission " + UsePermission);
        }

        // Command name: lower-case words joined with underscores.
        [ChatCommand("naming_demo")]
        private void NamingDemoCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            player.ChatMessage("Plugin: Naming Demo, version 1.0.0.");
            player.ChatMessage("Class and file are both called NamingDemo.");
            player.ChatMessage("Command: /naming_demo, permission: " + UsePermission);
        }
    }
}
