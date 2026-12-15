// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using System.Globalization;
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("PlayerMenu", "WildCat Studio", "1.0.0")]
    [Description("A tabbed in-game menu with safe, rate-limited button callbacks")]
    public class PlayerMenu : RustPlugin
    {
        private const string PermUse = "playermenu.use";
        private const string PermAdmin = "playermenu.admin";
        private const string RootName = "PlayerMenu_Root";
        private const double MinSecondsBetweenActions = 0.25;
        private const int MaxLines = 10;

        private class TabInfo
        {
            public string Id;
            public string Title;
            public bool AdminOnly;
        }

        private class MenuState
        {
            public BasePlayer Player;
            public string Tab;
            public DateTime LastAction;
        }

        // The allow-list of tab names. A button can only ever select one of these.
        private readonly List<TabInfo> tabs = new List<TabInfo>
        {
            new TabInfo { Id = "rules", Title = "Rules" },
            new TabInfo { Id = "commands", Title = "Commands" },
            new TabInfo { Id = "info", Title = "Server info" },
            new TabInfo { Id = "admin", Title = "Admin", AdminOnly = true }
        };

        private readonly Dictionary<string, MenuState> menus = new Dictionary<string, MenuState>();

        void Init()
        {
            permission.RegisterPermission(PermUse, this);
            permission.RegisterPermission(PermAdmin, this);
        }

        void Unload()
        {
            foreach (MenuState state in menus.Values)
            {
                if (state.Player != null)
                {
                    CuiHelper.DestroyUi(state.Player, RootName);
                }
            }
            menus.Clear();
        }

        void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            menus.Remove(player.UserIDString);
        }

        [ChatCommand("pmenu")]
        void CmdOpen(BasePlayer player, string command, string[] args)
        {
            if (!Allowed(player, PermUse))
            {
                player.ChatMessage("You do not have permission to use the menu.");
                return;
            }

            MenuState state;
            if (!menus.TryGetValue(player.UserIDString, out state))
            {
                state = new MenuState { Player = player, Tab = tabs[0].Id, LastAction = DateTime.MinValue };
            }

            if (TooFast(state))
            {
                return;
            }

            state.Tab = tabs[0].Id;
            Render(state);
        }

        [ConsoleCommand("playermenu_tab")]
        void CmdTab(ConsoleSystem.Arg arg)
        {
            // 1. Who is calling?
            BasePlayer player = arg.Player();
            if (player == null)
            {
                return;
            }

            // 2. Permission, checked again.
            if (!Allowed(player, PermUse))
            {
                return;
            }

            // 3. Is a menu open for this player?
            MenuState state;
            if (!menus.TryGetValue(player.UserIDString, out state))
            {
                return;
            }

            // 4. Exactly one word.
            string[] words = arg.Args;
            if (words == null || words.Length != 1)
            {
                return;
            }

            // 5. The word must be one of our tab names.
            TabInfo tab = FindTab(words[0]);
            if (tab == null)
            {
                return;
            }

            // 6. The admin tab needs the admin permission, checked here and not only when drawing.
            if (tab.AdminOnly && !Allowed(player, PermAdmin))
            {
                player.ChatMessage("You do not have permission to open that tab.");
                return;
            }

            // 7. Rate limit.
            if (TooFast(state))
            {
                return;
            }

            state.Tab = tab.Id;
            Render(state);
        }

        [ConsoleCommand("playermenu_close")]
        void CmdClose(ConsoleSystem.Arg arg)
        {
            BasePlayer player = arg.Player();
            if (player == null)
            {
                return;
            }

            CuiHelper.DestroyUi(player, RootName);
            menus.Remove(player.UserIDString);
        }

        private bool Allowed(BasePlayer player, string perm)
        {
            return permission.UserHasPermission(player.UserIDString, perm);
        }

        private bool TooFast(MenuState state)
        {
            DateTime now = DateTime.UtcNow;
            if ((now - state.LastAction).TotalSeconds < MinSecondsBetweenActions)
            {
                return true;
            }
            state.LastAction = now;
            return false;
        }

        private TabInfo FindTab(string id)
        {
            foreach (TabInfo tab in tabs)
            {
                if (string.Equals(tab.Id, id, StringComparison.Ordinal))
                {
                    return tab;
                }
            }
            return null;
        }

        // The content of every tab comes from the server, never from the client.
        private List<string> GetLines(string tabId)
        {
            List<string> lines = new List<string>();
            if (tabId == "rules")
            {
                lines.Add("1. Be respectful to other players.");
                lines.Add("2. No spamming in chat.");
                lines.Add("3. Ask an admin if you are unsure.");
            }
            else if (tabId == "commands")
            {
                lines.Add("/pmenu - open this menu");
                lines.Add("Ask an admin for other commands.");
            }
            else if (tabId == "info")
            {
                lines.Add("Players online: " + BasePlayer.activePlayerList.Count);
                lines.Add("Menus open: " + menus.Count);
            }
            else if (tabId == "admin")
            {
                lines.Add("Administrators only.");
                lines.Add("Open menus: " + menus.Count);
            }
            return lines;
        }

        private static string I(int value)
        {
            return value.ToString(CultureInfo.InvariantCulture);
        }

        private static CuiTextComponent Text(string text, int size, TextAnchor align)
        {
            return new CuiTextComponent { Text = text, FontSize = size, Align = align, Color = "1 1 1 1" };
        }

        // Draws the whole menu for the tab held in the state, replacing any menu already open.
        private void Render(MenuState state)
        {
            BasePlayer player = state.Player;
            bool isAdmin = Allowed(player, PermAdmin);

            CuiHelper.DestroyUi(player, RootName);

            CuiElementContainer container = new CuiElementContainer();

            // Root: fixed 700 x 440 box in the centre; the cursor is enabled for as long as it exists.
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0.1 0.1 0.13 0.96" },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0.5 0.5",
                    AnchorMax = "0.5 0.5",
                    OffsetMin = "-350 -220",
                    OffsetMax = "350 220"
                },
                CursorEnabled = true
            }, "Overlay", RootName);

            // Title bar, 44 pixels tall, pinned to the top.
            string barName = RootName + "_Bar";
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0.18 0.18 0.25 1" },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0 1",
                    AnchorMax = "1 1",
                    OffsetMin = "0 -44",
                    OffsetMax = "0 0"
                }
            }, RootName, barName);

            container.Add(new CuiLabel
            {
                Text = Text("Player menu", 20, TextAnchor.MiddleLeft),
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0 0",
                    AnchorMax = "1 1",
                    OffsetMin = "14 0",
                    OffsetMax = "-100 0"
                }
            }, barName);

            container.Add(new CuiButton
            {
                Button = new CuiButtonComponent
                {
                    Command = "playermenu_close",
                    Color = "0.6 0.15 0.15 1"
                },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "1 0",
                    AnchorMax = "1 1",
                    OffsetMin = "-90 7",
                    OffsetMax = "-8 -7"
                },
                Text = Text("Close", 14, TextAnchor.MiddleCenter)
            }, barName);

            // Tab column: buttons stacked from the top in 42-pixel steps. Admin-only tabs are drawn only for admins.
            string tabsName = RootName + "_Tabs";
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0 0 0 0" },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0 0",
                    AnchorMax = "0 1",
                    OffsetMin = "10 10",
                    OffsetMax = "170 -54"
                }
            }, RootName, tabsName);

            int slot = 0;
            foreach (TabInfo tab in tabs)
            {
                if (tab.AdminOnly && !isAdmin)
                {
                    continue;
                }

                bool selected = string.Equals(tab.Id, state.Tab, StringComparison.Ordinal);
                container.Add(new CuiButton
                {
                    Button = new CuiButtonComponent
                    {
                        Command = "playermenu_tab " + tab.Id,
                        Color = selected ? "0.25 0.45 0.7 1" : "0.22 0.22 0.28 1"
                    },
                    RectTransform = new CuiRectTransformComponent
                    {
                        AnchorMin = "0 1",
                        AnchorMax = "1 1",
                        OffsetMin = "0 " + I(-(slot + 1) * 42 + 4),
                        OffsetMax = "0 " + I(-slot * 42)
                    },
                    Text = Text(tab.Title, 15, TextAnchor.MiddleCenter)
                }, tabsName);
                slot++;
            }

            // Content area: fills the rest, one label per line, each 30 pixels tall.
            string contentName = RootName + "_Content";
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0.14 0.14 0.18 1" },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0 0",
                    AnchorMax = "1 1",
                    OffsetMin = "180 10",
                    OffsetMax = "-10 -54"
                }
            }, RootName, contentName);

            List<string> lines = GetLines(state.Tab);
            for (int i = 0; i < lines.Count && i < MaxLines; i++)
            {
                container.Add(new CuiLabel
                {
                    Text = Text(lines[i], 16, TextAnchor.MiddleLeft),
                    RectTransform = new CuiRectTransformComponent
                    {
                        AnchorMin = "0 1",
                        AnchorMax = "1 1",
                        OffsetMin = "14 " + I(-(i + 1) * 30 - 8),
                        OffsetMax = "-14 " + I(-i * 30 - 8)
                    }
                }, contentName);
            }

            if (CuiHelper.AddUi(player, container))
            {
                menus[player.UserIDString] = state;
            }
            else
            {
                menus.Remove(player.UserIDString);
            }
        }
    }
}
