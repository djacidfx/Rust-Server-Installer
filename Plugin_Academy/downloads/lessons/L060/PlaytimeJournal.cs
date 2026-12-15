using System;
using System.Collections.Generic;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("Playtime Journal", "Academy", "1.0.0")]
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

            try
            {
                data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            }
            catch (Exception ex)
            {
                data = null;
                PrintError("Data file '" + DataName + "' could not be read: " + ex.Message);
            }

            if (data == null)
            {
                saveName = DataName + "_recovered";
                data = new StoredData();
                PrintWarning("Starting with empty data. New data goes to '" + saveName + "'; the damaged file was left alone.");
            }
            else if (data.Players == null)
            {
                data.Players = new Dictionary<string, PlayTime>();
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
