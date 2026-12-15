// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("HonestStats", "WildCat Studio", "1.0.0")]
    [Description("Counts connections for this server only and tells players and admins exactly what it stores.")]
    public class HonestStats : RustPlugin
    {
        private const string PermissionAdmin = "honeststats.admin";
        private const string DataName = "HonestStats";

        private StoredData data;

        private class StoredData
        {
            public int TotalConnections;
            public string CountingSince = string.Empty;
        }

        private void Init()
        {
            permission.RegisterPermission(PermissionAdmin, this);
        }

        private void OnServerInitialized()
        {
            LoadData();
            Puts("HonestStats stores one connection count and a start date. It stores no player IDs or IP addresses and makes no network requests.");
        }

        private void Unload()
        {
            SaveData();
        }

        private void OnServerSave()
        {
            SaveData();
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (data == null)
            {
                return;
            }

            data.TotalConnections++;
        }

        [ChatCommand("honesty")]
        private void CommandHonesty(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("This server counts how many times players connect. It keeps one total number and a start date.");
            player.ChatMessage("It does not store your name, your Steam ID or your IP address, and it does not send anything to another server.");
        }

        [ChatCommand("honest_count")]
        private void CommandCount(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermissionAdmin))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (data == null)
            {
                player.ChatMessage("The data is not loaded yet.");
                return;
            }

            player.ChatMessage("Connections since " + data.CountingSince + ": " + data.TotalConnections);
        }

        [ChatCommand("honest_reset")]
        private void CommandReset(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermissionAdmin))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            data = new StoredData();
            data.CountingSince = DateTime.UtcNow.ToString("yyyy-MM-dd");
            SaveData();
            player.ChatMessage("The connection count was reset.");
        }

        private void LoadData()
        {
            try
            {
                if (Interface.Oxide.DataFileSystem.ExistsDatafile(DataName))
                {
                    data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
                }
            }
            catch (Exception)
            {
                PrintWarning("The data file could not be read. Starting a new count.");
            }

            if (data == null)
            {
                data = new StoredData();
            }

            if (string.IsNullOrEmpty(data.CountingSince))
            {
                data.CountingSince = DateTime.UtcNow.ToString("yyyy-MM-dd");
            }
        }

        private void SaveData()
        {
            if (data == null)
            {
                return;
            }

            Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
        }
    }
}
