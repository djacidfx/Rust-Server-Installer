// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Collections.Generic;
using System.Text;

namespace Oxide.Plugins
{
    [Info("Damage Log", "YourName", "1.0.0")]
    [Description("Logs player-versus-player damage as throttled summaries. It never changes or cancels damage.")]
    public class DamageLog : RustPlugin
    {
        private const float LogIntervalSeconds = 5f;
        private const int MaxTrackedVictims = 500;

        private class Pending
        {
            public float Total;
            public int Hits;
            public float LastLogged;
        }

        private readonly Dictionary<ulong, Pending> pending = new Dictionary<ulong, Pending>();

        private object OnEntityTakeDamage(BaseCombatEntity entity, HitInfo hitInfo)
        {
            if (hitInfo == null)
            {
                return null;
            }

            BasePlayer victim = entity as BasePlayer;
            if (victim == null)
            {
                return null;
            }

            BasePlayer attacker = hitInfo.InitiatorPlayer;
            if (attacker == null || attacker == victim)
            {
                return null;
            }

            float now = UnityEngine.Time.realtimeSinceStartup;

            Pending state;
            if (!pending.TryGetValue(victim.userID, out state))
            {
                if (pending.Count >= MaxTrackedVictims)
                {
                    pending.Clear();
                }

                state = new Pending { LastLogged = now - LogIntervalSeconds };
                pending[victim.userID] = state;
            }

            state.Total += hitInfo.damageTypes.Total();
            state.Hits++;

            if (now - state.LastLogged >= LogIntervalSeconds)
            {
                Puts($"{Safe(attacker.displayName)} damaged {Safe(victim.displayName)}: {state.Total:F1} damage in {state.Hits} hit(s).");
                state.Total = 0f;
                state.Hits = 0;
                state.LastLogged = now;
            }

            return null;
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null)
            {
                pending.Remove(player.userID);
            }
        }

        private void Unload()
        {
            pending.Clear();
        }

        // Player names are chosen by players: drop control characters and cap the length.
        private static string Safe(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return string.Empty;
            }

            StringBuilder builder = new StringBuilder();
            foreach (char c in text)
            {
                if (builder.Length >= 32)
                {
                    break;
                }

                if (!char.IsControl(c))
                {
                    builder.Append(c);
                }
            }

            return builder.ToString();
        }
    }
}
