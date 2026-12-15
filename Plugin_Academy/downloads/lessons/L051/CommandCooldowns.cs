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
    [Info("CommandCooldowns", "WildCat Studio", "1.0.0")]
    [Description("A per-player cooldown for /rescue and a sliding-window rate limit for /support.")]
    public class CommandCooldowns : RustPlugin
    {
        private const string PermRescue = "commandcooldowns.rescue";
        private const string PermSupport = "commandcooldowns.support";
        private const string PermStaff = "commandcooldowns.staff";
        private const string PermBypass = "commandcooldowns.bypass";

        private const double RescueCooldownSeconds = 60;
        private const float RescueHealAmount = 25f;

        private const int SupportMaxCalls = 3;
        private const double SupportWindowSeconds = 300;
        private const int SupportMaxLength = 120;

        private const float PruneIntervalSeconds = 120f;

        private readonly Dictionary<ulong, DateTime> rescueReadyAt = new Dictionary<ulong, DateTime>();
        private readonly Dictionary<ulong, Queue<DateTime>> supportCalls = new Dictionary<ulong, Queue<DateTime>>();

        private Timer pruneTimer;

        private void Init()
        {
            permission.RegisterPermission(PermRescue, this);
            permission.RegisterPermission(PermSupport, this);
            permission.RegisterPermission(PermStaff, this);
            permission.RegisterPermission(PermBypass, this);
        }

        private void OnServerInitialized()
        {
            pruneTimer = timer.Every(PruneIntervalSeconds, PruneExpired);
        }

        private void Unload()
        {
            if (pruneTimer != null)
            {
                pruneTimer.Destroy();
                pruneTimer = null;
            }
            rescueReadyAt.Clear();
            supportCalls.Clear();
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            // Remove only entries that have already expired. An active cooldown must survive
            // a reconnect, otherwise leaving and rejoining would reset it.
            if (player == null)
            {
                return;
            }

            RemoveIfExpired(player.userID, DateTime.UtcNow);
        }

        [ChatCommand("rescue")]
        private void CmdRescue(BasePlayer player, string command, string[] args)
        {
            string id = player.UserIDString;
            if (!permission.UserHasPermission(id, PermRescue))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            bool bypass = permission.UserHasPermission(id, PermBypass);
            DateTime now = DateTime.UtcNow;

            DateTime readyAt;
            if (!bypass && rescueReadyAt.TryGetValue(player.userID, out readyAt) && readyAt > now)
            {
                int wait = (int)Math.Ceiling((readyAt - now).TotalSeconds);
                player.ChatMessage("Rescue is not ready. Try again in " + wait + " seconds.");
                return;
            }

            float healed = Math.Min(player.health + RescueHealAmount, player.MaxHealth());
            player.health = healed;
            player.ChatMessage("You feel better.");

            // Start the cooldown only after the action succeeded.
            rescueReadyAt[player.userID] = now.AddSeconds(RescueCooldownSeconds);
        }

        [ChatCommand("support")]
        private void CmdSupport(BasePlayer player, string command, string[] args)
        {
            string id = player.UserIDString;
            if (!permission.UserHasPermission(id, PermSupport))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (args == null || args.Length == 0)
            {
                player.ChatMessage("Usage: /support <message>");
                return;
            }

            string text = string.Join(" ", args).Replace("<", string.Empty).Trim();
            if (text.Length == 0 || text.Length > SupportMaxLength)
            {
                player.ChatMessage("Your message must be 1 to " + SupportMaxLength + " characters.");
                return;
            }

            bool bypass = permission.UserHasPermission(id, PermBypass);
            if (!bypass && !TakeSupportSlot(player.userID))
            {
                player.ChatMessage("You are sending too many messages. Please wait a few minutes.");
                return;
            }

            int notified = 0;
            foreach (BasePlayer other in BasePlayer.activePlayerList)
            {
                if (permission.UserHasPermission(other.UserIDString, PermStaff))
                {
                    other.ChatMessage("[support] " + id + ": " + text);
                    notified++;
                }
            }

            player.ChatMessage(notified > 0 ? "Staff were notified." : "No staff are online right now.");
            Puts("AUDIT support request from " + id + " (" + text.Length + " characters)");
        }

        private bool TakeSupportSlot(ulong playerId)
        {
            Queue<DateTime> calls;
            if (!supportCalls.TryGetValue(playerId, out calls))
            {
                calls = new Queue<DateTime>();
                supportCalls[playerId] = calls;
            }

            DateTime now = DateTime.UtcNow;
            while (calls.Count > 0 && (now - calls.Peek()).TotalSeconds > SupportWindowSeconds)
            {
                calls.Dequeue();
            }

            if (calls.Count >= SupportMaxCalls)
            {
                return false;
            }

            calls.Enqueue(now);
            return true;
        }

        private void PruneExpired()
        {
            DateTime now = DateTime.UtcNow;
            List<ulong> ids = new List<ulong>(rescueReadyAt.Keys);
            foreach (ulong id in supportCalls.Keys)
            {
                if (!ids.Contains(id))
                {
                    ids.Add(id);
                }
            }

            foreach (ulong id in ids)
            {
                RemoveIfExpired(id, now);
            }
        }

        private void RemoveIfExpired(ulong id, DateTime now)
        {
            DateTime readyAt;
            if (rescueReadyAt.TryGetValue(id, out readyAt) && readyAt <= now)
            {
                rescueReadyAt.Remove(id);
            }

            Queue<DateTime> calls;
            if (supportCalls.TryGetValue(id, out calls))
            {
                while (calls.Count > 0 && (now - calls.Peek()).TotalSeconds > SupportWindowSeconds)
                {
                    calls.Dequeue();
                }
                if (calls.Count == 0)
                {
                    supportCalls.Remove(id);
                }
            }
        }
    }
}
