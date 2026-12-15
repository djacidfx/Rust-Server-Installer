// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// ServerRules - shows the server rules with /rules, one page at a time.
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an unofficial community project and is not affiliated with Facepunch Studios.
//
// Players type /rules for page 1, or /rules 2 for page 2, and so on.
// The rules, the page size and the header text are read from the configuration file
// (oxide/config/ServerRules.json, Carbon: carbon/configs/ServerRules.json).

using System;
using System.Collections.Generic;
using System.Text;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("Server Rules", "WildCat Studio", "1.0.0")]
    [Description("Shows configurable server rules with /rules, split into pages.")]
    public class ServerRules : RustPlugin
    {
        // Safety limits so a bad config cannot flood the chat.
        private const int MinLinesPerPage = 1;
        private const int MaxLinesPerPage = 15;
        private const int MaxRules = 100;

        // ---------------------------------------------------------------
        // Configuration
        // ---------------------------------------------------------------

        private class PluginConfig
        {
            // CUSTOMIZE: the title line shown above every page.
            [JsonProperty("Header")]
            public string Header = "Server rules";

            // CUSTOMIZE: how many rules appear on one page (1 to 15).
            [JsonProperty("Rules per page")]
            public int RulesPerPage = 5;

            // CUSTOMIZE: your rules, one entry per rule. Numbering is added automatically.
            [JsonProperty("Rules", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> Rules = new List<string>
            {
                "Be respectful to other players.",
                "No cheating or using exploits.",
                "No spamming or advertising in chat.",
                "Do not block spawn areas or roads with structures.",
                "Follow instructions from the admin team.",
                "Have fun!"
            };

            // CUSTOMIZE: shown under the last line when there are more pages. {next} becomes the next page number.
            [JsonProperty("More pages text")]
            public string MorePagesText = "Type /rules {next} for the next page.";
        }

        private PluginConfig config;
        private bool configReadFailed;   // true when the file could not be read; the file is then never overwritten

        protected override void LoadDefaultConfig()
        {
            config = new PluginConfig();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();
            configReadFailed = false;

            try
            {
                config = Config.ReadObject<PluginConfig>();
                if (config == null)
                {
                    throw new InvalidOperationException("The configuration was empty.");
                }
            }
            catch (Exception)
            {
                configReadFailed = true;
                PrintWarning("The configuration file could not be read. Using the default settings; the file was NOT overwritten. Fix it and reload.");
                LoadDefaultConfig();
            }

            Validate();
            if (!configReadFailed)
            {
                SaveConfig();
            }
        }

        protected override void SaveConfig()
        {
            // Never overwrite a file we could not read: the administrator's edits would be lost.
            if (config == null || configReadFailed)
            {
                return;
            }

            Config.WriteObject(config, true);
        }

        // Repairs values that would cause errors.
        private void Validate()
        {
            if (config.Rules == null)
            {
                config.Rules = new List<string>();
            }

            if (config.Rules.Count > MaxRules)
            {
                config.Rules.RemoveRange(MaxRules, config.Rules.Count - MaxRules);
            }

            if (config.RulesPerPage < MinLinesPerPage)
            {
                config.RulesPerPage = MinLinesPerPage;
            }

            if (config.RulesPerPage > MaxLinesPerPage)
            {
                config.RulesPerPage = MaxLinesPerPage;
            }

            if (config.Header == null)
            {
                config.Header = string.Empty;
            }

            if (config.MorePagesText == null)
            {
                config.MorePagesText = string.Empty;
            }
        }

        // ---------------------------------------------------------------
        // Command
        // ---------------------------------------------------------------

        [ChatCommand("rules")]
        private void RulesCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }

            if (config == null || config.Rules.Count == 0)
            {
                player.ChatMessage("The server rules have not been set up yet.");
                return;
            }

            int totalPages = GetTotalPages();
            int page = 1;

            // Read the optional page number. Players can type anything, so we check it carefully.
            if (args != null && args.Length > 0)
            {
                // A very long word cannot be a sensible page number; reject it before parsing.
                if (args[0].Length > 6 || !int.TryParse(args[0], out page))
                {
                    player.ChatMessage("Please type a page number, for example /rules 2.");
                    return;
                }
            }

            if (page < 1 || page > totalPages)
            {
                player.ChatMessage("There is no page " + page + ". Choose a page from 1 to " + totalPages + ".");
                return;
            }

            player.ChatMessage(BuildPage(page, totalPages));
        }

        // ---------------------------------------------------------------
        // Helpers
        // ---------------------------------------------------------------

        // How many pages are needed to show every rule (always at least 1).
        private int GetTotalPages()
        {
            int count = config.Rules.Count;
            int perPage = config.RulesPerPage;
            int pages = (count + perPage - 1) / perPage;
            return pages < 1 ? 1 : pages;
        }

        // Builds the text for one page. Rule numbers continue across pages (page 2 starts at 6 when 5 per page).
        private string BuildPage(int page, int totalPages)
        {
            StringBuilder text = new StringBuilder();

            if (config.Header.Length > 0)
            {
                text.AppendLine(config.Header + " (page " + page + " of " + totalPages + ")");
            }

            int first = (page - 1) * config.RulesPerPage;
            int last = Math.Min(first + config.RulesPerPage, config.Rules.Count);

            for (int i = first; i < last; i++)
            {
                string rule = config.Rules[i];
                if (string.IsNullOrEmpty(rule))
                {
                    continue;
                }

                text.AppendLine((i + 1) + ". " + rule);
            }

            if (page < totalPages && config.MorePagesText.Length > 0)
            {
                text.Append(config.MorePagesText.Replace("{next}", (page + 1).ToString()));
            }

            return text.ToString().TrimEnd();
        }
    }
}
