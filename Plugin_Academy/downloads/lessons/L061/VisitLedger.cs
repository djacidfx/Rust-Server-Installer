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
    [Info("Visit Ledger", "WildCat Studio", "3.0.0")]
    public class VisitLedger : RustPlugin
    {
        private const string DataName = "VisitLedger";
        private const int CurrentVersion = 3;

        private StoredData data;
        private bool dirty;
        private bool locked;

        // Current layout (version 3).
        private class StoredData
        {
            public int SchemaVersion = CurrentVersion;
            public Dictionary<string, PlayerRecord> Players = new Dictionary<string, PlayerRecord>();
        }

        private class PlayerRecord
        {
            public int Visits;
            public string FirstSeenUtc = "";
            public string LastSeenUtc = "";
        }

        // Version 1: a table of id to count. Never change these classes.
        private class StoredDataV1
        {
            public int SchemaVersion = 1;
            public Dictionary<string, int> Visits = new Dictionary<string, int>();
        }

        // Version 2: records with a last-seen time.
        private class StoredDataV2
        {
            public int SchemaVersion = 2;
            public Dictionary<string, RecordV2> Players = new Dictionary<string, RecordV2>();
        }

        private class RecordV2
        {
            public int Visits;
            public string LastSeenUtc = "";
        }

        // Reads only the version number.
        private class VersionProbe
        {
            public int SchemaVersion;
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
            string now = DateTime.UtcNow.ToString("o");
            if (!data.Players.TryGetValue(player.UserIDString, out record))
            {
                record = new PlayerRecord();
                record.FirstSeenUtc = now;
                data.Players[player.UserIDString] = record;
            }

            record.Visits++;
            record.LastSeenUtc = now;
            dirty = true;
        }

        [ChatCommand("visits")]
        private void CmdVisits(BasePlayer player, string command, string[] args)
        {
            PlayerRecord record;
            if (data == null || !data.Players.TryGetValue(player.UserIDString, out record))
            {
                player.ChatMessage("There is no record for you yet.");
                return;
            }

            player.ChatMessage("Visits: " + record.Visits + ". First seen (UTC): " + record.FirstSeenUtc);
        }

        private void LoadData()
        {
            if (!Interface.Oxide.DataFileSystem.ExistsDatafile(DataName))
            {
                data = new StoredData();
                return;
            }

            int version;
            try
            {
                version = Interface.Oxide.DataFileSystem.ReadObject<VersionProbe>(DataName).SchemaVersion;
            }
            catch (Exception ex)
            {
                Lock("The data file could not be read: " + ex.GetType().Name);
                return;
            }

            if (version > CurrentVersion)
            {
                Lock("The data file has version " + version + " but this plugin only understands up to " + CurrentVersion + ". Update the plugin.");
                return;
            }

            try
            {
                data = Migrate(version);
            }
            catch (Exception ex)
            {
                Lock("Migration failed (" + ex.GetType().Name + "). Check the upgrade function and any hand-edited values in the data file.");
            }
        }

        private StoredData Migrate(int version)
        {
            StoredDataV1 v1 = null;
            StoredDataV2 v2 = null;

            if (version <= 1)
            {
                v1 = Interface.Oxide.DataFileSystem.ReadObject<StoredDataV1>(DataName);
                Backup(1, v1);
                v2 = UpgradeV1ToV2(v1);
            }
            else if (version == 2)
            {
                v2 = Interface.Oxide.DataFileSystem.ReadObject<StoredDataV2>(DataName);
                Backup(2, v2);
            }

            if (v2 != null)
            {
                StoredData upgraded = UpgradeV2ToV3(v2);
                dirty = true;
                Puts("Migrated data from version " + version + " to " + CurrentVersion + ".");
                return upgraded;
            }

            StoredData current = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            if (current == null) throw new InvalidOperationException("The file is empty.");
            if (current.Players == null) current.Players = new Dictionary<string, PlayerRecord>();
            return current;
        }

        private StoredDataV2 UpgradeV1ToV2(StoredDataV1 old)
        {
            StoredDataV2 result = new StoredDataV2();
            if (old == null || old.Visits == null) return result;

            foreach (KeyValuePair<string, int> pair in old.Visits)
            {
                RecordV2 record = new RecordV2();
                record.Visits = Math.Max(0, pair.Value);
                result.Players[pair.Key] = record;
            }
            return result;
        }

        private StoredData UpgradeV2ToV3(StoredDataV2 old)
        {
            StoredData result = new StoredData();
            if (old == null || old.Players == null) return result;

            foreach (KeyValuePair<string, RecordV2> pair in old.Players)
            {
                if (pair.Value == null) continue;

                PlayerRecord record = new PlayerRecord();
                record.Visits = Math.Max(0, pair.Value.Visits);
                record.LastSeenUtc = pair.Value.LastSeenUtc ?? "";
                record.FirstSeenUtc = record.LastSeenUtc;
                result.Players[pair.Key] = record;
            }
            return result;
        }

        private void Backup<T>(int fromVersion, T oldData)
        {
            string name = DataName + "_backup_v" + fromVersion;
            if (Interface.Oxide.DataFileSystem.ExistsDatafile(name))
            {
                name = name + "_" + DateTime.UtcNow.ToString("yyyyMMddHHmmss");
            }

            Interface.Oxide.DataFileSystem.WriteObject(name, oldData);
            Puts("Backup written to '" + name + "'.");
        }

        private void Lock(string reason)
        {
            locked = true;
            data = new StoredData();
            PrintError(reason + " The data file will not be changed.");
        }

        private void SaveData()
        {
            if (locked || data == null || !dirty) return;

            Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
            dirty = false;
        }
    }
}
