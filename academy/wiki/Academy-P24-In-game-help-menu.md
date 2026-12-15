[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P24 In-game help menu

Level: Advanced · Framework: Oxide RustPlugin (Carbon reuses the Oxide CUI namespace; not verified by this project)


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

**HelpMenu.config.json** (complete file)

```json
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
- Change the anchors in `AddRoot`, `AddTabs` and `AddBody` to move or resize the panel (see [Anchors, offsets and screen scaling](Academy-L077-Anchors-offsets-and-screen-scaling)).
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


## Source files

### HelpMenu.config.example.json

```json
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

### HelpMenu.cs

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// HelpMenu - a tabbed in-game help menu built with the Rust CUI classes.
// Framework: Oxide RustPlugin style (Carbon reuses the Oxide CUI namespace; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is unofficial and is not affiliated with Facepunch, Oxide or Carbon.
using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("HelpMenu", "WildCat Studio", "1.0.0")]
    [Description("A tabbed help menu with pages defined in the config and per-page permissions.")]
    public class HelpMenu : RustPlugin
    {
        #region Constants and state

        private const string PermUse = "helpmenu.use";
        private const string RootName = "HelpMenu_Root";
        private const string CmdPage = "helpmenu.page";   // console command run by the tab buttons
        private const string CmdClose = "helpmenu.close"; // console command run by the close button
        private const int MaxPages = 6;
        private const int MaxLines = 14;

        private ConfigData _config;

        // What we need to remember about one open menu: the page and every element name,
        // so we can destroy exactly what we created.
        private class MenuState
        {
            public int Page;
            public List<string> Names = new List<string>();
        }

        private readonly Dictionary<ulong, MenuState> _open = new Dictionary<ulong, MenuState>();

        #endregion

        #region Configuration

        private class PageConfig
        {
            [JsonProperty("Title")]
            public string Title = "Page";

            // CUSTOMIZE: leave empty to show the page to everyone with helpmenu.use.
            // A value must start with "helpmenu." (for example "helpmenu.staff").
            [JsonProperty("Permission (empty = no extra permission)")]
            public string Permission = "";

            [JsonProperty("Lines")]
            public List<string> Lines = new List<string>();
        }

        private class ConfigData
        {
            [JsonProperty("Menu title")]
            public string MenuTitle = "Server Help";

            [JsonProperty("Panel color (r g b a)")]
            public string PanelColor = "0.08 0.08 0.1 0.95";

            [JsonProperty("Tab color (r g b a)")]
            public string TabColor = "0.25 0.25 0.3 1";

            [JsonProperty("Selected tab color (r g b a)")]
            public string TabSelectedColor = "0.2 0.5 0.8 1";

            // CUSTOMIZE: edit, add or remove pages. Replace keeps the file's list as written.
            [JsonProperty("Pages", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<PageConfig> Pages = new List<PageConfig>
            {
                new PageConfig
                {
                    Title = "Welcome",
                    Lines = new List<string>
                    {
                        "Welcome to the server.",
                        "Be kind, read the rules and have fun.",
                        "Type /helpmenu at any time to open this menu."
                    }
                },
                new PageConfig
                {
                    Title = "Commands",
                    Lines = new List<string>
                    {
                        "/helpmenu - open this menu",
                        "Ask an admin which other commands this server offers."
                    }
                },
                new PageConfig
                {
                    Title = "Staff",
                    Permission = "helpmenu.staff",
                    Lines = new List<string>
                    {
                        "This page is only shown to players with helpmenu.staff.",
                        "Use it for moderation reminders."
                    }
                }
            };
        }

        protected override void LoadDefaultConfig()
        {
            _config = new ConfigData();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(_config, true);
        }

        private void LoadSettings()
        {
            bool parsed = true;
            try
            {
                _config = Config.ReadObject<ConfigData>();
            }
            catch (Exception ex)
            {
                parsed = false;
                _config = null;
                PrintWarning("Could not read the config file: " + ex.GetType().Name);
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
            }
            if (_config == null)
            {
                _config = new ConfigData();
                parsed = false;
            }

            _config.MenuTitle = Trim(_config.MenuTitle, 40, "Server Help");
            _config.PanelColor = ColorOr(_config.PanelColor, "0.08 0.08 0.1 0.95");
            _config.TabColor = ColorOr(_config.TabColor, "0.25 0.25 0.3 1");
            _config.TabSelectedColor = ColorOr(_config.TabSelectedColor, "0.2 0.5 0.8 1");
            if (_config.Pages == null) _config.Pages = new List<PageConfig>();

            // Keep the menu within sane limits and accept only well-formed permission names.
            var clean = new List<PageConfig>();
            foreach (PageConfig page in _config.Pages)
            {
                if (page == null || clean.Count >= MaxPages) continue;
                page.Title = Trim(page.Title, 18, "Page");
                if (page.Lines == null) page.Lines = new List<string>();
                if (page.Lines.Count > MaxLines) page.Lines.RemoveRange(MaxLines, page.Lines.Count - MaxLines);
                for (int i = 0; i < page.Lines.Count; i++) page.Lines[i] = Trim(page.Lines[i], 120, "");

                string perm = (page.Permission ?? "").Trim().ToLowerInvariant();
                if (perm.Length > 0 && !perm.StartsWith("helpmenu.", StringComparison.Ordinal))
                {
                    PrintWarning("Page '" + page.Title + "' skipped: permission '" + perm + "' must start with 'helpmenu.'.");
                    continue;
                }
                page.Permission = perm;
                clean.Add(page);
            }
            _config.Pages = clean;

            if (parsed) SaveConfig();
        }

        private static string Trim(string text, int max, string fallback)
        {
            if (string.IsNullOrEmpty(text)) return fallback;
            return text.Length > max ? text.Substring(0, max) : text;
        }

        // A color is four space-separated numbers; anything else falls back to the default.
        private static string ColorOr(string value, string fallback)
        {
            if (string.IsNullOrWhiteSpace(value)) return fallback;
            string[] parts = value.Trim().Split(' ');
            if (parts.Length != 4) return fallback;
            foreach (string part in parts)
            {
                float number;
                if (!float.TryParse(part, System.Globalization.NumberStyles.Float,
                    System.Globalization.CultureInfo.InvariantCulture, out number)) return fallback;
                if (number < 0f || number > 1f) return fallback; // colour channels are fractions from 0 to 1
            }
            return value.Trim();
        }

        #endregion

        #region Localization

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to use the help menu.",
                ["Close"] = "Close",
                ["NoPages"] = "The help menu has no pages for you."
            }, this, "en");
        }

        private string Msg(BasePlayer player, string key)
        {
            return lang.GetMessage(key, this, player != null ? player.UserIDString : null);
        }

        #endregion

        #region Lifecycle

        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
        }

        // Page permissions come from the config, which is ready in Loaded().
        private void Loaded()
        {
            LoadSettings();
            foreach (PageConfig page in _config.Pages)
            {
                if (page.Permission.Length > 0) permission.RegisterPermission(page.Permission, this);
            }
        }

        private void Unload()
        {
            // Remove the menu from every player who still has it open.
            foreach (BasePlayer player in BasePlayer.activePlayerList)
            {
                if (player != null) CloseMenu(player);
            }
            _open.Clear();
        }

        // Documented Oxide hook: void OnPlayerDisconnected(BasePlayer basePlayer, string strReason)
        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null) _open.Remove(player.userID); // the client UI disappears with the connection
        }

        #endregion

        #region Commands

        [ChatCommand("helpmenu")]
        private void CmdOpen(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage(Msg(player, "NoPermission"));
                return;
            }
            if (VisiblePages(player).Count == 0)
            {
                player.ChatMessage(Msg(player, "NoPages"));
                return;
            }
            ShowPage(player, 0);
        }

        // Button callback. A player can send this command without ever seeing the button, so
        // everything is checked again here (permission, menu state, page number, page access).
        [ConsoleCommand(CmdPage)]
        private void CmdPageCallback(ConsoleSystem.Arg arg)
        {
            BasePlayer player = CallerOf(arg);
            if (player == null || !player.IsConnected) return;
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                CloseMenu(player); // permission was revoked while the menu was open
                return;
            }
            if (!_open.ContainsKey(player.userID)) return; // ignore callbacks for a menu that is not open

            string[] args = ArgsOf(arg);
            int index;
            if (args.Length != 1 || args[0].Length > 3
                || !int.TryParse(args[0], System.Globalization.NumberStyles.None,
                    System.Globalization.CultureInfo.InvariantCulture, out index))
            {
                return;
            }

            // VisiblePages applies the per-page permission again for THIS player.
            if (index < 0 || index >= VisiblePages(player).Count) return;
            ShowPage(player, index);
        }

        [ConsoleCommand(CmdClose)]
        private void CmdCloseCallback(ConsoleSystem.Arg arg)
        {
            BasePlayer player = CallerOf(arg);
            if (player == null) return;
            CloseMenu(player); // closing needs no permission, and is harmless if nothing is open
        }

        #endregion

        #region Menu building

        // The pages this player may see right now (permissions are read at call time).
        private List<PageConfig> VisiblePages(BasePlayer player)
        {
            var result = new List<PageConfig>();
            foreach (PageConfig page in _config.Pages)
            {
                if (page.Permission.Length == 0 || permission.UserHasPermission(player.UserIDString, page.Permission))
                {
                    result.Add(page);
                }
            }
            return result;
        }

        private void ShowPage(BasePlayer player, int index)
        {
            List<PageConfig> pages = VisiblePages(player);
            if (index < 0 || index >= pages.Count) return;

            CloseMenu(player); // destroy the old elements before adding new ones with new names

            var container = new CuiElementContainer();
            AddRoot(container);
            AddTitle(container);
            AddTabs(container, pages, index);
            AddBody(container, pages[index]);
            AddCloseButton(container, player);

            var state = new MenuState { Page = index };
            foreach (CuiElement element in container) state.Names.Add(element.Name);

            if (CuiHelper.AddUi(player, container)) _open[player.userID] = state;
        }

        private void CloseMenu(BasePlayer player)
        {
            MenuState state;
            if (!_open.TryGetValue(player.userID, out state)) return;
            CuiHelper.DestroyUi(player, state.Names); // DestroyUi(BasePlayer, List<string>) overload
            _open.Remove(player.userID);
        }

        private void AddRoot(CuiElementContainer container)
        {
            container.Add(new CuiElement
            {
                Name = RootName,
                Parent = "Overlay",
                Components = new List<ICuiComponent>
                {
                    new CuiImageComponent { Color = _config.PanelColor },
                    new CuiRectTransformComponent { AnchorMin = "0.25 0.2", AnchorMax = "0.75 0.8" },
                    new CuiNeedsCursorComponent() // shows the mouse cursor so buttons can be clicked
                }
            });
        }

        private void AddTitle(CuiElementContainer container)
        {
            container.Add(new CuiLabel
            {
                Text = new CuiTextComponent { Text = _config.MenuTitle, FontSize = 22, Align = TextAnchor.MiddleLeft, Color = "1 1 1 1" },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0.03 0.9", AnchorMax = "0.8 0.99" }
            }, RootName);
        }

        private void AddTabs(CuiElementContainer container, List<PageConfig> pages, int selected)
        {
            float width = 0.94f / pages.Count;
            for (int i = 0; i < pages.Count; i++)
            {
                float left = 0.03f + width * i;
                container.Add(new CuiButton
                {
                    Button = new CuiButtonComponent
                    {
                        Command = CmdPage + " " + i,
                        Color = i == selected ? _config.TabSelectedColor : _config.TabColor
                    },
                    RectTransform = new CuiRectTransformComponent
                    {
                        AnchorMin = left.ToString("0.###", System.Globalization.CultureInfo.InvariantCulture) + " 0.8",
                        AnchorMax = (left + width - 0.01f).ToString("0.###", System.Globalization.CultureInfo.InvariantCulture) + " 0.88"
                    },
                    Text = new CuiTextComponent { Text = pages[i].Title, FontSize = 14, Align = TextAnchor.MiddleCenter, Color = "1 1 1 1" }
                }, RootName);
            }
        }

        private void AddBody(CuiElementContainer container, PageConfig page)
        {
            container.Add(new CuiLabel
            {
                Text = new CuiTextComponent
                {
                    Text = string.Join("\n", page.Lines.ToArray()),
                    FontSize = 15,
                    Align = TextAnchor.UpperLeft,
                    Color = "0.9 0.9 0.9 1"
                },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0.04 0.14", AnchorMax = "0.96 0.77" }
            }, RootName);
        }

        private void AddCloseButton(CuiElementContainer container, BasePlayer player)
        {
            container.Add(new CuiButton
            {
                Button = new CuiButtonComponent { Command = CmdClose, Color = "0.6 0.2 0.2 1" },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0.38 0.03", AnchorMax = "0.62 0.11" },
                Text = new CuiTextComponent { Text = Msg(player, "Close"), FontSize = 15, Align = TextAnchor.MiddleCenter, Color = "1 1 1 1" }
            }, RootName);
        }

        #endregion

        #region Game-member helpers (confirm these in your IDE)

        // UNVERIFIED: ConsoleSystem.Arg.Player() is commonly used to find the sender of a console
        // command, but it is not confirmed by the Oxide or Carbon documentation. Confirm in your IDE.
        // If it differs, this is the only place to change.
        private BasePlayer CallerOf(ConsoleSystem.Arg arg)
        {
            return arg != null ? arg.Player() : null;
        }

        // UNVERIFIED: ConsoleSystem.Arg.Args is expected to hold the words after the command name
        // (inferred, not confirmed). Confirm in your IDE.
        private string[] ArgsOf(ConsoleSystem.Arg arg)
        {
            string[] args = arg != null ? arg.Args : null;
            return args ?? new string[0];
        }

        #endregion
    }
}
```

Repository folder: [academy/projects/P24-HelpMenu](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P24-HelpMenu)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
