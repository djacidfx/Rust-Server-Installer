// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// EventScheduler - Rust Plugin Academy project P28 (advanced).
// Announces configured server events at a time of day or on a repeating interval, with an optional
// warning some minutes before a timed event. Uses timers that are destroyed on unload.
// After a reload it never "catches up": events whose time already passed today are marked as done
// at start, so a reload cannot flood the chat with old announcements.
//
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an unofficial community project and is not affiliated with Facepunch Studios.

using System;
using System.Collections.Generic;
using System.Globalization;
using Newtonsoft.Json;
using Oxide.Core;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("Event Scheduler", "WildCat Studio", "1.0.0")]
    [Description("Announces scheduled events by time of day or interval, without catch-up after a reload.")]
    public class EventScheduler : RustPlugin
    {
        private const string PermAdmin = "eventscheduler.admin";
        private const string TypeTime = "time";
        private const string TypeInterval = "interval";
        private const float CheckSeconds = 15f;                 // how often time-of-day events are checked
        private static readonly TimeSpan Window = TimeSpan.FromMinutes(2); // how late an event may still fire

        private Configuration config;
        private readonly List<Schedule> schedules = new List<Schedule>();
        private Timer checkTimer;

        #region Configuration
        private class ScheduleEntry
        {
            [JsonProperty("Name")]
            public string Name = "Event";

            [JsonProperty("Enabled")]
            public bool Enabled = true;

            [JsonProperty("Type (time or interval)")]
            public string Type = TypeTime;

            // CUSTOMIZE: 24-hour clock in the server's local time (or UTC, see the setting below).
            [JsonProperty("Time of day (HH:mm)")]
            public string TimeOfDay = "20:00";

            [JsonProperty("Interval minutes")]
            public int IntervalMinutes = 30;

            [JsonProperty("Warning minutes before (time type only, 0 = none)")]
            public int WarnMinutes = 0;

            [JsonProperty("Announcement text")]
            public string Text = "An event is starting now.";

            [JsonProperty("Warning text ({0} = minutes)")]
            public string WarnText = "An event starts in {0} minutes.";
        }

        private class Configuration
        {
            [JsonProperty("Use UTC instead of the server clock")]
            public bool UseUtc = false;

            // CUSTOMIZE: add, remove or change entries. Defaults are replaced, not appended, on load.
            [JsonProperty("Events", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<ScheduleEntry> Events = new List<ScheduleEntry>
            {
                new ScheduleEntry
                {
                    Name = "Respect reminder", Type = TypeInterval, IntervalMinutes = 30,
                    Text = "Reminder: please be respectful to other players."
                },
                new ScheduleEntry
                {
                    Name = "Evening event", Type = TypeTime, TimeOfDay = "20:00", WarnMinutes = 10,
                    Text = "The evening event starts now!",
                    WarnText = "The evening event starts in {0} minutes."
                }
            };
        }

        protected override void LoadDefaultConfig() => config = new Configuration();

        private void LoadConfiguration()
        {
            bool readable = true;
            try { config = Config.ReadObject<Configuration>(); }
            catch (Exception ex)
            {
                readable = false;
                config = null;
                PrintWarning($"Configuration unreadable, using defaults in memory and leaving the file as it is: {ex.GetType().Name}");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
            }
            if (config == null) { config = new Configuration(); readable = false; }
            if (config.Events == null) config.Events = new List<ScheduleEntry>();
            if (readable) SaveConfig(); // never overwrite a file we could not read
        }

        protected override void SaveConfig() => Config.WriteObject(config, true);
        #endregion

        #region Runtime schedule
        // Parsed, validated form of one configuration entry plus its in-memory progress.
        private class Schedule
        {
            public ScheduleEntry Entry;
            public bool IsTime;
            public TimeSpan At;
            public TimeSpan WarnAt = TimeSpan.MinValue;   // MinValue means "no warning"
            public DateTime FiredDate = DateTime.MinValue;
            public DateTime WarnedDate = DateTime.MinValue;
            public Timer IntervalTimer;
        }
        #endregion

        #region Localization
        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to do that.",
                ["Usage"] = "Usage: /schedule list, or /schedule fire <name>",
                ["Header"] = "Scheduled events:",
                ["Line"] = "{0}: {1}",
                ["EveryMinutes"] = "every {0} minutes",
                ["DailyAt"] = "daily at {0}",
                ["NoEvents"] = "No events are active.",
                ["NotFound"] = "No active event has that name.",
                ["Fired"] = "Event announced: {0}"
            }, this, "en");
        }

        private string Msg(string key, string userId, params object[] args)
        {
            string text = lang.GetMessage(key, this, userId);
            return args == null || args.Length == 0 ? text : string.Format(text, args);
        }
        #endregion

        #region Lifecycle
        private void Init()
        {
            permission.RegisterPermission(PermAdmin, this);
        }

        private void Loaded()
        {
            LoadConfiguration();
        }

        private void OnServerInitialized(bool initial)
        {
            BuildSchedules();
            checkTimer = timer.Every(CheckSeconds, CheckTimedEvents);
        }

        private void Unload()
        {
            DestroyTimers();
        }

        private void DestroyTimers()
        {
            if (checkTimer != null) { checkTimer.Destroy(); checkTimer = null; }
            foreach (Schedule s in schedules)
            {
                if (s.IntervalTimer != null) { s.IntervalTimer.Destroy(); s.IntervalTimer = null; }
            }
            schedules.Clear();
        }

        private DateTime Now() => config.UseUtc ? DateTime.UtcNow : DateTime.Now;

        private void BuildSchedules()
        {
            DateTime now = Now();
            foreach (ScheduleEntry entry in config.Events)
            {
                if (entry == null || !entry.Enabled || string.IsNullOrWhiteSpace(entry.Name)) continue;
                var s = new Schedule { Entry = entry };

                if (string.Equals(entry.Type, TypeInterval, StringComparison.OrdinalIgnoreCase))
                {
                    int minutes = Mathf.Clamp(entry.IntervalMinutes, 1, 1440);
                    Schedule captured = s; // each timer needs its own variable
                    // The first announcement comes after one full interval: nothing fires at load.
                    s.IntervalTimer = timer.Every(minutes * 60f, () => Fire(captured, false));
                }
                else if (string.Equals(entry.Type, TypeTime, StringComparison.OrdinalIgnoreCase))
                {
                    TimeSpan at;
                    if (!TimeSpan.TryParseExact(entry.TimeOfDay, @"hh\:mm", CultureInfo.InvariantCulture, out at))
                    {
                        PrintWarning($"Event '{entry.Name}' skipped: '{entry.TimeOfDay}' is not a time like 20:00.");
                        continue;
                    }
                    s.IsTime = true;
                    s.At = at;
                    int warn = Mathf.Clamp(entry.WarnMinutes, 0, 120);
                    if (warn > 0 && at >= TimeSpan.FromMinutes(warn)) s.WarnAt = at - TimeSpan.FromMinutes(warn);
                    // No catch-up: anything whose time has already begun today counts as done.
                    if (now.TimeOfDay >= at) s.FiredDate = now.Date;
                    if (s.WarnAt != TimeSpan.MinValue && now.TimeOfDay >= s.WarnAt) s.WarnedDate = now.Date;
                }
                else
                {
                    PrintWarning($"Event '{entry.Name}' skipped: type must be 'time' or 'interval'.");
                    continue;
                }
                schedules.Add(s);
            }
            Puts($"EventScheduler active with {schedules.Count} event(s).");
        }
        #endregion

        #region Firing
        private static bool InWindow(TimeSpan current, TimeSpan start)
        {
            return current >= start && current < start + Window;
        }

        private void CheckTimedEvents()
        {
            DateTime now = Now();
            foreach (Schedule s in schedules)
            {
                if (!s.IsTime) continue;
                if (s.WarnAt != TimeSpan.MinValue && s.WarnedDate != now.Date && InWindow(now.TimeOfDay, s.WarnAt))
                {
                    s.WarnedDate = now.Date;
                    Fire(s, true);
                }
                if (s.FiredDate != now.Date && InWindow(now.TimeOfDay, s.At))
                {
                    s.FiredDate = now.Date;
                    Fire(s, false);
                }
            }
        }

        private void Fire(Schedule s, bool warning)
        {
            string text = warning ? SafeFormat(s.Entry.WarnText, s.Entry.WarnMinutes) : s.Entry.Text;
            Announce(text);
            if (!warning) NotifyOtherPlugins(s.Entry.Name);
        }

        private static string SafeFormat(string template, int minutes)
        {
            try { return string.Format(template ?? string.Empty, minutes); }
            catch (FormatException) { return template; }
        }

        private void Announce(string text)
        {
            if (string.IsNullOrWhiteSpace(text)) return;
            bool anyone = false;
            foreach (BasePlayer p in BasePlayer.activePlayerList)
            {
                if (p == null || !p.IsConnected) continue; // skip players who disconnected meanwhile
                p.ChatMessage(text);
                anyone = true;
            }
            if (anyone) Puts("Announced: " + text);
        }

        // UNVERIFIED: Interface.CallHook is how Oxide's own source raises hooks; the exact
        // spelling for plugins (Interface.CallHook vs Interface.Oxide.CallHook) needs confirming in your IDE.
        // Other plugins may implement: void OnScheduledEventStarted(string eventName)
        private void NotifyOtherPlugins(string eventName)
        {
            Interface.CallHook("OnScheduledEventStarted", eventName);
        }
        #endregion

        #region Commands
        [ChatCommand("schedule")]
        private void CmdSchedule(BasePlayer player, string command, string[] args)
        {
            string uid = player.UserIDString;
            if (!permission.UserHasPermission(uid, PermAdmin)) { player.ChatMessage(Msg("NoPermission", uid)); return; }
            if (args == null || args.Length == 0) { player.ChatMessage(Msg("Usage", uid)); return; }

            switch (args[0].ToLowerInvariant())
            {
                case "list":
                    if (schedules.Count == 0) { player.ChatMessage(Msg("NoEvents", uid)); return; }
                    player.ChatMessage(Msg("Header", uid));
                    foreach (Schedule s in schedules)
                    {
                        string timing = s.IsTime
                            ? Msg("DailyAt", uid, s.Entry.TimeOfDay)
                            : Msg("EveryMinutes", uid, Mathf.Clamp(s.Entry.IntervalMinutes, 1, 1440));
                        player.ChatMessage(Msg("Line", uid, s.Entry.Name, timing));
                    }
                    break;
                case "fire":
                    if (args.Length < 2) { player.ChatMessage(Msg("Usage", uid)); return; }
                    string wanted = string.Join(" ", args, 1, args.Length - 1);
                    Schedule match = null;
                    foreach (Schedule s in schedules)
                        if (string.Equals(s.Entry.Name, wanted, StringComparison.OrdinalIgnoreCase)) { match = s; break; }
                    if (match == null) { player.ChatMessage(Msg("NotFound", uid)); return; }
                    Fire(match, false); // manual test; does not change the schedule
                    player.ChatMessage(Msg("Fired", uid, match.Entry.Name));
                    break;
                default:
                    player.ChatMessage(Msg("Usage", uid));
                    break;
            }
        }
        #endregion
    }
}
