// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
namespace Oxide.Plugins
{
    [Info("DeployProbe", "YourName", "1.0.0")]
    [Description("Prints its version when it loads and when it unloads, to show that a deployment reached the server.")]
    public class DeployProbe : RustPlugin
    {
        private const string PluginVersion = "1.0.0";

        private void OnServerInitialized()
        {
            Puts("DeployProbe " + PluginVersion + " is running.");
        }

        private void Unload()
        {
            Puts("DeployProbe " + PluginVersion + " is unloading.");
        }
    }
}
