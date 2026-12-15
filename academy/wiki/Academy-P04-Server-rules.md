[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P04 Server rules

Level: Beginner · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

ServerRules prints your server's rules on demand. The rules live in a configuration file, so you can change them without touching code. Long lists are split into pages: `/rules` shows page 1, `/rules 2` shows page 2. The page number is typed by a player, so the plugin checks it carefully before use.

## Features

- `/rules` and `/rules <page>` for every player.
- Rules, header, page size and "next page" hint all come from the configuration.
- Rule numbers continue across pages.
- Page numbers are validated: letters, huge numbers, zero and negative numbers get a friendly message, never an error.
- Limits: at most 100 rules and 15 rules per page.
- A friendly message if no rules are configured.
- Damaged configuration files fall back to the defaults in memory and are left untouched for you to fix.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/rules` | Every player | Shows page 1 of the rules. |
| `/rules <page>` | Every player | Shows that page, for example `/rules 2`. Only the first word is read. |

## Permissions

None. The rules are public information.

## Configuration

The plugin creates `oxide/config/ServerRules.json` (Carbon: `carbon/configs/ServerRules.json`) on first load. Default (also in `ServerRules.config.example.json`):

```json
{
  "Header": "Server rules",
  "Rules per page": 5,
  "Rules": [
    "Be respectful to other players.",
    "No cheating or using exploits.",
    "No spamming or advertising in chat.",
    "Do not block spawn areas or roads with structures.",
    "Follow instructions from the admin team.",
    "Have fun!"
  ],
  "More pages text": "Type /rules {next} for the next page."
}
```

| Setting | Default | Meaning |
| --- | --- | --- |
| `Header` | `Server rules` | Title shown above each page, followed by "(page X of Y)". An empty value hides the line. |
| `Rules per page` | `5` | How many rules fit on one page. Values below 1 become 1 and above 15 become 15. |
| `Rules` | six sample rules | One entry per rule. Do not type the numbers; they are added automatically. Only the first 100 are used. |
| `More pages text` | `Type /rules {next} for the next page.` | Hint shown when more pages follow. `{next}` is replaced by the next page number. An empty value hides it. |

## Dependencies

None.

## Installation

1. Install Oxide or Carbon (never both).
2. Copy `ServerRules.cs` into the plugins folder with the exact file name.
   - Oxide: `oxide/plugins`
   - Carbon: `carbon/plugins`
3. Windows (PowerShell), Oxide example:

```powershell
Copy-Item .\ServerRules.cs C:\RustServer\oxide\plugins\ServerRules.cs
```

4. Ubuntu (bash), Oxide example. For Carbon use `carbon/plugins`:

```bash
cp ./ServerRules.cs /home/rust/server/oxide/plugins/ServerRules.cs
```

5. Wait for the plugin to load; it writes its configuration file. No permission is needed, so you do not use `oxide.grant` or `c.grant` for this plugin.
6. Edit the configuration file to hold your own rules, save it, then reload with `oxide.reload ServerRules` (Oxide) or `c.reload ServerRules` (Carbon).

## Customization

- Write your own rules in `Rules`. Keep each one short enough to read on one chat line.
- Raise or lower `Rules per page` to suit your chat window.
- Translate or reword the hint in `More pages text`.
- Change the fixed messages in `RulesCommand` (for example the "not set up yet" text).
- Add a rule-acceptance step later by combining this plugin with the data lessons ([Persistent player data](Academy-L059-Persistent-player-data)).

## Expected behavior

With the default configuration, `/rules` should show the header "Server rules (page 1 of 2)", rules 1 to 5 and the hint "Type /rules 2 for the next page." `/rules 2` should show rule 6 only. `/rules abc`, `/rules 0` and `/rules 99` should each produce a short explanation and no error in the console.

## Known limitations

- Rules are plain text; there is no per-language version.
- Long rules may wrap awkwardly in the chat window.
- Players can read the rules but the plugin does not record whether they did.
- Only the first word after `/rules` is read; the rest is ignored.
- Chat may display several lines in one message differently on different client versions; this is not verified.

## Qualification status

- Source-reviewed only.
- Not compiled.
- Not executed on a Rust server.
- Oxide status: source-level compatible in intent, not run.
- Carbon status: not run.
- Unverified assumptions that matter here: `BasePlayer.ChatMessage` exists and shows a multi-line string correctly; the config API (`Config.ReadObject`, `WriteObject`, `LoadDefaultConfig`) behaves on Carbon as documented for Oxide; `ObjectCreationHandling.Replace` is honoured by the bundled Newtonsoft.Json version.

> **Unverified:** Game members such as `BasePlayer.ChatMessage` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.


## Source files

### ServerRules.config.example.json

```json
{
  "Header": "Server rules",
  "Rules per page": 5,
  "Rules": [
    "Be respectful to other players.",
    "No cheating or using exploits.",
    "No spamming or advertising in chat.",
    "Do not block spawn areas or roads with structures.",
    "Follow instructions from the admin team.",
    "Have fun!"
  ],
  "More pages text": "Type /rules {next} for the next page."
}
```

### ServerRules.cs

```csharp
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
```

Repository folder: [academy/projects/P04-ServerRules](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P04-ServerRules)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
