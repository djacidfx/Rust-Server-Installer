---
id: P04
title: Server rules
summary: /rules shows configurable server rules in pages, with safe handling of page numbers typed by players.
level: b
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /rules
permissions: []
dependencies:
  - None
lessons:
  - L028
  - L030
  - L012
  - L013
  - L050
  - L054
  - L055
  - L056
---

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
- Add a rule-acceptance step later by combining this plugin with the data lessons ([Persistent player data](lesson:L059)).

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
