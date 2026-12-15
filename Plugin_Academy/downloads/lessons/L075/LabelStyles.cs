// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Collections.Generic;
using System.Globalization;
using System.Text;
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("LabelStyles", "WildCat Studio", "1.0.0")]
    [Description("Shows a panel that demonstrates label sizes, alignment and colors")]
    public class LabelStyles : RustPlugin
    {
        private const string PermUse = "labelstyles.use";
        private const string PanelName = "LabelStyles_Root";
        private const int MaxNoteLength = 40;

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

        [ChatCommand("labelstyles")]
        void CmdLabelStyles(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            string note = "no note";
            if (args.Length > 0)
            {
                note = CleanText(string.Join(" ", args), MaxNoteLength);
            }

            ShowPanel(player, note);
        }

        [ConsoleCommand("labelstyles_close")]
        void CmdClose(ConsoleSystem.Arg arg)
        {
            BasePlayer player = arg.Player();
            if (player == null)
            {
                return;
            }
            openFor.Remove(player.UserIDString);
        }

        // Converts 0-255 color values and a 0-1 alpha into the "r g b a" text the CUI expects.
        private static string Rgba(int red, int green, int blue, float alpha)
        {
            return string.Format(
                CultureInfo.InvariantCulture,
                "{0:0.###} {1:0.###} {2:0.###} {3:0.###}",
                red / 255f, green / 255f, blue / 255f, alpha);
        }

        // Removes control characters and angle brackets, then shortens the text.
        private static string CleanText(string text, int maxLength)
        {
            if (string.IsNullOrEmpty(text))
            {
                return string.Empty;
            }

            StringBuilder builder = new StringBuilder();
            foreach (char c in text)
            {
                if (char.IsControl(c))
                {
                    continue;
                }
                builder.Append(c == '<' || c == '>' ? '?' : c);
                if (builder.Length >= maxLength)
                {
                    break;
                }
            }
            return builder.ToString().Trim();
        }

        private static void AddLabel(CuiElementContainer container, string parent, string text,
            int size, TextAnchor align, string color, string min, string max)
        {
            container.Add(new CuiLabel
            {
                Text = new CuiTextComponent
                {
                    Text = text,
                    FontSize = size,
                    Align = align,
                    Color = color
                },
                RectTransform = new CuiRectTransformComponent { AnchorMin = min, AnchorMax = max }
            }, parent);
        }

        private void ShowPanel(BasePlayer player, string note)
        {
            CuiHelper.DestroyUi(player, PanelName);

            string white = Rgba(255, 255, 255, 1f);
            string grey = Rgba(180, 180, 180, 1f);
            string green = Rgba(80, 200, 80, 1f);
            string yellow = Rgba(230, 200, 60, 1f);
            string red = Rgba(220, 70, 70, 1f);

            CuiElementContainer container = new CuiElementContainer();

            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = Rgba(20, 20, 24, 0.92f) },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0.3 0.25", AnchorMax = "0.7 0.75" },
                CursorEnabled = true
            }, "Overlay", PanelName);

            // Title: large, centered, fades in over a third of a second.
            container.Add(new CuiLabel
            {
                Text = new CuiTextComponent
                {
                    Text = "Label styles",
                    FontSize = 24,
                    Align = TextAnchor.MiddleCenter,
                    Color = white,
                    FadeIn = 0.3f
                },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0.05 0.85", AnchorMax = "0.95 0.97" }
            }, PanelName);

            // Three alignments of the same word in equal-width boxes.
            AddLabel(container, PanelName, "Left", 16, TextAnchor.MiddleLeft, grey, "0.05 0.72", "0.33 0.82");
            AddLabel(container, PanelName, "Center", 16, TextAnchor.MiddleCenter, grey, "0.36 0.72", "0.64 0.82");
            AddLabel(container, PanelName, "Right", 16, TextAnchor.MiddleRight, grey, "0.67 0.72", "0.95 0.82");

            // Health shown in a color that reflects the value.
            float health = player.health;
            string healthColor = health >= 60f ? green : (health >= 30f ? yellow : red);
            AddLabel(container, PanelName, "Health: " + Mathf.RoundToInt(health), 20,
                TextAnchor.MiddleCenter, healthColor, "0.05 0.55", "0.95 0.68");

            // Player-supplied text: the display name and the note are shortened first.
            AddLabel(container, PanelName, "Name: " + CleanText(player.displayName, 24), 14,
                TextAnchor.MiddleLeft, white, "0.05 0.40", "0.95 0.50");
            AddLabel(container, PanelName, "Note: " + note, 14,
                TextAnchor.MiddleLeft, white, "0.05 0.28", "0.95 0.38");

            AddLabel(container, PanelName, "Small print at size 12", 12,
                TextAnchor.LowerCenter, grey, "0.05 0.14", "0.95 0.24");

            container.Add(new CuiButton
            {
                Button = new CuiButtonComponent
                {
                    Command = "labelstyles_close",
                    Close = PanelName,
                    Color = Rgba(150, 40, 40, 1f)
                },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0.38 0.03", AnchorMax = "0.62 0.12" },
                Text = new CuiTextComponent
                {
                    Text = "Close",
                    FontSize = 14,
                    Align = TextAnchor.MiddleCenter,
                    Color = white
                }
            }, PanelName);

            if (CuiHelper.AddUi(player, container))
            {
                openFor.Add(player.UserIDString);
            }
        }
    }
}
