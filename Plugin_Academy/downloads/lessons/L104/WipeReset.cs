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
    [Info("Wipe Reset", "WildCat Studio", "1.0.0")]
    [Description("Keeps per-wipe and lifetime player counters and archives the old wipe's data when a new wipe starts.")]
    public class WipeReset : RustPlugin
    {
        private const string DataName = "WipeReset";
        private const string AdminPermission = "wipereset.admin";
        private const double MinMinutesBetweenWipes = 10;

        private StoredData data;
        private string saveName = DataName;
        private bool dirty;

        private class StoredData
        {
            public int SchemaVersion = 1;
            public int WipeNumber = 1;
            public string WipeStartedUtc = "";
            public Dictionary<string, LifetimeStats> Lifetime = new Dictionary<string, LifetimeStats>();
            public Dictionary<string, WipeStats> ThisWipe = new Dictionary<string, WipeStats>();
        }

        private class LifetimeStats
        {
            public int WipesPlayed;
        }

        private class WipeStats
        {
            public int Joins;
        }

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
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

        private void OnNewSave(string strFilename)
        {
            if (data == null) return;

            Puts("OnNewSave received for '" + strFilename + "'.");
            StartNewWipe(false);
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (data == null || player == null) return;

            string id = player.UserIDString;

            WipeStats stats;
            if (!data.ThisWipe.TryGetValue(id, out stats))
            {
                stats = new WipeStats();
                data.ThisWipe[id] = stats;
                GetLifetime(id).WipesPlayed++;
            }

            stats.Joins++;
            dirty = true;
        }

        [ChatCommand("wipeinfo")]
        private void CmdWipeInfo(BasePlayer player, string command, string[] args)
        {
            if (data == null)
            {
                player.ChatMessage("Data is not loaded yet.");
                return;
            }

            int joins = 0;
            WipeStats stats;
            if (data.ThisWipe.TryGetValue(player.UserIDString, out stats)) joins = stats.Joins;

            int wipes = 0;
            LifetimeStats lifetime;
            if (data.Lifetime.TryGetValue(player.UserIDString, out lifetime)) wipes = lifetime.WipesPlayed;

            player.ChatMessage("Wipe number " + data.WipeNumber + ". Joins this wipe: " + joins + ". Wipes you have played: " + wipes + ".");
        }

        [ChatCommand("wipe_archive")]
        private void CmdWipeArchive(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (args.Length != 1 || args[0] != "confirm")
            {
                player.ChatMessage("This archives this wipe's data and clears it. Type /wipe_archive confirm to continue.");
                return;
            }

            if (data == null) return;

            StartNewWipe(true);
            player.ChatMessage("A new wipe period has started. Wipe number: " + data.WipeNumber);
        }

        private void StartNewWipe(bool forced)
        {
            DateTime now = DateTime.UtcNow;
            DateTime last;
            bool hasLast = DateTime.TryParse(data.WipeStartedUtc, null, System.Globalization.DateTimeStyles.RoundtripKind, out last);

            if (!forced && hasLast && (now - last).TotalMinutes < MinMinutesBetweenWipes)
            {
                PrintWarning("Ignored a second new-wipe signal within " + MinMinutesBetweenWipes + " minutes.");
                return;
            }

            if (data.ThisWipe.Count > 0)
            {
                string archiveName = DataName + "_archive_" + data.WipeNumber;
                Interface.Oxide.DataFileSystem.WriteObject(archiveName, data);
                Puts("Archived wipe " + data.WipeNumber + " to '" + archiveName + "'.");
            }

            data.ThisWipe = new Dictionary<string, WipeStats>();
            data.WipeNumber++;
            data.WipeStartedUtc = now.ToString("o");
            dirty = true;
            SaveData();
        }

        private LifetimeStats GetLifetime(string id)
        {
            LifetimeStats stats;
            if (!data.Lifetime.TryGetValue(id, out stats))
            {
                stats = new LifetimeStats();
                data.Lifetime[id] = stats;
            }
            return stats;
        }

        private void LoadData()
        {
            if (!Interface.Oxide.DataFileSystem.ExistsDatafile(DataName))
            {
                data = new StoredData();
                return;
            }

            try
            {
                data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            }
            catch (Exception ex)
            {
                data = null;
                PrintError("Data file '" + DataName + "' could not be read: " + ex.GetType().Name);
            }

            if (data == null)
            {
                saveName = DataName + "_recovered";
                data = new StoredData();
                PrintWarning("Starting empty. New data goes to '" + saveName + "'; the damaged file was left alone.");
                return;
            }

            if (data.Lifetime == null) data.Lifetime = new Dictionary<string, LifetimeStats>();
            if (data.ThisWipe == null) data.ThisWipe = new Dictionary<string, WipeStats>();
        }

        private void SaveData()
        {
            if (data == null || !dirty) return;

            Interface.Oxide.DataFileSystem.WriteObject(saveName, data);
            dirty = false;
        }
    }
}
