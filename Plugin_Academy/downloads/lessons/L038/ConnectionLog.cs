// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using System.Text;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("Connection Log", "YourName", "1.0.0")]
    [Description("Records recent player connections and disconnections in a bounded data file.")]
    public class ConnectionLog : RustPlugin
    {
        private const string DataName = "ConnectionLog";
        private const int MaxEntries = 200;
        private const int MaxTextLength = 32;

        private class LogEntry
        {
            public string TimeUtc;
            public string UserId;
            public string Name;
            public string Event;
            public string Detail;
        }

        private class StoredData
        {
            public List<LogEntry> Entries = new List<LogEntry>();
        }

        private StoredData data;

        private void Loaded()
        {
            try
            {
                data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            }
            catch (Exception ex)
            {
                PrintWarning($"Could not read {DataName}, starting with an empty log: {ex.GetType().Name}");
                PrintWarning("Check the data file with a JSON validator and keep a copy of it before changing anything.");
                data = new StoredData();
            }

            if (data == null)
            {
                data = new StoredData();
            }

            if (data.Entries == null)
            {
                data.Entries = new List<LogEntry>();
            }
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null)
            {
                return;
            }

            Record(player, "connected", string.Empty);
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null)
            {
                return;
            }

            Record(player, "disconnected", reason);
        }

        private void OnServerSave()
        {
            SaveData();
        }

        private void Unload()
        {
            SaveData();
            data = null;
        }

        private void Record(BasePlayer player, string eventName, string detail)
        {
            if (data == null)
            {
                return;
            }

            var entry = new LogEntry
            {
                TimeUtc = DateTime.UtcNow.ToString("u"),
                UserId = player.UserIDString,
                Name = Clean(player.displayName),
                Event = eventName,
                Detail = Clean(detail)
            };

            data.Entries.Add(entry);

            while (data.Entries.Count > MaxEntries)
            {
                data.Entries.RemoveAt(0);
            }

            Puts($"{entry.Event}: {entry.Name} ({entry.UserId}) {entry.Detail}");
        }

        private static string Clean(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return string.Empty;
            }

            var builder = new StringBuilder(text.Length);

            foreach (char c in text)
            {
                if (char.IsControl(c))
                {
                    continue;
                }

                builder.Append(c);

                if (builder.Length >= MaxTextLength)
                {
                    break;
                }
            }

            return builder.ToString();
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
