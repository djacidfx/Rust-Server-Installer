// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("Localized Welcome", "WildCat Studio", "1.0.0")]
    public class LocalizedWelcome : RustPlugin
    {
        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                { "Welcome", "Welcome to the server, {0}!" },
                { "Hello", "Hello {0}. There are {1} player(s) online." },
                { "LanguageSet", "Your language is now: {0}." },
                { "LanguageUnknown", "Unknown language. Available languages: {0}." },
                { "LanguageUsage", "Usage: /welcome_lang [code]" }
            }, this, "en");
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null) return;

            string userId = player.UserIDString;
            string name = Clean(player.displayName);

            timer.Once(5f, () =>
            {
                if (player == null || !player.IsConnected) return;

                player.ChatMessage(Msg("Welcome", userId, name));
            });
        }

        [ChatCommand("hello")]
        private void CmdHello(BasePlayer player, string command, string[] args)
        {
            int online = BasePlayer.activePlayerList.Count;
            player.ChatMessage(Msg("Hello", player.UserIDString, Clean(player.displayName), online));
        }

        [ChatCommand("welcome_lang")]
        private void CmdLanguage(BasePlayer player, string command, string[] args)
        {
            string userId = player.UserIDString;

            if (args.Length != 1)
            {
                player.ChatMessage(Msg("LanguageUsage", userId));
                return;
            }

            string code = args[0].ToLowerInvariant();
            if (!LooksLikeLanguageCode(code) || !IsKnownLanguage(code))
            {
                player.ChatMessage(Msg("LanguageUnknown", userId, ListLanguages()));
                return;
            }

            lang.SetLanguage(code, userId);
            player.ChatMessage(Msg("LanguageSet", userId, code));
        }

        // Fetches the text for this player and fills in placeholders without ever throwing.
        private string Msg(string key, string userId, params object[] args)
        {
            string template = lang.GetMessage(key, this, userId);
            if (args == null || args.Length == 0) return template;

            try
            {
                return string.Format(template, args);
            }
            catch (FormatException)
            {
                PrintWarning("The message '" + key + "' has a placeholder that does not match its arguments. Check the lang files.");
                return template;
            }
        }

        // Player names are typed by players: remove characters that could be read as formatting tags.
        private static string Clean(string text)
        {
            if (string.IsNullOrEmpty(text)) return "player";

            string cleaned = text.Replace("<", "").Replace(">", "");
            if (cleaned.Length > 32) cleaned = cleaned.Substring(0, 32);
            return cleaned;
        }

        private static bool LooksLikeLanguageCode(string code)
        {
            if (code.Length < 2 || code.Length > 8) return false;

            foreach (char c in code)
            {
                if (!char.IsLetter(c) && c != '-') return false;
            }
            return true;
        }

        private bool IsKnownLanguage(string code)
        {
            foreach (string known in lang.GetLanguages(this))
            {
                if (known == code) return true;
            }
            return false;
        }

        private string ListLanguages()
        {
            List<string> codes = new List<string>();
            foreach (string known in lang.GetLanguages(this))
            {
                codes.Add(known);
            }
            return string.Join(", ", codes.ToArray());
        }
    }
}
