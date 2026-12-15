// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Example Author
// This is an unofficial plugin. It is not made, endorsed or supported by
// Facepunch Studios, Oxide, uMod or Carbon.

namespace Oxide.Plugins
{
    [Info("LicenseNotice", "WildCat Studio", "1.0.0")]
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
