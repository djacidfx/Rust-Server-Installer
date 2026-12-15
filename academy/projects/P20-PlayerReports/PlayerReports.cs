// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using System.Text;
using Newtonsoft.Json;
using Oxide.Core;

namespace Oxide.Plugins
{
    // PlayerReports by WildCat Studio (unofficial; not made by or endorsed by Facepunch).
    // Source-reviewed only: not compiled, not executed on a Rust server.
    [Info("PlayerReports", "WildCat Studio", "1.0.0")]
    [Description("Players report others with /report; admins list and close reports. Rate limited and length limited.")]
    public class PlayerReports : RustPlugin
    {
        private const string PermUse = "playerreports.use";
        private const string PermAdmin = "playerreports.admin";
        private const string DataName = "PlayerReports";
        private const int PageSize = 8;

        private PluginConfig _config;
        private StoredData _data;
        private bool _dataSafeToSave = true; // false when the data file could not be read: never overwrite it
        private readonly Dictionary<ulong, DateTime> _lastReport = new Dictionary<ulong, DateTime>();

        private class PluginConfig
        {
            // CUSTOMIZE: seconds a player must wait between two reports.
            [JsonProperty("Seconds between reports per player")]
            public int CooldownSeconds = 60;

            // CUSTOMIZE: shortest and longest allowed reason (characters).
            [JsonProperty("Minimum reason length")]
            public int MinReason = 5;

            [JsonProperty("Maximum reason length")]
            public int MaxReason = 200;

            // CUSTOMIZE: how many open reports one player may have at once.
            [JsonProperty("Maximum open reports per reporter")]
            public int MaxOpenPerReporter = 5;

            // CUSTOMIZE: stop accepting reports when this many are open on the server.
            [JsonProperty("Maximum open reports in total")]
            public int MaxOpenTotal = 500;

            // CUSTOMIZE: closed reports beyond this many stored are dropped, oldest first.
            [JsonProperty("Maximum stored reports")]
            public int MaxStored = 2000;
        }

        private class Report
        {
            public int Id;
            public string ReporterId, ReporterName, TargetId, TargetName, Reason, ClosedBy;
            public DateTime CreatedUtc;
            public bool Closed;
        }

        private class StoredData
        {
            public int NextId = 1;
            public List<Report> Reports = new List<Report>();
        }

        // ---------------------------------------------------------------- lifecycle

        protected override void LoadDefaultConfig()
        {
            _config = new PluginConfig();
        }

        protected override void SaveConfig()
        {
            if (_config != null) { Config.WriteObject(_config, true); }
        }

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to use this command.",
                ["ReportUsage"] = "Usage: /report <player name> <reason>",
                ["ReasonLength"] = "The reason must be between {0} and {1} characters.",
                ["Cooldown"] = "Please wait {0} seconds before sending another report.",
                ["TooManyOpen"] = "You already have {0} open reports. Wait for staff to handle them.",
                ["Full"] = "Reports cannot be accepted right now. Please ask staff directly.",
                ["NotFound"] = "No online player matches '{0}'.",
                ["Ambiguous"] = "More than one player matches '{0}': {1}. Type more of the name.",
                ["Self"] = "You cannot report yourself.",
                ["Sent"] = "Thank you. Your report #{0} about {1} was sent to the staff.",
                ["AdminUsage"] = "Usage: /reports [page] | /reports close <id>",
                ["ListHeader"] = "Open reports (page {0} of {1}, {2} open):",
                ["ListNone"] = "There are no open reports.",
                ["ListLine"] = "#{0} {1} -> {2}: {3}",
                ["BadId"] = "'{0}' is not a report number.",
                ["NoSuchReport"] = "There is no report #{0}.",
                ["AlreadyClosed"] = "Report #{0} is already closed.",
                ["Closed"] = "Closed report #{0}."
            }, this, "en");
        }

        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
            permission.RegisterPermission(PermAdmin, this);
        }

        private void Loaded()
        {
            try
            {
                _config = Config.ReadObject<PluginConfig>();
                if (_config == null) { throw new InvalidOperationException("The configuration file was empty."); }
            }
            catch (Exception ex)
            {
                PrintWarning("Could not read the configuration, using defaults: " + ex.GetType().Name);
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                LoadDefaultConfig();
                SaveConfig();
            }

            _config.CooldownSeconds = Clamp(_config.CooldownSeconds, 0, 3600);
            _config.MinReason = Clamp(_config.MinReason, 1, 100);
            _config.MaxReason = Clamp(_config.MaxReason, _config.MinReason, 500);
            _config.MaxOpenPerReporter = Clamp(_config.MaxOpenPerReporter, 1, 100);
            _config.MaxOpenTotal = Clamp(_config.MaxOpenTotal, 1, 10000);
            _config.MaxStored = Clamp(_config.MaxStored, 10, 20000);

            try
            {
                _data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            }
            catch (Exception ex)
            {
                PrintError("Could not read the data file. Reports are kept in memory only and the file will NOT be overwritten: " + ex.GetType().Name);
                _data = null;
                _dataSafeToSave = false;
            }

            if (_data == null || _data.Reports == null) { _data = new StoredData(); }
        }

        private void Unload()
        {
            SaveData();
            _lastReport.Clear();
        }

        private void OnServerSave()
        {
            SaveData();
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null) { _lastReport.Remove(player.userID); }
        }

        // ---------------------------------------------------------------- /report

        [ChatCommand("report")]
        private void CmdReport(BasePlayer player, string command, string[] args)
        {
            if (player == null) { return; }

            string id = player.UserIDString;
            if (!permission.UserHasPermission(id, PermUse)) { player.ChatMessage(Msg("NoPermission", id)); return; }

            if (args == null || args.Length < 2 || args[0].Length > 64)
            {
                player.ChatMessage(Msg("ReportUsage", id));
                return;
            }

            // Everything after the name is the reason.
            string reason = Clean(string.Join(" ", args, 1, args.Length - 1));
            if (reason.Length < _config.MinReason || reason.Length > _config.MaxReason)
            {
                player.ChatMessage(Msg("ReasonLength", id, _config.MinReason, _config.MaxReason));
                return;
            }

            DateTime now = DateTime.UtcNow;
            DateTime last;
            if (_lastReport.TryGetValue(player.userID, out last))
            {
                int wait = _config.CooldownSeconds - (int)(now - last).TotalSeconds;
                if (wait > 0) { player.ChatMessage(Msg("Cooldown", id, wait)); return; }
            }

            int openMine = 0;
            int openAll = 0;
            foreach (Report existing in _data.Reports)
            {
                if (existing.Closed) { continue; }

                openAll++;
                if (existing.ReporterId == id) { openMine++; }
            }

            if (openMine >= _config.MaxOpenPerReporter)
            {
                player.ChatMessage(Msg("TooManyOpen", id, openMine));
                return;
            }

            if (openAll >= _config.MaxOpenTotal) { player.ChatMessage(Msg("Full", id)); return; }

            string query = Clean(args[0]);
            List<BasePlayer> matches = FindOnline(query);
            if (matches.Count == 0) { player.ChatMessage(Msg("NotFound", id, query)); return; }

            if (matches.Count > 1) { player.ChatMessage(Msg("Ambiguous", id, query, NameList(matches))); return; }

            BasePlayer target = matches[0];
            if (target.userID == player.userID) { player.ChatMessage(Msg("Self", id)); return; }

            Report report = new Report
            {
                Id = _data.NextId++,
                ReporterId = id,
                ReporterName = Clean(player.displayName),
                TargetId = target.UserIDString,
                TargetName = Clean(target.displayName),
                Reason = reason,
                CreatedUtc = now,
                Closed = false,
                ClosedBy = null
            };

            _data.Reports.Add(report);
            PruneStored();
            SaveData();
            _lastReport[player.userID] = now;

            player.ChatMessage(Msg("Sent", id, report.Id, report.TargetName));
        }

        // ---------------------------------------------------------------- /reports (admin)

        [ChatCommand("reports")]
        private void CmdReports(BasePlayer player, string command, string[] args)
        {
            if (player == null) { return; }

            string id = player.UserIDString;
            if (!permission.UserHasPermission(id, PermAdmin)) { player.ChatMessage(Msg("NoPermission", id)); return; }

            if (args == null || args.Length == 0) { ShowPage(player, 1); return; }

            if (args.Length > 2) { player.ChatMessage(Msg("AdminUsage", id)); return; }

            string action = args[0].ToLowerInvariant();
            int number;
            if (args.Length == 1 && int.TryParse(action, out number)) { ShowPage(player, number); return; }

            if (args.Length != 2 || action != "close") { player.ChatMessage(Msg("AdminUsage", id)); return; }

            int reportId;
            if (!int.TryParse(args[1], out reportId)) { player.ChatMessage(Msg("BadId", id, Clean(args[1]))); return; }

            Report report = _data.Reports.Find(r => r.Id == reportId);
            if (report == null) { player.ChatMessage(Msg("NoSuchReport", id, reportId)); return; }

            if (report.Closed) { player.ChatMessage(Msg("AlreadyClosed", id, report.Id)); return; }

            report.Closed = true;
            report.ClosedBy = id;
            SaveData();
            player.ChatMessage(Msg("Closed", id, report.Id));
        }

        // ---------------------------------------------------------------- helpers

        private void ShowPage(BasePlayer player, int page)
        {
            string id = player.UserIDString;
            List<Report> open = _data.Reports.FindAll(r => !r.Closed);
            if (open.Count == 0) { player.ChatMessage(Msg("ListNone", id)); return; }

            int pages = (open.Count + PageSize - 1) / PageSize;
            page = Clamp(page, 1, pages);
            player.ChatMessage(Msg("ListHeader", id, page, pages, open.Count));

            int start = (page - 1) * PageSize;
            for (int i = start; i < open.Count && i < start + PageSize; i++)
            {
                Report item = open[i];
                string shortReason = item.Reason.Length > 60 ? item.Reason.Substring(0, 60) + "..." : item.Reason;
                player.ChatMessage(Msg("ListLine", id, item.Id, item.ReporterName, item.TargetName, shortReason));
            }
        }

        // Keeps the data file bounded: when too many are stored, drop the oldest CLOSED reports first.
        private void PruneStored()
        {
            while (_data.Reports.Count > _config.MaxStored)
            {
                int index = _data.Reports.FindIndex(r => r.Closed);
                if (index < 0) { break; }

                _data.Reports.RemoveAt(index);
            }
        }

        // Exact name (or id) first, then "contains". Never picks one of several matches.
        private static List<BasePlayer> FindOnline(string query)
        {
            List<BasePlayer> exact = new List<BasePlayer>();
            List<BasePlayer> partial = new List<BasePlayer>();
            if (string.IsNullOrWhiteSpace(query)) { return exact; }

            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate == null || string.IsNullOrEmpty(candidate.displayName)) { continue; }

                if (candidate.UserIDString == query || string.Equals(candidate.displayName, query, StringComparison.OrdinalIgnoreCase))
                {
                    exact.Add(candidate);
                }
                else if (candidate.displayName.IndexOf(query, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    partial.Add(candidate);
                }
            }

            return exact.Count > 0 ? exact : partial;
        }

        private static string NameList(List<BasePlayer> players)
        {
            List<string> names = new List<string>();
            for (int i = 0; i < players.Count && i < 5; i++)
            {
                names.Add(Clean(players[i].displayName));
            }

            return string.Join(", ", names.ToArray());
        }

        // Removes control characters and angle brackets (so players cannot inject chat formatting
        // tags) and trims. Safe to call with null.
        private static string Clean(string text)
        {
            if (string.IsNullOrEmpty(text)) { return string.Empty; }

            StringBuilder builder = new StringBuilder(text.Length);
            foreach (char c in text)
            {
                if (!char.IsControl(c) && c != '<' && c != '>') { builder.Append(c); }
            }

            return builder.ToString().Trim();
        }

        private void SaveData()
        {
            if (_data != null && _dataSafeToSave) { Interface.Oxide.DataFileSystem.WriteObject(DataName, _data); }
        }

        private static int Clamp(int value, int min, int max)
        {
            return Math.Max(min, Math.Min(max, value));
        }

        private string Msg(string key, string userId, params object[] args)
        {
            string text = lang.GetMessage(key, this, userId);
            return args.Length == 0 ? text : string.Format(text, args);
        }
    }
}
