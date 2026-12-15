// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("EventCountdown", "WildCat Studio", "1.0.0")]
    [Description("Admin countdowns, personal reminders and a periodic status line, all with clean timer handling.")]
    public class EventCountdown : RustPlugin
    {
        private const string AdminPermission = "eventcountdown.admin";
        private const int MinSeconds = 5;
        private const int MaxCountdownSeconds = 600;
        private const int MaxReminderSeconds = 300;

        private Timer countdownTimer;
        private Timer statusTimer;
        private int secondsLeft;

        // One reminder per player, keyed by the player's ID text, never by the player object.
        private readonly Dictionary<string, Timer> reminders = new Dictionary<string, Timer>();

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
        }

        private void OnServerInitialized()
        {
            statusTimer = timer.Every(600f, LogStatus);
        }

        private void Unload()
        {
            DestroyTimer(ref countdownTimer);
            DestroyTimer(ref statusTimer);

            foreach (Timer reminder in reminders.Values)
            {
                if (reminder != null)
                {
                    reminder.Destroy();
                }
            }

            reminders.Clear();
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            CancelReminder(player.UserIDString);
        }

        [ChatCommand("countdown")]
        private void CmdCountdown(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            int seconds;
            if (args.Length != 1 || !int.TryParse(args[0], out seconds) || seconds < MinSeconds || seconds > MaxCountdownSeconds)
            {
                player.ChatMessage("Usage: /countdown <" + MinSeconds + "-" + MaxCountdownSeconds + " seconds>");
                return;
            }

            if (countdownTimer != null)
            {
                player.ChatMessage("A countdown is already running. Use /cancelcountdown first.");
                return;
            }

            secondsLeft = seconds;
            Announce("Event starts in " + secondsLeft + " seconds.");
            countdownTimer = timer.Repeat(1f, seconds, CountdownTick);
        }

        [ChatCommand("cancelcountdown")]
        private void CmdCancelCountdown(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (countdownTimer == null)
            {
                player.ChatMessage("No countdown is running.");
                return;
            }

            DestroyTimer(ref countdownTimer);
            Announce("The countdown was cancelled.");
        }

        [ChatCommand("remindme")]
        private void CmdRemindMe(BasePlayer player, string command, string[] args)
        {
            int seconds;
            if (args.Length != 1 || !int.TryParse(args[0], out seconds) || seconds < MinSeconds || seconds > MaxReminderSeconds)
            {
                player.ChatMessage("Usage: /remindme <" + MinSeconds + "-" + MaxReminderSeconds + " seconds>");
                return;
            }

            string userId = player.UserIDString;
            if (reminders.ContainsKey(userId))
            {
                player.ChatMessage("You already have a reminder. Wait for it or leave and rejoin to clear it.");
                return;
            }

            // The lambda captures only the ID text, not the player object.
            reminders[userId] = timer.Once(seconds, () =>
            {
                reminders.Remove(userId);
                BasePlayer target = FindOnlinePlayer(userId);
                if (target != null)
                {
                    target.ChatMessage("Reminder: your " + seconds + " seconds are up.");
                }
            });

            player.ChatMessage("Reminder set for " + seconds + " seconds.");
        }

        private void CountdownTick()
        {
            secondsLeft--;

            if (secondsLeft <= 0)
            {
                Announce("The event starts now!");
                countdownTimer = null;
                return;
            }

            if (secondsLeft <= 5 || secondsLeft % 10 == 0)
            {
                Announce("Event starts in " + secondsLeft + " seconds.");
            }
        }

        private void LogStatus()
        {
            Puts("Status: countdown running = " + (countdownTimer != null) + ", pending reminders = " + reminders.Count + ".");
        }

        private void CancelReminder(string userId)
        {
            Timer reminder;
            if (reminders.TryGetValue(userId, out reminder))
            {
                if (reminder != null)
                {
                    reminder.Destroy();
                }

                reminders.Remove(userId);
            }
        }

        private void DestroyTimer(ref Timer handle)
        {
            if (handle != null)
            {
                handle.Destroy();
                handle = null;
            }
        }

        private void Announce(string message)
        {
            foreach (BasePlayer online in BasePlayer.activePlayerList)
            {
                online.ChatMessage(message);
            }
        }

        private BasePlayer FindOnlinePlayer(string userId)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate.UserIDString == userId)
                {
                    return candidate;
                }
            }

            return null;
        }
    }
}
