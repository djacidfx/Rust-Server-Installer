[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P05 Discord information

Level: Beginner · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

DiscordInfo gives players an easy way to find your community's Discord. A player types `/discord` and sees a title, a short description and the invite link. All three come from the configuration file.

This plugin does not talk to Discord. It sends no web requests and has no bot or webhook. It only prints text. Sending messages to Discord is a different, more sensitive topic covered in [Discord webhook integrations](Academy-L086-Discord-webhook-integrations).

## Features

- `/discord` for every player.
- Title, description and invite link are configurable.
- If the link is empty or does not look like a web address, players see a polite "not set up yet" message.
- Text is trimmed and limited to 300 characters per setting.
- No web requests, no data file, no secrets.
- Damaged configuration files fall back to the defaults in memory and are left untouched for you to fix.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/discord` | Every player | Shows the title, the description and the invite link in chat. Extra words are ignored. |

## Permissions

None. An invite link is meant to be shared with everyone.

## Configuration

The plugin creates `oxide/config/DiscordInfo.json` (Carbon: `carbon/configs/DiscordInfo.json`). The default (also in `DiscordInfo.config.example.json`) is:

```json
{
  "Invite link": "https://discord.gg/your-invite-code",
  "Description": "Join our community for news, support and events.",
  "Title": "Join our Discord"
}
```

| Setting | Default | Meaning |
| --- | --- | --- |
| `Invite link` | `https://discord.gg/your-invite-code` | A placeholder, not a real invite. Replace it with your own public invite. It must start with `http://` or `https://` and contain no spaces. |
| `Description` | `Join our community for news, support and events.` | One sentence shown under the title. Empty hides it. |
| `Title` | `Join our Discord` | First line of the reply. Empty hides it. |

> **Security:** Only put a public invite link in this file. Never put a webhook URL, a bot token or any password in it. Anyone with access to the configuration file can read it, and plugin configuration files are often shared when asking for help.

## Dependencies

None.

## Installation

1. Install Oxide or Carbon (never both).
2. Copy `DiscordInfo.cs` into the plugins folder with the exact file name.
   - Oxide: `oxide/plugins`
   - Carbon: `carbon/plugins`
3. Windows (PowerShell), Oxide example:

```powershell
Copy-Item .\DiscordInfo.cs C:\RustServer\oxide\plugins\DiscordInfo.cs
```

4. Ubuntu (bash), Oxide example. For Carbon use `carbon/plugins`:

```bash
cp ./DiscordInfo.cs /home/rust/server/oxide/plugins/DiscordInfo.cs
```

5. Wait for the plugin to load; it writes its configuration file. No permission is needed, so you do not use `oxide.grant` or `c.grant` for this plugin.
6. Put your own invite link in the configuration file, save it, then reload with `oxide.reload DiscordInfo` (Oxide) or `c.reload DiscordInfo` (Carbon).

## Customization

- Set your own invite link, title and description.
- Rename the command by changing `[ChatCommand("discord")]`.
- Add a second link (website, donation page) by adding another setting and another `player.ChatMessage` line.
- Combine it with [Welcome messages](Academy-P03-Welcome-messages) by mentioning `/discord` in a welcome line.

## Expected behavior

With the default configuration the invite link is a placeholder, so `/discord` will show the title, description and the placeholder address. Once you set your real link, players should see that instead. If you clear the link, players should see "The Discord link has not been set up yet. Please ask an admin." Nothing should be sent over the network.

## Known limitations

- Rust chat does not necessarily make links clickable; players may have to copy the text. This is not verified.
- The link check is only a basic format check; it cannot tell whether the invite has expired.
- Discord invite links can expire or be revoked; use a permanent invite and test it yourself.
- There is no cooldown, so a player could repeat the command often. The reply is three short lines, so the impact is small.
- Only English text is shown unless you edit the configuration.

## Qualification status

- Source-reviewed only.
- Not compiled.
- Not executed on a Rust server.
- Oxide status: source-level compatible in intent, not run.
- Carbon status: not run.
- Unverified assumptions that matter here: `BasePlayer.ChatMessage` exists with this name; the config API behaves on Carbon as documented for Oxide; how the game client displays a URL in chat.

> **Unverified:** Game members such as `BasePlayer.ChatMessage` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.


## Source files

### DiscordInfo.config.example.json

```json
{
  "Invite link": "https://discord.gg/your-invite-code",
  "Description": "Join our community for news, support and events.",
  "Title": "Join our Discord"
}
```

### DiscordInfo.cs

```csharp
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
```

Repository folder: [academy/projects/P05-DiscordInfo](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P05-DiscordInfo)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
