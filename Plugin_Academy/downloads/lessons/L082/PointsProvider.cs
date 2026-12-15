// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("PointsProvider", "WildCat Studio", "1.0.0")]
    [Description("Keeps a points balance per player and offers a small versioned API to other plugins.")]
    public class PointsProvider : RustPlugin
    {
        private const string AdminPermission = "pointsprovider.admin";
        private const string DataName = "PointsProvider";
        private const int CurrentApiVersion = 1;
        private const int MaxChange = 100000;
        private const int MaxBalance = 1000000;

        private class StoredData
        {
            public Dictionary<string, int> Balances = new Dictionary<string, int>();
        }

        private StoredData data = new StoredData();
        private bool dirty;
        private bool loadFailed;

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
            LoadData();
        }

        private void OnServerInitialized()
        {
            timer.Every(120f, SaveIfDirty);
        }

        // Oxide calls this when the server starts an automated save.
        private void OnServerSave()
        {
            SaveIfDirty();
        }

        private void Unload()
        {
            SaveIfDirty();
        }

        // ---- Public API, version 1 ----

        public int PointsApiVersion()
        {
            return CurrentApiVersion;
        }

        public int GetPointsV1(string userId)
        {
            int balance;
            if (!IsValidUserId(userId) || !data.Balances.TryGetValue(userId, out balance))
            {
                return 0;
            }

            return balance;
        }

        public bool AddPointsV1(string userId, int amount)
        {
            return ChangePoints(userId, amount);
        }

        public bool TrySpendPointsV1(string userId, int amount)
        {
            if (amount < 1 || amount > MaxChange)
            {
                return false;
            }

            if (GetPointsV1(userId) < amount)
            {
                return false;
            }

            return ChangePoints(userId, -amount);
        }

        // ---- Internal logic: not part of the API ----

        private bool ChangePoints(string userId, int change)
        {
            if (!IsValidUserId(userId) || change == 0 || change > MaxChange || change < -MaxChange)
            {
                return false;
            }

            long proposed = (long)GetPointsV1(userId) + change;
            if (proposed < 0 || proposed > MaxBalance)
            {
                return false;
            }

            // Question hook: any plugin may return a non-null value to refuse the change.
            object refusal = Interface.CallHook("CanChangePointsV1", userId, change);
            if (refusal != null)
            {
                return false;
            }

            int newBalance = (int)proposed;
            data.Balances[userId] = newBalance;
            dirty = true;

            // Event hook: tells every listening plugin that the change happened.
            Interface.CallHook("OnPointsChanged", userId, newBalance, change);
            return true;
        }

        private static bool IsValidUserId(string userId)
        {
            ulong parsed;
            return !string.IsNullOrEmpty(userId) && userId.Length <= 20 && ulong.TryParse(userId, out parsed);
        }

        // ---- Player and admin commands ----

        [ChatCommand("points")]
        private void CmdPoints(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("You have " + GetPointsV1(player.UserIDString) + " points.");
        }

        [ChatCommand("givepoints")]
        private void CmdGivePoints(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            int amount;
            if (args.Length != 2 || !IsValidUserId(args[0]) || !int.TryParse(args[1], out amount))
            {
                player.ChatMessage("Usage: /givepoints <Steam ID> <amount>");
                return;
            }

            if (AddPointsV1(args[0], amount))
            {
                player.ChatMessage("Done. New balance: " + GetPointsV1(args[0]) + ".");
            }
            else
            {
                player.ChatMessage("The change was refused (zero, too large, or the balance would leave 0 to " + MaxBalance + ").");
            }
        }

        // ---- Data ----

        private void LoadData()
        {
            try
            {
                data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            }
            catch (Exception ex)
            {
                loadFailed = true;
                PrintError("Could not read the data file: " + ex.GetType().Name + ". Saving is disabled until it is fixed.");
            }

            if (data == null)
            {
                data = new StoredData();
            }

            if (data.Balances == null)
            {
                data.Balances = new Dictionary<string, int>();
            }
        }

        private void SaveIfDirty()
        {
            if (!dirty || loadFailed)
            {
                return;
            }

            Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
            dirty = false;
        }
    }
}
