// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// TimersTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: the three plugin timers (Once, Every, Repeat), a per-player countdown that is
// cancelled correctly, and clean-up in Unload.
// Framework:    Oxide-style RustPlugin. Carbon also loads Oxide-style source plugins,
//               but this project has not verified that.
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// Search for "CUSTOMIZE:" to find every place you are expected to change.
//
// Timer callbacks run on the main server thread, like hooks. Keep them short: a slow callback
// delays the whole server for every player.

using System;
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("TimersTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: Once, Every and Repeat timers with safe clean-up.")]
    public class TimersTemplate : RustPlugin
    {
        // CUSTOMIZE: seconds between the repeating announcements (300 = every five minutes).
        private const float AnnounceIntervalSeconds = 300f;

        // CUSTOMIZE: how many seconds the /countdown command counts down from.
        private const int CountdownFrom = 5;

        // A timer you started and want to stop later must be kept in a field.
        private Timer announceTimer;

        // One countdown per player. Key: Steam ID as text.
        private readonly Dictionary<string, Timer> countdowns = new Dictionary<string, Timer>();

        private void OnServerInitialized()
        {
            // Every(seconds, action): runs again and again until destroyed or the plugin unloads.
            announceTimer = timer.Every(AnnounceIntervalSeconds, Announce);

            // Once(seconds, action): runs one time. We do not need to keep this one,
            // because it ends by itself.
            timer.Once(5f, () => Puts("Startup check finished."));
        }

        private void Announce()
        {
            // CUSTOMIZE: the repeating message.
            PrintToChat("TimersTemplate: this message repeats.");
        }

        [ChatCommand("countdown")]
        private void CountdownCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            // Refuse a second countdown instead of stacking timers.
            Timer existing;
            if (countdowns.TryGetValue(player.UserIDString, out existing) && existing != null && !existing.Destroyed)
            {
                player.ChatMessage("A countdown is already running.");
                return;
            }

            string userId = player.UserIDString;
            int step = CountdownFrom;

            // Repeat(interval, repeats, action): runs a fixed number of times, then stops.
            // The callback must NOT keep the player object. A player can disconnect while the timer
            // is waiting, so look the player up again each time.
            Timer countdown = timer.Repeat(1f, CountdownFrom + 1, () =>
            {
                BasePlayer current = FindById(userId);
                if (current == null)
                {
                    // Player left: stop and forget.
                    StopCountdown(userId);
                    return;
                }

                current.ChatMessage(step > 0 ? step.ToString() : "Go!");
                step--;
                if (step < 0) StopCountdown(userId);
            });
            countdowns[userId] = countdown;
        }

        private void StopCountdown(string userId)
        {
            Timer t;
            if (!countdowns.TryGetValue(userId, out t)) return;
            if (t != null && !t.Destroyed) t.Destroy();
            countdowns.Remove(userId);
        }

        // A player who leaves should not leave a timer behind.
        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            StopCountdown(player.UserIDString);
        }

        // Look a player up by Steam ID text. Returns null when they are offline.
        private BasePlayer FindById(string userId)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate != null && candidate.UserIDString == userId) return candidate;
            }
            return null;
        }

        // Oxide destroys timers created through the plugin's timer field when the plugin unloads
        // (per the Oxide source), but destroying your own is explicit, and Carbon behaviour on
        // unload is not verified. Do it anyway.
        private void Unload()
        {
            if (announceTimer != null && !announceTimer.Destroyed) announceTimer.Destroy();
            announceTimer = null;

            foreach (Timer t in countdowns.Values)
            {
                if (t != null && !t.Destroyed) t.Destroy();
            }
            countdowns.Clear();
        }
    }
}
