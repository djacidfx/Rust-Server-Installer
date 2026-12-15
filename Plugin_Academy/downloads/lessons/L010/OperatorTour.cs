// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;

namespace Oxide.Plugins
{
    [Info("Operator Tour", "Your Name", "1.0.0")]
    [Description("Shows arithmetic and comparison operators")]
    public class OperatorTour : RustPlugin
    {
        private const int MaxItems = 100000;
        private const int MaxStackSize = 1000000;

        private int uses = 0;

        private void OnServerInitialized()
        {
            int a = 17;
            int b = 5;

            Puts($"OperatorTour: {a} + {b} = {a + b}");
            Puts($"OperatorTour: {a} - {b} = {a - b}");
            Puts($"OperatorTour: {a} * {b} = {a * b}");
            Puts($"OperatorTour: {a} / {b} = {a / b} (whole numbers)");
            Puts($"OperatorTour: {a} % {b} = {a % b} (remainder)");
            Puts($"OperatorTour: {a} / 5.0 = {a / 5.0f} (one operand is a decimal)");

            // Comparison results are bools.
            bool bigger = a > b;
            Puts($"OperatorTour: {a} > {b} is {bigger}");

            // Decimals are stored approximately, so == can fail.
            double sum = 0.1 + 0.2;
            Puts($"OperatorTour: 0.1 + 0.2 == 0.3 is {sum == 0.3}");
            Puts($"OperatorTour: close enough is {Math.Abs(sum - 0.3) < 0.000001}");
        }

        [ChatCommand("stacks")]
        private void StacksCommand(BasePlayer player, string command, string[] args)
        {
            if (args.Length < 2)
            {
                player.ChatMessage("Usage: /stacks <items> <stack size>");
                return;
            }

            int amount;
            int stackSize;
            if (!int.TryParse(args[0], out amount) || !int.TryParse(args[1], out stackSize))
            {
                player.ChatMessage("Both values must be whole numbers.");
                return;
            }

            // Guard every rule before doing arithmetic: no negatives, no zero divisor, sane limits.
            if (amount < 0 || amount > MaxItems)
            {
                player.ChatMessage("Items must be between 0 and " + MaxItems + ".");
                return;
            }
            if (stackSize < 1 || stackSize > MaxStackSize)
            {
                player.ChatMessage("Stack size must be between 1 and " + MaxStackSize + ".");
                return;
            }

            int fullStacks = amount / stackSize;
            int leftover = amount % stackSize;
            int totalStacks = fullStacks;
            if (leftover > 0)
            {
                totalStacks++;
            }

            player.ChatMessage($"{amount} items: {fullStacks} full stack(s), {leftover} left over, {totalStacks} slot(s) needed.");
        }

        [ChatCommand("damage")]
        private void DamageCommand(BasePlayer player, string command, string[] args)
        {
            float damage;
            if (args.Length == 0 || !float.TryParse(args[0], out damage) || float.IsNaN(damage))
            {
                player.ChatMessage("Usage: /damage <number>");
                return;
            }

            // Keep the input in a sensible range using Min and Max (Math.Clamp is not available).
            damage = Math.Max(0f, Math.Min(damage, 1000f));

            float after = player.health - damage;
            bool wouldDie = after <= 0f;
            after = Math.Max(0f, after);

            player.ChatMessage($"With {damage:F0} damage your health would be {after:F0}. Fatal: {wouldDie}");
        }

        [ChatCommand("uses")]
        private void UsesCommand(BasePlayer player, string command, string[] args)
        {
            uses++;
            player.ChatMessage("This command has run " + uses + " time(s) since the plugin loaded.");
        }
    }
}
