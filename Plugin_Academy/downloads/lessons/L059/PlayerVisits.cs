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
    [Info("Player Visits", "WildCat Studio", "1.0.0")]
    public class PlayerVisits : RustPlugin
    {
        private const string DataName = "PlayerVisits";
        private const string BackupName = "PlayerVisits_backup";

        private StoredData data;
        private string saveName = DataName;
        private bool dirty;

        private class StoredData
        {
            public int SchemaVersion = 1;
            public Dictionary<string, PlayerRecord> Players = new Dictionary<string, PlayerRecord>();
        }

        private class PlayerRecord
        {
            public int Visits;
            public string LastSeenUtc = "";
        }

        private void Loaded()
        {
            LoadData();
        }

        private void OnServerSave()
        {
            SaveData();
        }

        private void Unload()
        {
            SaveData();
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (data == null || player == null) return;

            PlayerRecord record;
            if (!data.Players.TryGetValue(player.UserIDString, out record))
            {
                record = new PlayerRecord();
                data.Players[player.UserIDString] = record;
            }

            record.Visits++;
            record.LastSeenUtc = DateTime.UtcNow.ToString("o");
            dirty = true;
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (data == null || player == null) return;

            PlayerRecord record;
            if (data.Players.TryGetValue(player.UserIDString, out record))
            {
                record.LastSeenUtc = DateTime.UtcNow.ToString("o");
                dirty = true;
            }
        }

        [ChatCommand("visits")]
        private void CmdVisits(BasePlayer player, string command, string[] args)
        {
            PlayerRecord record;
            if (data == null || !data.Players.TryGetValue(player.UserIDString, out record))
            {
                player.ChatMessage("There is no visit record for you yet.");
                return;
            }

            player.ChatMessage("You have joined " + record.Visits + " time(s). Last seen (UTC): " + record.LastSeenUtc);
        }

        [ChatCommand("visits_forget")]
        private void CmdForget(BasePlayer player, string command, string[] args)
        {
            bool removed = data != null && data.Players.Remove(player.UserIDString);
            if (removed)
            {
                dirty = true;
                SaveData();
                player.ChatMessage("Your visit record has been deleted.");
            }
            else
            {
                player.ChatMessage("There was no record to delete.");
            }
        }

        private void LoadData()
        {
            if (!Interface.Oxide.DataFileSystem.ExistsDatafile(DataName))
            {
                data = new StoredData();
                return;
            }

            data = TryRead(DataName);
            if (data != null)
            {
                Interface.Oxide.DataFileSystem.WriteObject(BackupName, data);
                return;
            }

            // The main file exists but could not be read. Never overwrite it:
            // keep it for the administrator and save to a different name.
            saveName = DataName + "_recovered";
            PrintError("The data file '" + DataName + "' is damaged. It will not be overwritten. New data goes to '" + saveName + "'.");

            // Data saved by an earlier run after the same failure comes first,
            // then the snapshot taken at the last good start-up.
            data = TryRead(saveName);
            if (data != null)
            {
                PrintWarning("Continuing with the data in '" + saveName + "'.");
                return;
            }

            data = TryRead(BackupName);
            if (data != null)
            {
                PrintWarning("Recovered the data from '" + BackupName + "'.");
                dirty = true;
                return;
            }

            data = new StoredData();
            PrintWarning("No usable backup was found. Starting with empty data.");
        }

        private StoredData TryRead(string name)
        {
            if (!Interface.Oxide.DataFileSystem.ExistsDatafile(name)) return null;

            try
            {
                StoredData loaded = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(name);
                if (loaded != null && loaded.Players == null)
                {
                    loaded.Players = new Dictionary<string, PlayerRecord>();
                }
                return loaded;
            }
            catch (Exception ex)
            {
                PrintError("Could not read data file '" + name + "': " + ex.GetType().Name);
                return null;
            }
        }

        private void SaveData()
        {
            if (data == null || !dirty) return;

            Interface.Oxide.DataFileSystem.WriteObject(saveName, data);
            dirty = false;
        }
    }
}
