// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using Oxide.Core;
using Oxide.Core.Plugins;

namespace Oxide.Plugins
{
    [Info("ExceptionDrill", "WildCat Studio", "1.0.0")]
    [Description("Shows safe handling of common runtime exceptions.")]
    public class ExceptionDrill : RustPlugin
    {
        private const int MaxAmount = 10;
        private const string DataName = "ExceptionDrill";

        private StoredData stored;
        private bool loadFailed;

        private class StoredData
        {
            public Dictionary<string, int> Counts = new Dictionary<string, int>();
        }

        private void OnServerInitialized()
        {
            try
            {
                stored = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            }
            catch (Exception ex)
            {
                loadFailed = true;
                PrintError("Could not read data file " + DataName + ": " + ex.GetType().Name + ". Saving is disabled until it is fixed.");
            }

            if (stored == null)
            {
                stored = new StoredData();
            }

            if (stored.Counts == null)
            {
                stored.Counts = new Dictionary<string, int>();
            }
        }

        private void Unload()
        {
            if (stored != null && !loadFailed)
            {
                Interface.Oxide.DataFileSystem.WriteObject(DataName, stored);
            }
        }

        [ChatCommand("drillgive")]
        private void CmdGive(BasePlayer player, string command, string[] args)
        {
            if (player == null || stored == null)
            {
                return;
            }

            if (args == null || args.Length < 1)
            {
                player.ChatMessage("Usage: /drillgive <amount from 1 to " + MaxAmount + ">");
                return;
            }

            int amount;
            if (!int.TryParse(args[0], out amount))
            {
                player.ChatMessage("That is not a whole number: " + args[0]);
                return;
            }

            if (amount < 1 || amount > MaxAmount)
            {
                player.ChatMessage("Choose a number from 1 to " + MaxAmount + ".");
                return;
            }

            int total;
            if (!stored.Counts.TryGetValue(player.UserIDString, out total))
            {
                total = 0;
            }

            total += amount;
            stored.Counts[player.UserIDString] = total;
            player.ChatMessage("Recorded " + amount + ". Your running total is " + total + ".");
        }

        [ChatCommand("drillpartner")]
        private void CmdPartner(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }

            Plugin partner = plugins.Find("PartnerPlugin");
            if (partner == null)
            {
                player.ChatMessage("PartnerPlugin is not loaded on this server.");
                return;
            }

            player.ChatMessage("PartnerPlugin is loaded.");
        }
    }
}
