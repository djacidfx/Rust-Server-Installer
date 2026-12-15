// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// DiscordInfo - /discord shows your community's invite link and a short description.
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an unofficial community project and is not affiliated with Facepunch Studios.
//
// This plugin makes NO web requests. It only prints text from the configuration file
// (oxide/config/DiscordInfo.json, Carbon: carbon/configs/DiscordInfo.json).
// An invite link is public information meant to be shared, so it is fine in a config file.
// Never put a private webhook URL or a bot token in this file.

using System;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("Discord Info", "WildCat Studio", "1.0.0")]
    [Description("Shows a configurable Discord invite link with /discord.")]
    public class DiscordInfo : RustPlugin
    {
        // The longest text we will send in one chat message.
        private const int MaxTextLength = 300;

        // ---------------------------------------------------------------
        // Configuration
        // ---------------------------------------------------------------

        private class PluginConfig
        {
            // CUSTOMIZE: your public invite link. The default is a made-up placeholder, not a real invite.
            [JsonProperty("Invite link")]
            public string InviteLink = "https://discord.gg/your-invite-code";

            // CUSTOMIZE: a short sentence telling players why to join.
            [JsonProperty("Description")]
            public string Description = "Join our community for news, support and events.";

            // CUSTOMIZE: the first line of the reply.
            [JsonProperty("Title")]
            public string Title = "Join our Discord";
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

        // Replaces missing values with empty text and trims whitespace and overlong text.
        private void Validate()
        {
            config.InviteLink = Tidy(config.InviteLink);
            config.Description = Tidy(config.Description);
            config.Title = Tidy(config.Title);
        }

        private string Tidy(string text)
        {
            if (text == null)
            {
                return string.Empty;
            }

            text = text.Trim();
            if (text.Length > MaxTextLength)
            {
                text = text.Substring(0, MaxTextLength);
            }

            return text;
        }

        // ---------------------------------------------------------------
        // Command
        // ---------------------------------------------------------------

        [ChatCommand("discord")]
        private void DiscordCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }

            // Nothing useful to show if the owner has not set a link, so say so politely.
            if (config == null || !LooksLikeLink(config.InviteLink))
            {
                player.ChatMessage("The Discord link has not been set up yet. Please ask an admin.");
                return;
            }

            if (config.Title.Length > 0)
            {
                player.ChatMessage(config.Title);
            }

            if (config.Description.Length > 0)
            {
                player.ChatMessage(config.Description);
            }

            player.ChatMessage(config.InviteLink);
        }

        // ---------------------------------------------------------------
        // Helpers
        // ---------------------------------------------------------------

        // A very small check: the text must start with http:// or https:// and contain no spaces.
        // It does not prove the invite works; it only catches an empty or obviously wrong value.
        private bool LooksLikeLink(string text)
        {
            if (string.IsNullOrEmpty(text) || text.Contains(" "))
            {
                return false;
            }

            return text.StartsWith("https://", StringComparison.OrdinalIgnoreCase)
                || text.StartsWith("http://", StringComparison.OrdinalIgnoreCase);
        }
    }
}
