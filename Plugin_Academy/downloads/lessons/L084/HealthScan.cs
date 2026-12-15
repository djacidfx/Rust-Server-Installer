// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("HealthScan", "WildCat Studio", "1.0.0")]
    [Description("Counts low-health players in small batches so a large scan cannot stall the server.")]
    public class HealthScan : RustPlugin
    {
        private const string AdminPermission = "healthscan.admin";
        private const int BatchSize = 5;
        private const float LowHealth = 50f;
        private const int CooldownSeconds = 30;

        private List<BasePlayer> queue;
        private int nextIndex;
        private int lowCount;
        private bool running;
        private bool unloading;
        private string requesterId;
        private DateTime lastStart = DateTime.MinValue;

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
        }

        private void Unload()
        {
            unloading = true;
            running = false;
            queue = null;
        }

        [ChatCommand("healthscan")]
        private void CmdHealthScan(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (running)
            {
                player.ChatMessage("A scan is already running.");
                return;
            }

            double waited = (DateTime.UtcNow - lastStart).TotalSeconds;
            if (waited < CooldownSeconds)
            {
                player.ChatMessage("Please wait " + (CooldownSeconds - (int)waited) + " more seconds.");
                return;
            }

            // Take a snapshot of who is online right now.
            queue = new List<BasePlayer>();
            foreach (BasePlayer online in BasePlayer.activePlayerList)
            {
                queue.Add(online);
            }

            nextIndex = 0;
            lowCount = 0;
            running = true;
            requesterId = player.UserIDString;
            lastStart = DateTime.UtcNow;

            player.ChatMessage("Scanning " + queue.Count + " players in batches of " + BatchSize + "...");
            NextFrame(ProcessBatch);
        }

        private void ProcessBatch()
        {
            if (unloading || !running || queue == null)
            {
                return;
            }

            int end = nextIndex + BatchSize;
            if (end > queue.Count)
            {
                end = queue.Count;
            }

            while (nextIndex < end)
            {
                BasePlayer candidate = queue[nextIndex];
                nextIndex++;

                // The player may have left since the snapshot was taken.
                if (candidate == null || !candidate.IsConnected)
                {
                    continue;
                }

                if (candidate.health < LowHealth)
                {
                    lowCount++;
                }
            }

            if (nextIndex < queue.Count)
            {
                NextFrame(ProcessBatch);
                return;
            }

            Finish();
        }

        private void Finish()
        {
            string summary = "Scan finished: " + lowCount + " of " + queue.Count + " players are below " + LowHealth + " health.";
            Puts(summary);

            foreach (BasePlayer online in BasePlayer.activePlayerList)
            {
                if (online.UserIDString == requesterId)
                {
                    online.ChatMessage(summary);
                    break;
                }
            }

            queue = null;
            running = false;
        }
    }
}
