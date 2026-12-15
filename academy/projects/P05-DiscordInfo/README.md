---
id: P05
title: Discord information
summary: /discord prints a configurable invite link and description. It makes no web requests and holds no secrets.
level: b
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /discord
permissions: []
dependencies:
  - None
lessons:
  - L028
  - L030
  - L054
  - L055
  - L056
  - L086
---

## Overview

DiscordInfo gives players an easy way to find your community's Discord. A player types `/discord` and sees a title, a short description and the invite link. All three come from the configuration file.

This plugin does not talk to Discord. It sends no web requests and has no bot or webhook. It only prints text. Sending messages to Discord is a different, more sensitive topic covered in [Discord webhook integrations](lesson:L086).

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
- Combine it with [Welcome messages](project:P03) by mentioning `/discord` in a welcome line.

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
