// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// ConnectionLog - Academy project P07 (beginner)
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an independent, unofficial educational resource.
//
// What it does: records a short line each time a player connects or disconnects.
// Privacy by design: each line holds ONLY the SteamID, the word "connect" or "disconnect"
// and the UTC time. No names, no IP addresses, no disconnect reasons.
// The log is bounded (maximum entries and maximum age) and a player's lines can be erased.

using System;
using System.Collections.Generic;
using System.Globalization;
using Newtonsoft.Json;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("ConnectionLog", "WildCat Studio", "1.0.0")]
    [Description("Logs player connects and disconnects (SteamID and time only) to a size-limited data file.")]
    public class ConnectionLog : RustPlugin
    {
        #region Fields

        private const string PermView = "connectionlog.view";
        private const string PermAdmin = "connectionlog.admin";

        // File name inside oxide/data (Oxide adds ".json" itself).
        private const string DataFileBase = "ConnectionLog";
        private const string TimeFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'";

        // Hard limits; the configuration is clamped to these.
        private const int AbsoluteMaxEntries = 5000;

        private Configuration _config;
        private bool _configReadFailed;
        private StoredData _data = new StoredData();
        private string _dataFileName = DataFileBase;
        private bool _dirty;          // true when the log changed since the last save
        private Timer _saveTimer;

        #endregion

        #region Configuration

        private class Configuration
        {
            // CUSTOMIZE: the log never holds more than this many lines (50 - 5000).
            [JsonProperty("Maximum entries")]
            public int MaxEntries = 500;

            // CUSTOMIZE: lines older than this are deleted. 0 = keep until the entry limit is reached (0 - 365).
            [JsonProperty("Maximum age in days")]
            public int MaxAgeDays = 30;

            // CUSTOMIZE: how often changes are written to disk (30 - 3600). Fewer writes = less disk work.
            [JsonProperty("Save interval in seconds")]
            public int SaveIntervalSeconds = 120;
        }

        protected override void LoadDefaultConfig()
        {
            _config = new Configuration();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();
            _configReadFailed = false;
            try
            {
                _config = Config.ReadObject<Configuration>();
            }
            catch (Exception ex)
            {
                _configReadFailed = true;
                PrintWarning("The configuration file could not be read (" + ex.GetType().Name + "). Using defaults until it is fixed.");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
            }
            if (_config == null)
            {
                _config = new Configuration();
            }

            bool changed = false;
            changed |= Clamp(ref _config.MaxEntries, 50, AbsoluteMaxEntries);
            changed |= Clamp(ref _config.MaxAgeDays, 0, 365);
            changed |= Clamp(ref _config.SaveIntervalSeconds, 30, 3600);
            if (changed)
            {
                SaveConfig();
            }
        }

        protected override void SaveConfig()
        {
            if (_config == null || _configReadFailed)
            {
                return;   // never overwrite a file we could not read
            }
            Config.WriteObject(_config, true);
        }

        // Forces a number into a range. Returns true when the number had to change.
        private static bool Clamp(ref int value, int min, int max)
        {
            int original = value;
            value = Math.Max(min, Math.Min(max, value));
            return value != original;
        }

        #endregion

        #region Data

        // One line of the log. The names below are what appears in oxide/data/ConnectionLog.json.
        private class Entry
        {
            [JsonProperty("SteamID")]
            public string SteamId;

            [JsonProperty("Event")]
            public string Event;

            [JsonProperty("Time (UTC)")]
            public string Time;
        }

        private class StoredData
        {
            [JsonProperty("Entries")]
            public List<Entry> Entries = new List<Entry>();
        }

        private void LoadData()
        {
            try
            {
                _data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(_dataFileName);
            }
            catch (Exception ex)
            {
                // Malformed JSON throws. Keep the broken file for the administrator and
                // write this session's log to a new file next to it.
                _dataFileName = DataFileBase + "_recovered_" + DateTime.UtcNow.ToString("yyyyMMddHHmmss", CultureInfo.InvariantCulture);
                PrintWarning("The log file could not be read (" + ex.GetType().Name + "). It was left untouched. Logging continues in '" + _dataFileName + "'.");
                _data = new StoredData();
            }
            if (_data == null)
            {
                _data = new StoredData();
            }
            if (_data.Entries == null)
            {
                _data.Entries = new List<Entry>();
            }
            Prune();
        }

        private void SaveData()
        {
            if (_data == null)
            {
                return;
            }
            Prune();
            Interface.Oxide.DataFileSystem.WriteObject(_dataFileName, _data);
            _dirty = false;
        }

        private void SaveIfDirty()
        {
            if (!_dirty)
            {
                return;
            }
            try
            {
                SaveData();
            }
            catch (Exception ex)
            {
                PrintWarning("Saving the log failed: " + ex.GetType().Name);
            }
        }

        // Keeps the log within its limits. Entries are stored oldest first.
        private void Prune()
        {
            if (_data == null || _data.Entries == null || _config == null)
            {
                return;
            }
            if (_config.MaxAgeDays > 0)
            {
                DateTime cutoff = DateTime.UtcNow.AddDays(-_config.MaxAgeDays);
                _data.Entries.RemoveAll(e => e == null || IsOlderThan(e, cutoff));
            }
            else
            {
                _data.Entries.RemoveAll(e => e == null);
            }
            int extra = _data.Entries.Count - _config.MaxEntries;
            if (extra > 0)
            {
                _data.Entries.RemoveRange(0, extra);
            }
        }

        private static bool IsOlderThan(Entry entry, DateTime cutoff)
        {
            DateTime when;
            if (!DateTime.TryParseExact(entry.Time, TimeFormat, CultureInfo.InvariantCulture,
                DateTimeStyles.AssumeUniversal | DateTimeStyles.AdjustToUniversal, out when))
            {
                return true;   // a line with an unreadable time is removed
            }
            return when < cutoff;
        }

        #endregion

        #region Lifecycle

        private void Init()
        {
            permission.RegisterPermission(PermView, this);
            permission.RegisterPermission(PermAdmin, this);
        }

        // The configuration is available from here on (see the lifecycle lesson).
        private void OnServerInitialized()
        {
            LoadData();
            _saveTimer = timer.Every(_config.SaveIntervalSeconds, SaveIfDirty);
        }

        // Also write when the server saves its own world (inferred to be supported; see README).
        private void OnServerSave()
        {
            SaveIfDirty();
        }

        private void Unload()
        {
            if (_saveTimer != null)
            {
                timer.Destroy(ref _saveTimer);
            }
            SaveIfDirty();   // do not lose the last minutes of the log
            _data = null;
            _config = null;
        }

        #endregion

        #region Hooks

        private void OnPlayerConnected(BasePlayer player)
        {
            Record(player, "connect");
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            // The reason text is deliberately ignored: it can contain free text we do not want to keep.
            Record(player, "disconnect");
        }

        private void Record(BasePlayer player, string eventName)
        {
            if (player == null || _data == null || _config == null)
            {
                return;
            }
            string id = player.UserIDString;
            ulong parsed;
            if (string.IsNullOrEmpty(id) || !ulong.TryParse(id, out parsed))
            {
                return;   // only record well-formed numeric ids
            }

            _data.Entries.Add(new Entry
            {
                SteamId = id,
                Event = eventName,
                Time = DateTime.UtcNow.ToString(TimeFormat, CultureInfo.InvariantCulture)
            });

            // Keep the in-memory list within the limit at all times, not only when saving.
            int extra = _data.Entries.Count - _config.MaxEntries;
            if (extra > 0)
            {
                _data.Entries.RemoveRange(0, extra);
            }
            _dirty = true;
        }

        #endregion

        #region Commands

        // /connlog [count] - shows the newest lines (1 to 20, default 10) to the caller only.
        [ChatCommand("connlog")]
        private void CmdLog(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }
            if (!permission.UserHasPermission(player.UserIDString, PermView))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }
            if (_data == null)
            {
                return;
            }

            int count = 10;
            if (args != null && args.Length > 0)
            {
                // Reject anything that is not a plain number instead of guessing.
                if (!int.TryParse(args[0], out count) || count < 1 || count > 20)
                {
                    player.ChatMessage("Usage: /connlog [1-20]");
                    return;
                }
            }

            int total = _data.Entries.Count;
            if (total == 0)
            {
                player.ChatMessage("The connection log is empty.");
                return;
            }
            int first = Math.Max(0, total - count);
            player.ChatMessage("Last " + (total - first) + " of " + total + " entries:");
            for (int i = first; i < total; i++)
            {
                Entry e = _data.Entries[i];
                player.ChatMessage(e.Time + "  " + e.SteamId + "  " + e.Event);
            }
        }

        // /connlog_purge <SteamID> - removes every line for one player (for example on request).
        [ChatCommand("connlog_purge")]
        private void CmdPurge(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }
            ulong parsed;
            if (args == null || args.Length != 1 || args[0].Length != 17 || !ulong.TryParse(args[0], out parsed))
            {
                player.ChatMessage("Usage: /connlog_purge <17-digit SteamID>");
                return;
            }
            if (_data == null)
            {
                return;
            }

            string id = args[0];
            int removed = _data.Entries.RemoveAll(e => e != null && e.SteamId == id);
            if (removed > 0)
            {
                _dirty = true;
                SaveIfDirty();
            }
            player.ChatMessage("Removed " + removed + " entries.");
            Puts("Entries for " + id + " were removed by " + player.UserIDString + " (" + removed + " lines).");
        }

        #endregion
    }
}
