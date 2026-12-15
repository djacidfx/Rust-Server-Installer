// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("LiveStatus", "WildCat Studio", "1.0.0")]
    [Description("A small status box that updates every few seconds and cleans up after itself")]
    public class LiveStatus : RustPlugin
    {
        private const string PermUse = "livestatus.use";
        private const string FrameName = "LiveStatus_Frame";
        private const string ValueName = "LiveStatus_Value";
        private const float UpdateSeconds = 2f;
        private const double MinSecondsBetweenToggles = 1.0;

        private class Viewer
        {
            public BasePlayer Player;
            public string LastText;
        }

        // Every player who currently has the box on screen.
        private readonly Dictionary<string, Viewer> viewers = new Dictionary<string, Viewer>();
        private readonly Dictionary<string, DateTime> lastToggle = new Dictionary<string, DateTime>();
        private Timer updateTimer;

        void Init()
        {
            permission.RegisterPermission(PermUse, this);
        }

        void Unload()
        {
            StopTimer();
            foreach (Viewer viewer in viewers.Values)
            {
                if (viewer.Player != null)
                {
                    CuiHelper.DestroyUi(viewer.Player, FrameName);
                }
            }
            viewers.Clear();
            lastToggle.Clear();
        }

        void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            viewers.Remove(player.UserIDString);
            lastToggle.Remove(player.UserIDString);
            if (viewers.Count == 0)
            {
                StopTimer();
            }
        }

        [ChatCommand("livestatus")]
        void CmdToggle(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            DateTime now = DateTime.UtcNow;
            DateTime last;
            if (lastToggle.TryGetValue(player.UserIDString, out last)
                && (now - last).TotalSeconds < MinSecondsBetweenToggles)
            {
                return;
            }
            lastToggle[player.UserIDString] = now;

            if (viewers.ContainsKey(player.UserIDString))
            {
                Hide(player);
            }
            else
            {
                Show(player);
            }
        }

        private void Show(BasePlayer player)
        {
            CuiHelper.DestroyUi(player, FrameName);

            // The frame is built once and never changes.
            CuiElementContainer container = new CuiElementContainer();
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0 0 0 0.6" },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0.01 0.9", AnchorMax = "0.2 0.98" }
            }, "Overlay", FrameName);

            Viewer viewer = new Viewer { Player = player, LastText = string.Empty };
            viewers[player.UserIDString] = viewer;

            if (!CuiHelper.AddUi(player, container))
            {
                viewers.Remove(player.UserIDString);
                return;
            }

            UpdateValue(viewer, BasePlayer.activePlayerList.Count);
            StartTimer();
        }

        private void Hide(BasePlayer player)
        {
            CuiHelper.DestroyUi(player, FrameName);
            viewers.Remove(player.UserIDString);
            if (viewers.Count == 0)
            {
                StopTimer();
            }
        }

        private void StartTimer()
        {
            if (updateTimer == null)
            {
                updateTimer = timer.Every(UpdateSeconds, UpdateAll);
            }
        }

        private void StopTimer()
        {
            if (updateTimer != null)
            {
                updateTimer.Destroy();
                updateTimer = null;
            }
        }

        private void UpdateAll()
        {
            if (viewers.Count == 0)
            {
                StopTimer();
                return;
            }

            int online = BasePlayer.activePlayerList.Count;
            List<string> finished = null;

            foreach (KeyValuePair<string, Viewer> pair in viewers)
            {
                BasePlayer player = pair.Value.Player;

                bool gone = player == null || !player.IsConnected;
                bool allowed = !gone && permission.UserHasPermission(player.UserIDString, PermUse);

                if (!allowed)
                {
                    if (finished == null)
                    {
                        finished = new List<string>();
                    }
                    finished.Add(pair.Key);
                    continue;
                }

                UpdateValue(pair.Value, online);
            }

            // Removing while looping over the dictionary would throw an error, so remove afterwards.
            if (finished != null)
            {
                foreach (string id in finished)
                {
                    Viewer viewer = viewers[id];
                    if (viewer.Player != null && viewer.Player.IsConnected)
                    {
                        CuiHelper.DestroyUi(viewer.Player, FrameName);
                    }
                    viewers.Remove(id);
                }
            }

            if (viewers.Count == 0)
            {
                StopTimer();
            }
        }

        // Replaces only the changing text, and only when the text really changed.
        private void UpdateValue(Viewer viewer, int online)
        {
            string text = "Health " + Mathf.RoundToInt(viewer.Player.health) + "   Online " + online;
            if (text == viewer.LastText)
            {
                return;
            }
            viewer.LastText = text;

            CuiHelper.DestroyUi(viewer.Player, ValueName);

            CuiElementContainer container = new CuiElementContainer();
            container.Add(new CuiLabel
            {
                Text = new CuiTextComponent
                {
                    Text = text,
                    FontSize = 14,
                    Align = TextAnchor.MiddleCenter,
                    Color = "1 1 1 1"
                },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0 0", AnchorMax = "1 1" }
            }, FrameName, ValueName);

            CuiHelper.AddUi(viewer.Player, container);
        }
    }
}
