// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
namespace Oxide.Plugins
{
    [Info("StackMath", "WildCat Studio", "1.0.0")]
    [Description("Teaches methods with a stack calculator for item amounts.")]
    public class StackMath : RustPlugin
    {
        private const string UsePermission = "stackmath.use";
        private const int DefaultStackSize = 1000;
        private const int MaxAmount = 1000000;

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        [ChatCommand("stacks")]
        private void StacksCommand(BasePlayer player, string command, string[] args)
        {
            if (!HasUse(player))
            {
                return;
            }

            if (args.Length == 0)
            {
                Reply(player, "Usage: /stacks <amount> [stack size]");
                return;
            }

            int amount;
            if (!TryReadNumber(args[0], MaxAmount, out amount))
            {
                Reply(player, $"Amount must be a whole number from 1 to {MaxAmount}.");
                return;
            }

            int stackSize = DefaultStackSize;
            if (args.Length > 1 && !TryReadNumber(args[1], MaxAmount, out stackSize))
            {
                Reply(player, $"Stack size must be a whole number from 1 to {MaxAmount}.");
                return;
            }

            Reply(player, Describe(amount, stackSize));
        }

        // Returns true when the player may use the plugin. Tells them when not.
        private bool HasUse(BasePlayer player)
        {
            if (permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                return true;
            }

            Reply(player, "You do not have permission to use this command.");
            return false;
        }

        // void: does something, returns nothing.
        private void Reply(BasePlayer player, string message)
        {
            player.ChatMessage(message);
        }

        // Returns true and fills 'value' when the text is a whole number from 1 to max.
        private bool TryReadNumber(string text, int max, out int value)
        {
            if (!int.TryParse(text, out value))
            {
                value = 0;
                return false;
            }

            if (value < 1 || value > max)
            {
                value = 0;
                return false;
            }

            return true;
        }

        // Rounds up: 2500 items in stacks of 1000 need 3 stacks.
        private int StackCount(int amount, int stackSize)
        {
            return (amount + stackSize - 1) / stackSize;
        }

        // 'stackSize' is validated by the caller, so it is never zero here.
        private string Describe(int amount, int stackSize = DefaultStackSize)
        {
            int full = amount / stackSize;
            int rest = amount % stackSize;
            int total = StackCount(amount, stackSize);
            return $"{amount} items in stacks of {stackSize}: {full} full stack(s), {rest} left over, {total} slot(s) needed.";
        }
    }
}
