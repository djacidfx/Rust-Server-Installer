---
id: P24
title: In-game help menu
summary: A tabbed help menu drawn with CUI, pages and per-page permissions from the config, permission re-checks in callbacks and full cleanup.
level: a
framework: Oxide RustPlugin (Carbon reuses the Oxide CUI namespace; not verified by this project)
commands:
  - /helpmenu
permissions:
  - helpmenu.use
  - helpmenu.staff
dependencies:
  - None
lessons:
  - L073
  - L074
  - L075
  - L076
  - L077
  - L078
  - L092
---

## Overview

HelpMenu shows a centred panel with tabs. Each tab is a page of text taken from the config, so a server owner can describe rules, commands and staff notes without touching code. Pages can require their own permission. The menu uses only these CUI types from Oxide's published source: `CuiElementContainer`, `CuiElement`, `CuiLabel`, `CuiButton`, the image, text, button and rect-transform components, `CuiNeedsCursorComponent`, and `CuiHelper.AddUi` / `DestroyUi`.

The tab and close buttons run console commands. Because a client can send those commands without seeing a button, the callbacks check everything again.

## Features

- `/helpmenu` opens the first page the player may see.
- Up to 6 pages with up to 14 lines of up to 120 characters each (extra data is trimmed on load).
- Optional per-page permission, validated on load (must start with `helpmenu.`), re-evaluated on every click.
- Cursor shown while the menu is open; close button.
- Exact cleanup: the plugin remembers the names of the elements it created and destroys them when the menu closes, when the plugin unloads and when a player's state is dropped on disconnect.
- Colors and texts come from the config and the lang file.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/helpmenu` | Players with `helpmenu.use` | Opens the menu. |
| `helpmenu.page <number>` (console, sent by the tab buttons) | Players with `helpmenu.use` who have the menu open | Switches page; refuses pages the player may not see. Not meant to be typed. |
| `helpmenu.close` (console, sent by the close button) | Anyone | Closes the player's own menu. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `helpmenu.use` | Open the menu and switch pages. |
| `helpmenu.staff` | Used by the example "Staff" page; shows that page. You can define other `helpmenu.<name>` permissions in the config; they are registered when the plugin loads. |

## Configuration

The file `oxide/config/HelpMenu.json` (Carbon: `carbon/configs/HelpMenu.json`) is created on first load.

| Setting | Meaning |
| --- | --- |
| `Menu title` | Heading text (up to 40 characters). |
| `Panel color (r g b a)` | Four numbers from 0 to 1 separated by spaces. Anything else falls back to the default. |
| `Tab color (r g b a)` / `Selected tab color (r g b a)` | Tab colors. |
| `Pages` | List of pages. |
| `Title` | Tab text (up to 18 characters). |
| `Permission (empty = no extra permission)` | A permission that must start with `helpmenu.`. Pages with another prefix are skipped with a warning. |
| `Lines` | The text lines of the page. |

Default file:

```json file=HelpMenu.config.json
{
  "Menu title": "Server Help",
  "Panel color (r g b a)": "0.08 0.08 0.1 0.95",
  "Tab color (r g b a)": "0.25 0.25 0.3 1",
  "Selected tab color (r g b a)": "0.2 0.5 0.8 1",
  "Pages": [
    {
      "Title": "Welcome",
      "Permission (empty = no extra permission)": "",
      "Lines": [
        "Welcome to the server.",
        "Be kind, read the rules and have fun.",
        "Type /helpmenu at any time to open this menu."
      ]
    },
    {
      "Title": "Commands",
      "Permission (empty = no extra permission)": "",
      "Lines": [
        "/helpmenu - open this menu",
        "Ask an admin which other commands this server offers."
      ]
    },
    {
      "Title": "Staff",
      "Permission (empty = no extra permission)": "helpmenu.staff",
      "Lines": [
        "This page is only shown to players with helpmenu.staff.",
        "Use it for moderation reminders."
      ]
    }
  ]
}
```

Plain text only: the plugin does not process player-supplied text, only text written by the server owner.

## Dependencies

None.

## Installation

1. Copy `HelpMenu.cs` into the plugin folder (plugins hot-load).
   - Oxide, Windows: `<server>\oxide\plugins\`
   - Oxide, Ubuntu: `<server>/oxide/plugins/`
   - Carbon, Windows: `<server>\carbon\plugins\`
   - Carbon, Ubuntu: `<server>/carbon/plugins/`
2. Read the section "Game-member helpers" in the source and confirm the two members in your IDE (see Qualification status).
3. Grant permissions. Oxide: `oxide.grant group default helpmenu.use` and `oxide.grant group admin helpmenu.staff`. Carbon: `c.grant group default helpmenu.use` and `c.grant group admin helpmenu.staff`.
4. Reload after code or config edits: Oxide `oxide.reload HelpMenu`, Carbon `c.reload HelpMenu`. Reloading also removes the menu from players who had it open.

## Customization

- Edit pages, titles and lines in the config; add a page with its own permission such as `helpmenu.vip`.
- Change the anchors in `AddRoot`, `AddTabs` and `AddBody` to move or resize the panel (see [Anchors, offsets and screen scaling](lesson:L077)).
- Change `Parent = "Overlay"` to another layer once you know which CUI layers the game offers (the default Oxide parent is `"Hud"`).
- Add a second chat command alias by registering another `[ChatCommand("...")]` method that calls `ShowPage`.

## Expected behavior

If the plugin loads and `helpmenu.use` is granted, `/helpmenu` should show a dark panel with a title, tabs, text and a Close button, and the mouse cursor should appear. Clicking a tab should show that page; clicking Close should remove the panel. A player without `helpmenu.staff` should not see the Staff tab. Reloading the plugin should remove open menus.

## Known limitations

- Menus are rebuilt on every page change (destroy then add); this is simple but sends the whole panel again.
- Text does not scroll; extra lines beyond 14 are cut, and very long lines can overflow the panel.
- Changing the config requires a reload; open menus keep their old pages until closed.
- Client behaviour when two plugins use the same element names is not documented here; the root name `HelpMenu_Root` is specific to this plugin.
- Keyboard focus is not used; Escape closing the menu was not verified.
- CUI member names and behaviour can change with Oxide and Rust updates.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here:

- `ConsoleSystem.Arg.Player()` and `ConsoleSystem.Arg.Args` are isolated in `CallerOf` and `ArgsOf`; neither is confirmed by the Oxide or Carbon documentation. Confirm them in your IDE.
- `player.ChatMessage(...)`, `IsConnected` come from the game assemblies and are not confirmed by the Oxide or Carbon documentation.
- Carbon is described as shipping its own copy of `CuiHelper` in the namespace `Oxide.Game.Rust.Cui`; this plugin was not run there.
- That a button `Command` reaches a `[ConsoleCommand]` handler with the extra words in `Args` is inferred, not confirmed.
- The `DestroyUi(player, List<string>)` overload is taken from Oxide's published source. The code collects every element name after building the container and destroys each one, because how the client treats children when only a parent is destroyed is not confirmed.
- Component initialization of `CuiElement.Components` is created explicitly in the code instead of being assumed.

> **Unverified:** Game members such as `BasePlayer` members come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.
