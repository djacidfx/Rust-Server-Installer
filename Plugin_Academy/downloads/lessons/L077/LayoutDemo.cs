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
    [Info("LayoutDemo", "WildCat Studio", "1.0.0")]
    [Description("Shows a header, footer and a grid of cards to demonstrate anchors and offsets")]
    public class LayoutDemo : RustPlugin
    {
        private const string PermUse = "layoutdemo.use";
        private const string PanelName = "LayoutDemo_Root";
        private const int Columns = 3;
        private const int MinCards = 1;
        private const int MaxCards = 12;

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

        [ChatCommand("layoutdemo")]
        void CmdLayout(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            int cards = 6;
            if (args.Length > 0)
            {
                int parsed;
                if (!int.TryParse(args[0], NumberStyles.None, CultureInfo.InvariantCulture, out parsed))
                {
                    player.ChatMessage("Usage: /layoutdemo [number of cards 1-12] [unscaled]");
                    return;
                }
                cards = parsed;
            }

            // The player's number is clamped: the loop below can never run more than MaxCards times.
            cards = Mathf.Clamp(cards, MinCards, MaxCards);

            // The player's word only selects between two layer names that the plugin chose.
            string layer = "Overlay";
            if (args.Length > 1 && string.Equals(args[1], "unscaled", StringComparison.OrdinalIgnoreCase))
            {
                layer = "OverlayNonScaled";
            }

            ShowPanel(player, cards, layer);
        }

        [ConsoleCommand("layoutdemo_close")]
        void CmdClose(ConsoleSystem.Arg arg)
        {
            BasePlayer player = arg.Player();
            if (player == null)
            {
                return;
            }
            openFor.Remove(player.UserIDString);
        }

        private static string F(float value)
        {
            return value.ToString("0.###", CultureInfo.InvariantCulture);
        }

        private static CuiRectTransformComponent Rect(string anchorMin, string anchorMax,
            string offsetMin = "0 0", string offsetMax = "0 0")
        {
            return new CuiRectTransformComponent
            {
                AnchorMin = anchorMin,
                AnchorMax = anchorMax,
                OffsetMin = offsetMin,
                OffsetMax = offsetMax
            };
        }

        private static CuiTextComponent Text(string text, int size, TextAnchor align)
        {
            return new CuiTextComponent { Text = text, FontSize = size, Align = align, Color = "1 1 1 1" };
        }

        private void ShowPanel(BasePlayer player, int cards, string layer)
        {
            CuiHelper.DestroyUi(player, PanelName);
            string bodyName = PanelName + "_Body";
            string headerName = PanelName + "_Header";

            CuiElementContainer container = new CuiElementContainer();

            // Root: a fixed 600 x 400 box in the middle. Both anchors are the same point.
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0.12 0.12 0.15 0.95" },
                RectTransform = Rect("0.5 0.5", "0.5 0.5", "-300 -200", "300 200"),
                CursorEnabled = true
            }, layer, PanelName);

            // Header: full width, 40 pixels tall, pinned to the top edge.
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0.2 0.2 0.28 1" },
                RectTransform = Rect("0 1", "1 1", "0 -40", "0 0")
            }, PanelName, headerName);

            container.Add(new CuiLabel
            {
                Text = Text("Layout demo", 18, TextAnchor.MiddleLeft),
                RectTransform = Rect("0 0", "1 1", "12 0", "-90 0")
            }, headerName);

            // Close button: pinned to the right edge of the header, 74 x 28 pixels.
            container.Add(new CuiButton
            {
                Button = new CuiButtonComponent
                {
                    Command = "layoutdemo_close",
                    Close = PanelName,
                    Color = "0.6 0.15 0.15 1"
                },
                RectTransform = Rect("1 0", "1 1", "-80 6", "-6 -6"),
                Text = Text("Close", 14, TextAnchor.MiddleCenter)
            }, headerName);

            // Footer: full width, 36 pixels tall, pinned to the bottom edge.
            container.Add(new CuiLabel
            {
                Text = Text("Footer: pinned to the bottom, 36 pixels tall", 12, TextAnchor.MiddleLeft),
                RectTransform = Rect("0 0", "1 0", "10 0", "-10 36")
            }, PanelName);

            // Body: stretches with the root, with margins of 10 left and right, 44 bottom and 50 top.
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0 0 0 0" },
                RectTransform = Rect("0 0", "1 1", "10 44", "-10 -50")
            }, PanelName, bodyName);

            // Grid of cards inside the body. Fractions place each cell, offsets leave a gap.
            int rows = (cards + Columns - 1) / Columns;
            for (int i = 0; i < cards; i++)
            {
                int column = i % Columns;
                int row = i / Columns;

                float xMin = (float)column / Columns;
                float xMax = (float)(column + 1) / Columns;
                float yMax = 1f - (float)row / rows;
                float yMin = 1f - (float)(row + 1) / rows;

                string cardName = PanelName + "_Card" + i;

                container.Add(new CuiPanel
                {
                    Image = new CuiImageComponent { Color = "0.25 0.3 0.4 1" },
                    RectTransform = Rect(F(xMin) + " " + F(yMin), F(xMax) + " " + F(yMax), "4 4", "-4 -4")
                }, bodyName, cardName);

                container.Add(new CuiLabel
                {
                    Text = Text("Card " + (i + 1), 14, TextAnchor.MiddleCenter),
                    RectTransform = Rect("0 0", "1 1")
                }, cardName);
            }

            if (CuiHelper.AddUi(player, container))
            {
                openFor.Add(player.UserIDString);
            }
        }
    }
}
