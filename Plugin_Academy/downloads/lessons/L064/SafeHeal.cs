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
    [Info("Safe Heal", "WildCat Studio", "1.0.0")]
    [Description("A bounded, cooldown-protected /heal command that teaches safe health changes.")]
    public class SafeHeal : RustPlugin
    {
        private const string PermUse = "safeheal.use";

        private Settings settings = new Settings();
        private readonly Dictionary<ulong, DateTime> lastUse = new Dictionary<ulong, DateTime>();

        private class Settings
        {
            public float MaxHealPerUse = 25f;
            public int CooldownSeconds = 60;
            public bool AllowWhenAlreadyFull = false;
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
            permission.RegisterPermission(PermUse, this);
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

            // Clamp every value an administrator could mistype.
            if (settings.MaxHealPerUse < 1f) settings.MaxHealPerUse = 1f;
            if (settings.MaxHealPerUse > 100f) settings.MaxHealPerUse = 100f;
            if (settings.CooldownSeconds < 5) settings.CooldownSeconds = 5;
            if (settings.CooldownSeconds > 3600) settings.CooldownSeconds = 3600;
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            lastUse.Remove(player.userID);
        }

        private void Unload()
        {
            lastUse.Clear();
        }

        [ChatCommand("heal")]
        private void CmdHeal(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use /heal.");
                return;
            }

            if (!player.IsAlive())
            {
                player.ChatMessage("You cannot heal right now.");
                return;
            }

            DateTime last;
            if (lastUse.TryGetValue(player.userID, out last))
            {
                double waited = (DateTime.UtcNow - last).TotalSeconds;
                if (waited < settings.CooldownSeconds)
                {
                    int remaining = (int)Math.Ceiling(settings.CooldownSeconds - waited);
                    player.ChatMessage("Please wait " + remaining + " more second(s).");
                    return;
                }
            }

            float current = player.health;
            float maximum = player.MaxHealth();
            float missing = maximum - current;

            if (missing <= 0f && !settings.AllowWhenAlreadyFull)
            {
                player.ChatMessage("You are already at full health.");
                return;
            }

            // The amount is decided by us, never by the player's input.
            float amount = Math.Min(missing, settings.MaxHealPerUse);
            if (amount <= 0f) amount = 0f;

            // Record the use before changing anything, so an error cannot allow a second free heal.
            lastUse[player.userID] = DateTime.UtcNow;

            player.Heal(amount);
            player.ChatMessage("Healed by " + amount.ToString("0") + ". Health: " + player.health.ToString("0") + " / " + maximum.ToString("0"));
            Puts(player.displayName + " (" + player.UserIDString + ") used /heal for " + amount.ToString("0"));
        }

        [ChatCommand("vitals")]
        private void CmdVitals(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            player.ChatMessage("Health: " + player.health.ToString("0") + " / " + player.MaxHealth().ToString("0"));
        }
    }
}
