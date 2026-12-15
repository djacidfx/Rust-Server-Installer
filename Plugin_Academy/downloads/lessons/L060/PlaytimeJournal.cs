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
    [Info("Playtime Journal", "WildCat Studio", "1.0.0")]
    public class PlaytimeJournal : RustPlugin
    {
        private const string DataName = "PlaytimeJournal";
        private const float CheckpointSeconds = 300f;

        private StoredData data;
        private string saveName = DataName;
        private bool dirty;
        private Timer checkpointTimer;

        // In memory only: never written to disk.
        private readonly Dictionary<string, DateTime> sessionStart = new Dictionary<string, DateTime>();

        private class StoredData
        {
            public int SchemaVersion = 1;
            public Dictionary<string, PlayTime> Players = new Dictionary<string, PlayTime>();
        }

        private class PlayTime
        {
            public double TotalSeconds;
            public int Sessions;
        }

        private void Loaded()
        {
            LoadData();
        }

        private void OnServerInitialized()
        {
            // Also runs after a reload, when players are already online.
            foreach (BasePlayer player in BasePlayer.activePlayerList)
            {
                StartSession(player);
            }

            checkpointTimer = timer.Every(CheckpointSeconds, () =>
            {
                Checkpoint();
                SaveData();
            });
        }

        private void OnServerSave()
        {
            Checkpoint();
            SaveData();
        }

        private void OnServerShutdown()
        {
            Checkpoint();
            SaveData();
        }

        private void Unload()
        {
            if (checkpointTimer != null) checkpointTimer.Destroy();
            Checkpoint();
            SaveData();
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            StartSession(player);
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;

            CloseSession(player.UserIDString);
        }

        [ChatCommand("playtime")]
        private void CmdPlaytime(BasePlayer player, string command, string[] args)
        {
            double total = 0;
            PlayTime record;
            if (data != null && data.Players.TryGetValue(player.UserIDString, out record))
            {
                total = record.TotalSeconds;
            }

            DateTime started;
            if (sessionStart.TryGetValue(player.UserIDString, out started))
            {
                total += Elapsed(started, DateTime.UtcNow);
            }

            player.ChatMessage("Your total playtime: " + FormatHours(total));
        }

        private void StartSession(BasePlayer player)
        {
            if (data == null || player == null) return;

            string id = player.UserIDString;
            if (sessionStart.ContainsKey(id)) return;

            sessionStart[id] = DateTime.UtcNow;
            GetRecord(id).Sessions++;
            dirty = true;
        }

        private void CloseSession(string id)
        {
            DateTime started;
            if (data == null || !sessionStart.TryGetValue(id, out started)) return;

            GetRecord(id).TotalSeconds += Elapsed(started, DateTime.UtcNow);
            sessionStart.Remove(id);
            dirty = true;
        }

        // Moves elapsed time of every open session into the saved totals.
        private void Checkpoint()
        {
            if (data == null) return;

            DateTime now = DateTime.UtcNow;
            List<string> ids = new List<string>(sessionStart.Keys);
            foreach (string id in ids)
            {
                GetRecord(id).TotalSeconds += Elapsed(sessionStart[id], now);
                sessionStart[id] = now;
                dirty = true;
            }
        }

        private PlayTime GetRecord(string id)
        {
            PlayTime record;
            if (!data.Players.TryGetValue(id, out record))
            {
                record = new PlayTime();
                data.Players[id] = record;
            }
            return record;
        }

        private static double Elapsed(DateTime from, DateTime to)
        {
            // A clock that moved backwards must never subtract time.
            return Math.Max(0, (to - from).TotalSeconds);
        }

        private static string FormatHours(double seconds)
        {
            return Math.Floor(seconds / 3600) + "h " + Math.Floor((seconds % 3600) / 60) + "m";
        }

        private void LoadData()
        {
            if (!Interface.Oxide.DataFileSystem.ExistsDatafile(DataName))
            {
                data = new StoredData();
                return;
            }

            data = TryRead(DataName);
            if (data == null)
            {
                // The main file could not be read. Never overwrite it: save under another name.
                saveName = DataName + "_recovered";
                PrintWarning("The data file '" + DataName + "' is damaged and was left alone. New data goes to '" + saveName + "'.");

                // Data saved by an earlier run after the same failure is read first.
                data = TryRead(saveName);
                if (data == null)
                {
                    data = new StoredData();
                }
            }
        }

        private StoredData TryRead(string name)
        {
            if (!Interface.Oxide.DataFileSystem.ExistsDatafile(name)) return null;

            try
            {
                StoredData loaded = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(name);
                if (loaded != null && loaded.Players == null)
                {
                    loaded.Players = new Dictionary<string, PlayTime>();
                }
                return loaded;
            }
            catch (Exception ex)
            {
                PrintError("Data file '" + name + "' could not be read: " + ex.GetType().Name);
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
