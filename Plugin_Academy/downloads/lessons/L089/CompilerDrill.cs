// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("CompilerDrill", "WildCat Studio", "1.0.0")]
    [Description("A small plugin used to practise reading compiler messages.")]
    public class CompilerDrill : RustPlugin
    {
        private readonly List<string> notes = new List<string>();

        private void Init()
        {
            notes.Add("Plugin initialised");
            Puts("CompilerDrill started with {0} note(s).", notes.Count);
        }

        [ChatCommand("drill")]
        private void CmdDrill(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("Compiler drill is loaded. Notes recorded: " + notes.Count);
        }
    }
}
