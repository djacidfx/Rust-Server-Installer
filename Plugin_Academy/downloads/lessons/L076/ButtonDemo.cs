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
    [Info("ButtonDemo", "WildCat Studio", "1.0.0")]
    [Description("Three buttons, each with a safe server-side callback")]
    public class ButtonDemo : RustPlugin
    {
        private const string PermUse = "buttondemo.use";
        private const string PanelName = "ButtonDemo_Root";
        private const double MinSecondsBetweenClaims = 5.0;

        private class Pack
        {
            public string Label;
            public string Shortname;
            public int Amount;
        }

        // The server owns this table. The client can only ask for a position in it.
        private readonly List<Pack> packs = new List<Pack>
        {
            new Pack { Label = "Wood x100", Shortname = "wood", Amount = 100 },
            new Pack { Label = "Stone x100", Shortname = "stone", Amount = 100 },
            new Pack { Label = "Cloth x50", Shortname = "cloth", Amount = 50 }
        };

        private readonly HashSet<string> openFor = new HashSet<string>();
        private readonly Dictionary<string, DateTime> lastClaim = new Dictionary<string, DateTime>();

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
            lastClaim.Clear();
        }

        void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            openFor.Remove(player.UserIDString);
            lastClaim.Remove(player.UserIDString);
        }

        [ChatCommand("buttondemo")]
        void CmdOpen(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }
            ShowPanel(player);
        }

        [ConsoleCommand("buttondemo_close")]
        void CmdClose(ConsoleSystem.Arg arg)
        {
            BasePlayer player = arg.Player();
            if (player == null)
            {
                return;
            }
            openFor.Remove(player.UserIDString);
        }

        [ConsoleCommand("buttondemo_claim")]
        void CmdClaim(ConsoleSystem.Arg arg)
        {
            // 1. Who is calling?
            BasePlayer player = arg.Player();
            if (player == null)
            {
                return;
            }

            // 2. Are they allowed? Checked again, even though the button was only shown to permitted players.
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use this.");
                return;
            }

            // 3. Is the request well formed? Exactly one word.
            string[] words = arg.Args;
            if (words == null || words.Length != 1)
            {
                return;
            }

            // 4. Is the value acceptable? A plain whole number that points into our own table.
            int index;
            if (!int.TryParse(words[0], NumberStyles.None, CultureInfo.InvariantCulture, out index))
            {
                return;
            }
            if (index < 0 || index >= packs.Count)
            {
                return;
            }

            // 5. Does it make sense now? The player must have opened the panel through the chat command.
            if (!openFor.Contains(player.UserIDString))
            {
                return;
            }

            // 6. Is it too often?
            DateTime now = DateTime.UtcNow;
            DateTime last;
            if (lastClaim.TryGetValue(player.UserIDString, out last)
                && (now - last).TotalSeconds < MinSecondsBetweenClaims)
            {
                player.ChatMessage("Please wait a few seconds before claiming again.");
                return;
            }
            lastClaim[player.UserIDString] = now;

            // 7. Do the thing, using data from our table, never data from the command.
            Pack pack = packs[index];
            var item = ItemManager.CreateByName(pack.Shortname, pack.Amount);
            if (item == null)
            {
                PrintWarning("Could not create item '" + pack.Shortname + "'. Check the short name.");
                return;
            }

            player.GiveItem(item);
            player.ChatMessage("You received " + pack.Label + ".");
        }

        private static string Fmt(float value)
        {
            return value.ToString("0.###", CultureInfo.InvariantCulture);
        }

        private void ShowPanel(BasePlayer player)
        {
            CuiHelper.DestroyUi(player, PanelName);

            CuiElementContainer container = new CuiElementContainer();

            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0.1 0.1 0.12 0.92" },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0.35 0.3", AnchorMax = "0.65 0.7" },
                CursorEnabled = true
            }, "Overlay", PanelName);

            for (int i = 0; i < packs.Count; i++)
            {
                float top = 0.9f - i * 0.2f;
                container.Add(new CuiButton
                {
                    Button = new CuiButtonComponent
                    {
                        Command = "buttondemo_claim " + i,
                        Color = "0.2 0.4 0.2 1"
                    },
                    RectTransform = new CuiRectTransformComponent
                    {
                        AnchorMin = "0.1 " + Fmt(top - 0.15f),
                        AnchorMax = "0.9 " + Fmt(top)
                    },
                    Text = new CuiTextComponent
                    {
                        Text = packs[i].Label,
                        FontSize = 16,
                        Align = TextAnchor.MiddleCenter,
                        Color = "1 1 1 1"
                    }
                }, PanelName);
            }

            container.Add(new CuiButton
            {
                Button = new CuiButtonComponent
                {
                    Command = "buttondemo_close",
                    Close = PanelName,
                    Color = "0.6 0.15 0.15 1"
                },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0.3 0.03", AnchorMax = "0.7 0.15" },
                Text = new CuiTextComponent
                {
                    Text = "Close",
                    FontSize = 14,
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
