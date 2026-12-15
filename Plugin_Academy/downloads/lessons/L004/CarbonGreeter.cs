// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// Licence: GPL-3.0-only as part of the Rust Server Installer repository. See the Academy licence register for any separate licence.
// ---- end notice ----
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
