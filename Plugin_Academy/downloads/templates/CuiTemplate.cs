// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// CuiTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: a small custom user interface (CUI) panel with a title, text and two buttons,
// opened by a command and removed on close, disconnect and unload.
// Framework:    Oxide-style RustPlugin using Oxide.Game.Rust.Cui. Carbon ships the same
//               CuiHelper namespace, but this project has not verified this template on Carbon.
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// Search for "CUSTOMIZE:" to find every place you are expected to change.
//
// SECURITY RULE (Academy guidance): a button runs an ordinary console command. A client can send
// the same command without ever seeing the button, so hiding a button is NOT access control.
// Every button handler below looks up the caller, checks the permission and validates the
// arguments again.

using System;
using System.Collections.Generic;
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("CuiTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: a custom UI panel with safe button handlers.")]
    public class CuiTemplate : RustPlugin
    {
        // The name of the panel. Naming it lets us remove it later. Start with the plugin name so
        // it cannot clash with another plugin's elements.
        private const string PanelName = "CuiTemplate.Panel";

        // Console commands the buttons run. Keep the plugin name as a prefix.
        private const string CloseCommand = "cuitemplate.close";
        private const string ClickCommand = "cuitemplate.click";

        private const string PermUse = "cuitemplate.use";

        // Steam IDs of the players who currently see the panel, so we can remove it for them.
        private readonly HashSet<string> open = new HashSet<string>();

        private int clicks;

        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
        }

        [ChatCommand("cui_demo")]
        private void OpenCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You need the " + PermUse + " permission.");
                return;
            }
            ShowPanel(player);
        }

        private void ShowPanel(BasePlayer player)
        {
            // Destroy first so opening twice never stacks two panels.
            CuiHelper.DestroyUi(player, PanelName);

            CuiElementContainer container = new CuiElementContainer();

            // Background panel. Anchors are fractions of the parent from 0 (left/bottom) to 1 (right/top).
            // They are strings with two numbers. "Overlay" is the top layer in front of most Rust UI.
            container.Add(new CuiPanel
            {
                // CUSTOMIZE: background colour as "red green blue alpha", each 0 to 1.
                Image = { Color = "0.1 0.1 0.12 0.92" },
                RectTransform = { AnchorMin = "0.35 0.35", AnchorMax = "0.65 0.65" },
                CursorEnabled = true // shows the mouse cursor so the player can click buttons
            }, "Overlay", PanelName);

            // Title label, a child of the panel.
            container.Add(new CuiLabel
            {
                // CUSTOMIZE: the title text.
                Text = { Text = "CuiTemplate", FontSize = 20, Align = TextAnchor.MiddleCenter },
                RectTransform = { AnchorMin = "0 0.75", AnchorMax = "1 0.95" }
            }, PanelName);

            container.Add(new CuiLabel
            {
                Text = { Text = "Clicks so far: " + clicks, FontSize = 14, Align = TextAnchor.MiddleCenter },
                RectTransform = { AnchorMin = "0 0.45", AnchorMax = "1 0.7" }
            }, PanelName);

            // Click button: runs "cuitemplate.click 1" as a console command when pressed.
            container.Add(new CuiButton
            {
                Button = { Command = ClickCommand + " 1", Color = "0.2 0.45 0.25 1" },
                RectTransform = { AnchorMin = "0.1 0.08", AnchorMax = "0.45 0.3" },
                Text = { Text = "Click", FontSize = 14, Align = TextAnchor.MiddleCenter }
            }, PanelName);

            // Close button.
            container.Add(new CuiButton
            {
                Button = { Command = CloseCommand, Color = "0.55 0.2 0.2 1" },
                RectTransform = { AnchorMin = "0.55 0.08", AnchorMax = "0.9 0.3" },
                Text = { Text = "Close", FontSize = 14, Align = TextAnchor.MiddleCenter }
            }, PanelName);

            // AddUi returns false when the player is gone. Only remember players who got the panel.
            if (CuiHelper.AddUi(player, container)) open.Add(player.UserIDString);
        }

        // The handlers receive a ConsoleSystem.Arg. arg.Player() gives the caller.
        // UNVERIFIED: arg.Player() and arg.Args come from the game's own assemblies. Confirm in your IDE.
        [ConsoleCommand(CloseCommand)]
        private void CloseHandler(ConsoleSystem.Arg arg)
        {
            BasePlayer player = arg.Player();
            if (player == null) return;
            ClosePanel(player);
        }

        [ConsoleCommand(ClickCommand)]
        private void ClickHandler(ConsoleSystem.Arg arg)
        {
            BasePlayer player = arg.Player();
            if (player == null) return;

            // Re-check permission: this command can be typed by hand.
            if (!permission.UserHasPermission(player.UserIDString, PermUse)) return;

            // Re-check state: only players who were shown the panel may click.
            if (!open.Contains(player.UserIDString)) return;

            // Validate the argument. Never assume it is the "1" our button sends.
            int amount;
            if (arg.Args == null || arg.Args.Length != 1 || !int.TryParse(arg.Args[0], out amount) || amount != 1)
                return;

            clicks += amount;
            ShowPanel(player); // redraw with the new number
        }

        private void ClosePanel(BasePlayer player)
        {
            CuiHelper.DestroyUi(player, PanelName);
            open.Remove(player.UserIDString);
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            open.Remove(player.UserIDString);
        }

        // Leaving panels behind after a reload leaves players with a stuck cursor and a dead UI.
        private void Unload()
        {
            foreach (BasePlayer player in BasePlayer.activePlayerList)
            {
                if (player != null) CuiHelper.DestroyUi(player, PanelName);
            }
            open.Clear();
        }
    }
}
