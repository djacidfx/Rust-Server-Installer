// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Collections.Generic;
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("FirstPanel", "WildCat Studio", "1.0.0")]
    [Description("Shows one small panel with a label and a close button")]
    public class FirstPanel : RustPlugin
    {
        private const string PermUse = "firstpanel.use";
        private const string PanelName = "FirstPanel_Root";

        // Ids of players who currently have the panel open.
        private readonly HashSet<string> openFor = new HashSet<string>();

        void Init()
        {
            permission.RegisterPermission(PermUse, this);
        }

        void Unload()
        {
            foreach (BasePlayer player in BasePlayer.activePlayerList)
            {
                if (openFor.Contains(player.UserIDString))
                {
                    CuiHelper.DestroyUi(player, PanelName);
                }
            }
            openFor.Clear();
        }

        void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            openFor.Remove(player.UserIDString);
        }

        [ChatCommand("firstpanel")]
        void CmdFirstPanel(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            ShowPanel(player);
        }

        [ConsoleCommand("firstpanel_close")]
        void CmdClose(ConsoleSystem.Arg arg)
        {
            BasePlayer player = arg.Player();
            if (player == null)
            {
                return;
            }

            // The button's Close setting already removed the panel on the client.
            // This only updates the server's own record.
            openFor.Remove(player.UserIDString);
        }

        private void ShowPanel(BasePlayer player)
        {
            // Never add a second copy under the same name.
            CuiHelper.DestroyUi(player, PanelName);

            CuiElementContainer container = new CuiElementContainer();

            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0.1 0.1 0.1 0.9" },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0.3 0.3",
                    AnchorMax = "0.7 0.7"
                },
                CursorEnabled = true
            }, "Overlay", PanelName);

            container.Add(new CuiLabel
            {
                Text = new CuiTextComponent
                {
                    Text = "Hello, " + player.displayName + "!",
                    FontSize = 22,
                    Align = TextAnchor.MiddleCenter,
                    Color = "1 1 1 1"
                },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0.05 0.45",
                    AnchorMax = "0.95 0.9"
                }
            }, PanelName);

            container.Add(new CuiButton
            {
                Button = new CuiButtonComponent
                {
                    Command = "firstpanel_close",
                    Close = PanelName,
                    Color = "0.6 0.15 0.15 1"
                },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0.35 0.08",
                    AnchorMax = "0.65 0.28"
                },
                Text = new CuiTextComponent
                {
                    Text = "Close",
                    FontSize = 16,
                    Align = TextAnchor.MiddleCenter,
                    Color = "1 1 1 1"
                }
            }, PanelName);

            if (CuiHelper.AddUi(player, container))
            {
                openFor.Add(player.UserIDString);
            }
        }
    }
}
