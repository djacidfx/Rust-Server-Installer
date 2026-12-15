// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
namespace Oxide.Plugins
{
    [Info("LogDemo", "YourName", "1.0.0")]
    [Description("Writes information, warning and error lines and logs a problem it catches on purpose.")]
    public class LogDemo : RustPlugin
    {
        private Timer reminder;

        private void Init()
        {
            Puts("LogDemo: Init, the earliest stage.");
        }

        private void Loaded()
        {
            Puts("LogDemo: Loaded.");
        }

        private void OnServerInitialized()
        {
            Puts("LogDemo: the server has finished starting. This is an information line.");
            PrintWarning("LogDemo: this is a warning line. Something is odd, but nothing is broken.");

            try
            {
                int zero = 0;
                int result = 10 / zero;
                Puts("LogDemo: result is " + result);
            }
            catch (System.DivideByZeroException ex)
            {
                PrintError("LogDemo: caught a problem on purpose: " + ex.GetType().Name);
            }

            reminder = timer.Once(5f, () => Puts("LogDemo: five seconds after start."));
        }

        private void Unload()
        {
            if (reminder != null)
            {
                reminder.Destroy();
            }

            Puts("LogDemo: Unload.");
        }
    }
}
