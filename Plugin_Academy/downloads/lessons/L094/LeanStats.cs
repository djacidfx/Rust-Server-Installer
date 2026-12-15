// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using System.Diagnostics;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("LeanStats", "WildCat Studio", "1.0.0")]
    [Description("Teaching example: a cheap hot hook, bounded memory and a clean Unload")]
    public class LeanStats : RustPlugin
    {
        private const float FlushSeconds = 60f;
        private const double WarnMilliseconds = 5.0;

        private readonly Dictionary<ulong, int> hitsTaken = new Dictionary<ulong, int>();
        private Timer flushTimer;

        private void Loaded()
        {
            flushTimer = timer.Every(FlushSeconds, Flush);
        }

        private void Unload()
        {
            timer.Destroy(ref flushTimer);
            hitsTaken.Clear();
        }

        // HOT: called for every hit on anything. Keep it tiny.
        private object OnEntityTakeDamage(BaseCombatEntity entity, HitInfo info)
        {
            BasePlayer victim = entity as BasePlayer;
            if (victim == null)
            {
                return null;            // most hits are not on players: leave at once
            }

            ulong id = victim.userID;
            int count;
            hitsTaken.TryGetValue(id, out count);
            hitsTaken[id] = count + 1;
            return null;                // null means "no opinion": never block the damage
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null)
            {
                hitsTaken.Remove(player.userID);
            }
        }

        private void Flush()
        {
            if (hitsTaken.Count == 0)
            {
                return;
            }

            Stopwatch watch = Stopwatch.StartNew();
            int totalHits = 0;
            int players = 0;
            foreach (KeyValuePair<ulong, int> pair in hitsTaken)
            {
                totalHits += pair.Value;
                players++;
            }
            hitsTaken.Clear();
            watch.Stop();

            Puts($"LeanStats: {totalHits} hit(s) on {players} player(s) in the last {FlushSeconds} seconds.");
            if (watch.Elapsed.TotalMilliseconds > WarnMilliseconds)
            {
                PrintWarning($"The report took {watch.Elapsed.TotalMilliseconds:F1} ms.");
            }
        }
    }
}
