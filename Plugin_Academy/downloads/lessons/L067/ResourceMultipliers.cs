// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;

namespace Oxide.Plugins
{
    [Info("Resource Multipliers", "WildCat Studio", "1.0.0")]
    [Description("Configurable, clamped gather and bonus multipliers with a VIP tier.")]
    public class ResourceMultipliers : RustPlugin
    {
        private const string PermVip = "resourcemultipliers.vip";

        // Hard limits. A configuration file cannot exceed these.
        private const float MinMultiplier = 0.1f;
        private const float MaxMultiplier = 20f;
        private const int AbsoluteMaxPerHit = 5000;

        private Settings settings = new Settings();

        private class Settings
        {
            public float GatherMultiplier = 2f;
            public float BonusMultiplier = 2f;
            public float VipMultiplier = 3f;
            public int MaxAmountPerHit = 1000;
        }

        protected override void LoadDefaultConfig()
        {
            settings = new Settings();
            PrintWarning("Created default configuration.");
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(settings);
        }

        private void Init()
        {
            permission.RegisterPermission(PermVip, this);
        }

        private void Loaded()
        {
            try
            {
                settings = Config.ReadObject<Settings>();
            }
            catch (Exception ex)
            {
                PrintWarning("Configuration could not be read, using defaults: " + ex.GetType().Name);
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                settings = new Settings();
            }

            if (settings == null) settings = new Settings();

            settings.GatherMultiplier = Clamp(settings.GatherMultiplier, "GatherMultiplier");
            settings.BonusMultiplier = Clamp(settings.BonusMultiplier, "BonusMultiplier");
            settings.VipMultiplier = Clamp(settings.VipMultiplier, "VipMultiplier");

            if (settings.MaxAmountPerHit < 1 || settings.MaxAmountPerHit > AbsoluteMaxPerHit)
            {
                PrintWarning("MaxAmountPerHit must be between 1 and " + AbsoluteMaxPerHit + ". Using the limit.");
                settings.MaxAmountPerHit = Math.Max(1, Math.Min(settings.MaxAmountPerHit, AbsoluteMaxPerHit));
            }
        }

        private float Clamp(float value, string name)
        {
            if (float.IsNaN(value) || float.IsInfinity(value))
            {
                PrintWarning(name + " is not a valid number. Using 1.");
                return 1f;
            }

            if (value < MinMultiplier || value > MaxMultiplier)
            {
                float fixedValue = Math.Max(MinMultiplier, Math.Min(value, MaxMultiplier));
                PrintWarning(name + " was " + value + " and was changed to " + fixedValue + " (allowed range " + MinMultiplier + " to " + MaxMultiplier + ").");
                return fixedValue;
            }

            return value;
        }

        // Returning null means "no opinion": the game continues with the item we adjusted.
        private object OnDispenserGather(ResourceDispenser dispenser, BasePlayer player, Item item)
        {
            if (item == null || player == null) return null;
            Scale(item, player, settings.GatherMultiplier);
            return null;
        }

        private object OnDispenserBonus(ResourceDispenser dispenser, BasePlayer player, Item item)
        {
            if (item == null || player == null) return null;
            Scale(item, player, settings.BonusMultiplier);
            return null;
        }

        private void Scale(Item item, BasePlayer player, float baseMultiplier)
        {
            float multiplier = baseMultiplier;

            if (settings.VipMultiplier > multiplier
                && permission.UserHasPermission(player.UserIDString, PermVip))
            {
                multiplier = settings.VipMultiplier;
            }

            int original = item.amount;
            if (original < 1) return;

            // Use a 64-bit number for the arithmetic so large values cannot wrap around.
            long scaled = (long)Math.Round((double)original * multiplier);
            if (scaled < 1) scaled = 1;
            if (scaled > settings.MaxAmountPerHit) scaled = settings.MaxAmountPerHit;

            item.amount = (int)scaled;
        }
    }
}
