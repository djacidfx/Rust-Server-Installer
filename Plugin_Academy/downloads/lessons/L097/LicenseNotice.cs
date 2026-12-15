// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Example Author
// This is an unofficial plugin. It is not made, endorsed or supported by
// Facepunch Studios, Oxide, uMod or Carbon.

namespace Oxide.Plugins
{
    [Info("LicenseNotice", "Example Author", "1.0.0")]
    [Description("Shows the plugin's licence and unofficial status.")]
    public class LicenseNotice : RustPlugin
    {
        private const string LicenseLine = "MIT licence. Copyright (c) 2026 Example Author.";
        private const string UnofficialLine = "Unofficial plugin: not made or endorsed by Facepunch, Oxide, uMod or Carbon.";

        private void OnServerInitialized()
        {
            Puts(LicenseLine);
            Puts(UnofficialLine);
        }

        [ChatCommand("about_license")]
        private void CommandAboutLicense(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage(LicenseLine);
            player.ChatMessage(UnofficialLine);
        }
    }
}
