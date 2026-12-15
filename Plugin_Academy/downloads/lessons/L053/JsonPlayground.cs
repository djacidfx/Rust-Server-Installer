// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("JsonPlayground", "WildCat Studio", "1.0.0")]
    [Description("Shows how a C# object becomes JSON text and back.")]
    public class JsonPlayground : RustPlugin
    {
        private class DemoSettings
        {
            public string WelcomeMessage = "Welcome, {player}!";
            public bool ShowOnConnect = true;
            public int DelaySeconds = 5;
            public List<string> BlockedNames = new List<string> { "admin", "owner" };
        }

        private void OnServerInitialized()
        {
            DemoSettings original = new DemoSettings();

            // Object -> JSON text
            string text = JsonConvert.SerializeObject(original, Formatting.Indented);
            Puts("Serialized settings:");
            Puts(text);

            // JSON text -> object
            DemoSettings copy = JsonConvert.DeserializeObject<DemoSettings>(text);
            Puts("Round trip delay: " + copy.DelaySeconds + " seconds, "
                + copy.BlockedNames.Count + " blocked names.");

            // A trailing comma is not valid JSON, so reading it may fail.
            TryRead("trailing comma", "{ \"DelaySeconds\": 5, }");

            // Text that is not JSON at all.
            TryRead("not json", "DelaySeconds = 5");

            // A value of the wrong kind: a string where a number is expected.
            TryRead("wrong kind of value", "{ \"DelaySeconds\": \"soon\" }");
        }

        private void TryRead(string label, string text)
        {
            try
            {
                DemoSettings result = JsonConvert.DeserializeObject<DemoSettings>(text);
                if (result == null)
                {
                    PrintWarning("Case '" + label + "': reading gave no object.");
                    return;
                }
                Puts("Case '" + label + "': read delay " + result.DelaySeconds);
            }
            catch (Exception ex)
            {
                PrintWarning("Case '" + label + "' failed: " + ex.GetType().Name);
            }
        }
    }
}
