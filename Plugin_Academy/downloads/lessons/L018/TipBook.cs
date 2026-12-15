// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("TipBook", "WildCat Studio", "1.0.0")]
    [Description("Shows rotating server tips; teaches attributes, namespaces and access modifiers.")]
    public class TipBook : RustPlugin
    {
        private const string UsePermission = "tipbook.use";

        // A helper class. Its data is private; other code can only use its public methods.
        private class TipList
        {
            private const int MaxTips = 50;
            private const int MaxLength = 120;

            private readonly List<string> tips = new List<string>();
            private int next;

            // A read-only property: others may ask how many tips there are, not change it.
            public int Count
            {
                get { return tips.Count; }
            }

            // The single door for adding a tip: it enforces the limits.
            public bool Add(string tip)
            {
                if (string.IsNullOrEmpty(tip) || tips.Count >= MaxTips)
                {
                    return false;
                }

                if (tip.Length > MaxLength)
                {
                    tip = tip.Substring(0, MaxLength);
                }

                tips.Add(tip);
                return true;
            }

            // Returns the next tip, wrapping around. Returns null when there are none.
            public string Next()
            {
                if (tips.Count == 0)
                {
                    return null;
                }

                string tip = tips[next];
                next = (next + 1) % tips.Count;
                return tip;
            }
        }

        private readonly TipList tipList = new TipList();

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);

            tipList.Add("Use /tip for a new tip.");
            tipList.Add("Wood and stone are quickest with a hatchet or pickaxe.");
            tipList.Add("Never share a door code you want to keep private.");
        }

        [ChatCommand("tip")]
        private void TipCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            string tip = tipList.Next();
            player.ChatMessage(tip ?? "There are no tips yet.");
        }

        [ChatCommand("tipcount")]
        private void TipCountCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            player.ChatMessage($"There are {tipList.Count} tips.");
        }
    }
}
