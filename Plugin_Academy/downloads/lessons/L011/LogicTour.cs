// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
namespace Oxide.Plugins
{
    [Info("Logic Tour", "Your Name", "1.0.0")]
    [Description("Shows if, else, switch, && || ! and a permission check")]
    public class LogicTour : RustPlugin
    {
        private const string UsePermission = "logictour.use";

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        // An if / else if / else chain. No permission needed: it only describes the caller.
        [ChatCommand("condition")]
        private void ConditionCommand(BasePlayer player, string command, string[] args)
        {
            float health = player.health;

            string text;
            if (health < 20f)
            {
                text = "badly hurt";
            }
            else if (health < 60f)
            {
                text = "wounded";
            }
            else
            {
                text = "healthy";
            }

            bool isLow = health < 20f;
            string advice = isLow ? "Heal now." : "No action needed.";

            player.ChatMessage("You are " + text + ". " + advice);
        }

        // A switch, protected by a permission check that denies by default.
        [ChatCommand("mode")]
        private void ModeCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            // && stops at the first false, so args[0] is only read when args is not empty.
            bool hasMode = args.Length > 0 && args[0].Length > 0;
            if (!hasMode)
            {
                player.ChatMessage("Usage: /mode <pvp|pve|creative>");
                return;
            }

            string mode = args[0].ToLowerInvariant();

            switch (mode)
            {
                case "pvp":
                    player.ChatMessage("PvP: players can damage each other.");
                    break;
                case "pve":
                    player.ChatMessage("PvE: only the environment is dangerous.");
                    break;
                case "creative":
                case "build":
                    player.ChatMessage("Creative: build freely.");
                    break;
                default:
                    player.ChatMessage("Unknown mode '" + mode + "'. Use pvp, pve or creative.");
                    break;
            }
        }

        // Combining conditions with && || !
        [ChatCommand("kitcheck")]
        private void KitCheckCommand(BasePlayer player, string command, string[] args)
        {
            bool hasPermission = permission.UserHasPermission(player.UserIDString, UsePermission);
            bool isHurt = player.health < 100f;
            bool isConnected = player.IsConnected;

            bool mayHeal = isConnected && hasPermission && isHurt;
            bool needsHelp = !hasPermission || !isConnected;

            player.ChatMessage("May heal: " + mayHeal + ". Needs help: " + needsHelp + ".");
        }
    }
}
