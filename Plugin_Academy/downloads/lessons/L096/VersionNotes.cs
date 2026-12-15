namespace Oxide.Plugins
{
    [Info("VersionNotes", "Example Author", "1.2.0")]
    [Description("Shows this plugin's version and its most recent changes in chat.")]
    public class VersionNotes : RustPlugin
    {
        private const string PermissionUse = "versionnotes.use";

        // Keep this equal to the version in the Info attribute above.
        private const string CurrentVersion = "1.2.0";

        private static readonly string[] RecentChanges = new string[]
        {
            "1.2.0 (2026-12-10) Added: /versionnotes lists the last three releases.",
            "1.1.1 (2026-11-20) Fixed: the permission was checked before it was registered.",
            "1.1.0 (2026-11-02) Added: first public chat command."
        };

        private void Init()
        {
            permission.RegisterPermission(PermissionUse, this);
        }

        private void OnServerInitialized()
        {
            Puts("VersionNotes v" + CurrentVersion + " is ready.");
        }

        [ChatCommand("versionnotes")]
        private void CommandVersionNotes(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermissionUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            player.ChatMessage("VersionNotes v" + CurrentVersion);
            for (int i = 0; i < RecentChanges.Length; i++)
            {
                player.ChatMessage(RecentChanges[i]);
            }
        }
    }
}
