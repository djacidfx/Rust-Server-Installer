namespace Oxide.Plugins
{
    [Info("ConsoleGate", "Academy", "1.0.0")]
    [Description("Console commands that work from the server console, RCON and the F1 console, behind permissions.")]
    public class ConsoleGate : RustPlugin
    {
        private const string PermStatus = "consolegate.status";
        private const string PermAnnounce = "consolegate.announce";
        private const string ServerConsoleId = "server_console";
        private const int MaxAnnounceLength = 100;

        private void Init()
        {
            permission.RegisterPermission(PermStatus, this);
            permission.RegisterPermission(PermAnnounce, this);
        }

        [ConsoleCommand("consolegate_status")]
        private void CmdStatus(ConsoleSystem.Arg arg)
        {
            string callerId = GetCallerId(arg);
            if (!permission.UserHasPermission(callerId, PermStatus))
            {
                arg.ReplyWith("Permission denied.");
                return;
            }

            int online = 0;
            foreach (BasePlayer connected in BasePlayer.activePlayerList)
            {
                online++;
            }

            arg.ReplyWith("Connected players: " + online);
            Puts("AUDIT " + callerId + " ran consolegate_status");
        }

        [ConsoleCommand("consolegate_announce")]
        private void CmdAnnounce(ConsoleSystem.Arg arg)
        {
            string callerId = GetCallerId(arg);
            if (!permission.UserHasPermission(callerId, PermAnnounce))
            {
                arg.ReplyWith("Permission denied.");
                return;
            }

            string[] words = arg.Args;
            if (words == null || words.Length == 0)
            {
                arg.ReplyWith("Usage: consolegate_announce <message>");
                return;
            }

            string text = string.Join(" ", words).Replace("<", string.Empty).Trim();
            if (text.Length == 0)
            {
                arg.ReplyWith("The message is empty.");
                return;
            }

            if (text.Length > MaxAnnounceLength)
            {
                arg.ReplyWith("The message is too long (limit " + MaxAnnounceLength + " characters).");
                return;
            }

            PrintToChat("[Server] " + text);
            Puts("AUDIT " + callerId + " ran consolegate_announce (" + text.Length + " characters)");
        }

        private string GetCallerId(ConsoleSystem.Arg arg)
        {
            BasePlayer caller = arg.Player();
            if (caller == null)
            {
                return ServerConsoleId;
            }
            return caller.UserIDString;
        }
    }
}
