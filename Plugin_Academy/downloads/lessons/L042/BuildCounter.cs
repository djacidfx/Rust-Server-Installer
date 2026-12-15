// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("Build Counter", "WildCat Studio", "1.0.0")]
    [Description("Limits how many structures a player may place and logs placements.")]
    public class BuildCounter : RustPlugin
    {
        // Low on purpose so a tester can reach it quickly. Real servers use a config file.
        private const int MaxPlacements = 3;

        // Steam ID (as a number) -> placements counted since this plugin loaded.
        private readonly Dictionary<ulong, int> placed = new Dictionary<ulong, int>();

        // Before hook: a non-null return cancels the placement.
        private object CanBuild(Planner planner, Construction construction, Construction.Target target)
        {
            if (planner == null)
            {
                return null;
            }

            BasePlayer player = planner.GetOwnerPlayer();
            if (player == null)
            {
                return null;
            }

            int count;
            placed.TryGetValue(player.userID, out count);

            if (count >= MaxPlacements)
            {
                // CanBuild cancels silently, so tell the player why.
                player.ChatMessage($"Build limit reached ({MaxPlacements}). Ask an administrator.");
                return false;
            }

            return null;
        }

        // After hook: the structure already exists.
        private void OnEntityBuilt(Planner planner, UnityEngine.GameObject gameObject)
        {
            if (planner == null || gameObject == null)
            {
                return;
            }

            BasePlayer player = planner.GetOwnerPlayer();
            BaseEntity entity = gameObject.ToBaseEntity();
            if (player == null || entity == null)
            {
                return;
            }

            int count;
            placed.TryGetValue(player.userID, out count);
            placed[player.userID] = count + 1;

            Puts($"{player.displayName} placed {entity.ShortPrefabName} ({count + 1} of {MaxPlacements}).");
        }

        // After hook: reacts when something is destroyed by damage.
        private void OnEntityDeath(BaseCombatEntity entity, HitInfo info)
        {
            if (entity == null || entity.OwnerID == 0UL)
            {
                return;
            }

            int count;
            if (placed.TryGetValue(entity.OwnerID, out count) && count > 0)
            {
                placed[entity.OwnerID] = count - 1;
            }
        }
    }
}
