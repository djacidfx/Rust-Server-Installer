// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// Licence: GPL-3.0-only as part of the Rust Server Installer repository. See the Academy licence register for any separate licence.
// ---- end notice ----
namespace Carbon.Plugins
{
    [Info("CarbonDemo", "WildCat Studio", "1.0.0")]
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
