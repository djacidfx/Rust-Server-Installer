[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P26 Administrative dashboard

Level: Advanced · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

AdminDashboard opens a small panel on an administrator's screen. The panel lists the players who are online, a page at a time, and offers three actions per player: send a fixed notice, heal, and kick. Everything a button does is also protected on the server side: each press checks the permissions again, validates the target and writes an audit entry. The project teaches why hiding a button is not access control (see [lesson L078](Academy-L078-Interface-updates-and-cleanup) and [lesson L092](Academy-L092-Secure-commands-and-permissions)).

## Features

- Panel opened with `/admindash`, closed with a button or on plugin unload.
- Paging through online players, with a configurable page size.
- Three actions, each with its own permission rules: notice (needs `admindashboard.use`), heal (`admindashboard.heal`), kick (`admindashboard.kick`).
- Targets are validated: a numeric id, a player who is still online, not yourself, and not another dashboard user.
- A short delay between actions per administrator to ignore button spam.
- An audit log kept in a data file, limited to a configurable number of entries and mirrored to the server console.
- Player-facing text through the Lang API.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/admindash` | Players with `admindashboard.use` | Opens the dashboard on page 1. |
| `admindash_close` | Players with the panel open | Closes the panel. Used by the Close button. |
| `admindash_page <number>` | `admindashboard.use` | Shows another page. Used by Previous and Next. |
| `admindash_notice <steamid>` | `admindashboard.use` | Sends the configured notice to that player. |
| `admindash_heal <steamid>` | `admindashboard.heal` (and `use`) | Adds the configured health amount. |
| `admindash_kick <steamid>` | `admindashboard.kick` (and `use`) | Kicks the player with the configured reason. |

The `admindash_*` commands are what the buttons run. They are ordinary console commands, so a client can type them without seeing a button; the handlers therefore perform the checks themselves.

## Permissions

| Permission | Purpose |
| --- | --- |
| `admindashboard.use` | Open the dashboard, change pages, send notices. Holders cannot be targeted by actions. |
| `admindashboard.heal` | Use the Heal action. |
| `admindashboard.kick` | Use the Kick action. |

## Configuration

The file is `oxide/config/AdminDashboard.json` (Carbon: `carbon/configs/AdminDashboard.json`).

```json
{
  "Players per page": 8,
  "Seconds between actions": 1.0,
  "Heal amount": 25.0,
  "Kick reason": "Removed by an administrator",
  "Notice text": "An administrator would like your attention. Please check the server rules.",
  "Audit entries to keep": 200
}
```

| Setting | Meaning |
| --- | --- |
| `Players per page` | Rows shown at once. Values outside 1 to 12 are corrected when loaded. |
| `Seconds between actions` | Minimum wait between two actions by the same administrator. |
| `Heal amount` | Health added by Heal, corrected to 1 to 100. The result never exceeds maximum health. |
| `Kick reason` | Text the kicked player sees. |
| `Notice text` | Fixed message sent by Notice. A fixed text avoids free-text input and its validation. |
| `Audit entries to keep` | Oldest entries are dropped beyond this number (10 to 1000). |

If the configuration file contains malformed JSON the plugin logs a warning, runs with defaults in memory and does not overwrite the file. If the audit file cannot be read, the three actions are refused (and the file is left untouched) until you fix or move it and reload, so that no action goes unrecorded.

The audit file is `oxide/data/AdminDashboard_Audit.json` (Carbon: `carbon/data/`). It stores administrator and target names and Steam ids, which is personal data: keep it private and delete it when you no longer need it (see [lesson L093](Academy-L093-Credentials-and-player-privacy)). A sample is in `AdminDashboard.data.example.json`.

## Dependencies

None.

## Installation

1. Copy `AdminDashboard.cs` into the plugins folder. Oxide: `oxide/plugins` (Windows `<server>\oxide\plugins`, Ubuntu `<server>/oxide/plugins`). Carbon: `carbon/plugins` (Windows `<server>\carbon\plugins`, Ubuntu `<server>/carbon/plugins`).
2. The server compiles the file and loads it. Watch the console for errors; the first start writes the configuration file.
3. Grant permissions. Oxide: `oxide.grant user <name or id> admindashboard.use`, and `admindashboard.kick` or `admindashboard.heal` as wanted (or `oxide.grant group admin ...`). Carbon: the same with `c.grant`.
4. Reload after editing the configuration. Oxide: `oxide.reload AdminDashboard`. Carbon: `c.reload AdminDashboard`.
5. In game, type `/admindash`.

## Customization

- Change `Players per page` for a taller or shorter list.
- Rewrite `Notice text` for your server.
- Add a language by creating `oxide/lang/<code>/AdminDashboard.json` with the same keys.
- Add an action: copy the `CcHeal` pattern (a new permission, a console command, a case in `RunAction`, a button in `ShowPanel`).
- Change panel colors and anchors in `ShowPanel`.

## Expected behavior

If the plugin loads, a player holding `admindashboard.use` who types `/admindash` should see a dark panel with the online players. Pressing Notice should send the fixed text to that player and add an audit entry. Heal and Kick buttons appear only when you hold their permissions, and pressing them without the permission (for example by typing the command in the F1 console) should show a refusal. Reloading the plugin should remove an open panel.

## Known limitations

- The list is a snapshot when the panel is built. It does not refresh by itself; use the page buttons or perform an action.
- The audit file is rewritten on every action, which is fine for a few actions per minute but is not a database.
- Other administrators holding `admindashboard.use` cannot be targeted. This is deliberate and cannot be configured without editing the code.
- Offline and sleeping players are not listed.
- Panel layout is fixed fractions of the screen; it has not been checked on every resolution.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here:

- `arg.Player()`, `arg.Args` and `arg.ReplyWith(...)` on `ConsoleSystem.Arg` are not confirmed by the Oxide or Carbon documentation; the first two are isolated in `GetCaller` and `FirstArg`.
- `BasePlayer.Kick(string)`, `health` and `MaxHealth()` exist as used (isolated in `RunAction` and `HealPlayer`).
- Nested initialisers such as `Image = { Color = ... }` and `CuiPanel.CursorEnabled` behave as in the Oxide guide.
- Carbon timer and CUI behaviour on unload is not verified; `Unload` destroys the panel explicitly.


## Source files

### AdminDashboard.config.example.json

```json
{
  "Players per page": 8,
  "Seconds between actions": 1.0,
  "Heal amount": 25.0,
  "Kick reason": "Removed by an administrator",
  "Notice text": "An administrator would like your attention. Please check the server rules.",
  "Audit entries to keep": 200
}
```

### AdminDashboard.cs

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// AdminDashboard - Rust Plugin Academy project P26 (advanced).
// A permission-gated panel that lists online players and offers three safe actions
// (send a notice, heal, kick). Every button press re-checks permissions, and every
// action is written to a bounded audit log.
//
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an unofficial community project and is not affiliated with Facepunch Studios.
// Game members (BasePlayer.Kick, health, MaxHealth, activePlayerList) come from the game's own
// assemblies: confirm their names in your IDE.

using System;
using System.Collections.Generic;
using System.Globalization;
using Newtonsoft.Json;
using Oxide.Core;
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("Admin Dashboard", "WildCat Studio", "1.0.0")]
    [Description("Permission-gated player list with a few safe admin actions and an audit log.")]
    public class AdminDashboard : RustPlugin
    {
        #region Constants
        private const string PermUse = "admindashboard.use";
        private const string PermKick = "admindashboard.kick";
        private const string PermHeal = "admindashboard.heal";
        private const string RootName = "AdminDashboard.Root";
        private const string AuditFile = "AdminDashboard_Audit";
        #endregion

        #region State
        private Configuration config;
        private AuditData audit;
        // Which page each open panel shows. Key: admin's userID. Removed on close and disconnect.
        private readonly Dictionary<ulong, int> openPages = new Dictionary<ulong, int>();
        // Last action time per admin, used to ignore button spam.
        private readonly Dictionary<ulong, float> lastAction = new Dictionary<ulong, float>();
        #endregion

        #region Configuration
        private class Configuration
        {
            // CUSTOMIZE: how many players one page shows (clamped to 1-12 when loaded).
            [JsonProperty("Players per page")]
            public int PlayersPerPage = 8;

            // CUSTOMIZE: seconds an admin must wait between two actions.
            [JsonProperty("Seconds between actions")]
            public float ActionDelaySeconds = 1f;

            // CUSTOMIZE: health points added by the Heal button.
            [JsonProperty("Heal amount")]
            public float HealAmount = 25f;

            // CUSTOMIZE: reason shown to a kicked player.
            [JsonProperty("Kick reason")]
            public string KickReason = "Removed by an administrator";

            // CUSTOMIZE: text sent by the Notice button. Fixed text means no free typing to validate.
            [JsonProperty("Notice text")]
            public string NoticeText = "An administrator would like your attention. Please check the server rules.";

            // CUSTOMIZE: audit entries kept in the data file (older ones are dropped).
            [JsonProperty("Audit entries to keep")]
            public int AuditEntriesToKeep = 200;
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
            config.PlayersPerPage = Mathf.Clamp(config.PlayersPerPage, 1, 12);
            config.ActionDelaySeconds = Mathf.Max(0f, config.ActionDelaySeconds);
            config.HealAmount = Mathf.Clamp(config.HealAmount, 1f, 100f);
            config.AuditEntriesToKeep = Mathf.Clamp(config.AuditEntriesToKeep, 10, 1000);
            if (readable) SaveConfig(); // never overwrite a file we could not read, so the owner can fix it
        }

        protected override void SaveConfig() => Config.WriteObject(config, true);
        #endregion

        #region Data
        private class AuditData
        {
            public List<AuditEntry> Entries = new List<AuditEntry>();
        }

        private class AuditEntry
        {
            public string TimeUtc;
            public string AdminId;
            public string AdminName;
            public string Action;
            public string TargetId;
            public string TargetName;
        }

        // False when the audit file could not be read. Then nothing is written (the damaged file is kept
        // for the owner to fix) and the actions are refused, because an action must never go unrecorded.
        private bool auditUsable = true;

        private void LoadAudit()
        {
            try { audit = Interface.Oxide.DataFileSystem.ReadObject<AuditData>(AuditFile); }
            catch (Exception ex)
            {
                auditUsable = false;
                audit = null;
                PrintError($"Audit file unreadable. Actions are disabled until it is fixed or moved, then reload: {ex.GetType().Name}");
            }
            if (audit == null || audit.Entries == null) audit = new AuditData();
        }

        private void SaveAudit()
        {
            if (auditUsable) Interface.Oxide.DataFileSystem.WriteObject(AuditFile, audit);
        }

        private void WriteAudit(BasePlayer admin, string action, BasePlayer target)
        {
            audit.Entries.Add(new AuditEntry
            {
                TimeUtc = DateTime.UtcNow.ToString("u", CultureInfo.InvariantCulture),
                AdminId = admin.UserIDString,
                AdminName = admin.displayName,
                Action = action,
                TargetId = target.UserIDString,
                TargetName = target.displayName
            });
            int extra = audit.Entries.Count - config.AuditEntriesToKeep;
            if (extra > 0) audit.Entries.RemoveRange(0, extra);
            SaveAudit();
            Puts($"AUDIT {admin.displayName} ({admin.UserIDString}) {action} {target.displayName} ({target.UserIDString})");
        }
        #endregion

        #region Localization
        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to do that.",
                ["PlayersOnly"] = "This command can only be used by a player.",
                ["TargetGone"] = "That player is no longer online.",
                ["BadTarget"] = "Invalid player.",
                ["NotSelf"] = "You cannot use that action on yourself.",
                ["Protected"] = "That player is a dashboard user and cannot be targeted.",
                ["TooFast"] = "Please wait a moment between actions.",
                ["AuditUnavailable"] = "Actions are disabled because the audit log could not be read. Tell the server owner.",
                ["Done"] = "{0}: {1}",
                ["Title"] = "Admin dashboard",
                ["Close"] = "Close",
                ["Prev"] = "Previous",
                ["Next"] = "Next",
                ["Notice"] = "Notice",
                ["Heal"] = "Heal",
                ["Kick"] = "Kick",
                ["Empty"] = "No players online.",
                ["PageInfo"] = "Page {0} of {1}",
                ["LastAction"] = "Last action: {0}"
            }, this, "en");
        }

        private string Msg(string key, string userId = null, params object[] args)
        {
            string text = lang.GetMessage(key, this, userId);
            return args == null || args.Length == 0 ? text : string.Format(text, args);
        }
        #endregion

        #region Lifecycle
        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
            permission.RegisterPermission(PermKick, this);
            permission.RegisterPermission(PermHeal, this);
        }

        private void Loaded()
        {
            LoadConfiguration();
            LoadAudit();
        }

        private void Unload()
        {
            // Remove every panel we may have sent, so a reload never leaves a stuck screen.
            foreach (BasePlayer player in BasePlayer.activePlayerList)
                if (player != null) CuiHelper.DestroyUi(player, RootName);
            openPages.Clear();
            lastAction.Clear();
            if (audit != null) SaveAudit();
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            openPages.Remove(player.userID);
            lastAction.Remove(player.userID);
        }
        #endregion

        #region Helpers
        private bool Allowed(BasePlayer player, string perm)
        {
            return player != null && permission.UserHasPermission(player.UserIDString, perm);
        }

        // UNVERIFIED: arg.Player() is the usual way to get the sender of a console command, but it is
        // not confirmed by the Oxide or Carbon documentation. Confirm in your IDE.
        private BasePlayer GetCaller(ConsoleSystem.Arg arg)
        {
            return arg == null ? null : arg.Player();
        }

        // UNVERIFIED: arg.Args is the string[] of words after the command name. Confirm in your IDE.
        private string FirstArg(ConsoleSystem.Arg arg)
        {
            string[] args = arg.Args;
            return args != null && args.Length > 0 ? args[0] : null;
        }

        private BasePlayer FindOnline(string idText)
        {
            ulong id;
            if (string.IsNullOrEmpty(idText) || !ulong.TryParse(idText, out id)) return null;
            foreach (BasePlayer p in BasePlayer.activePlayerList)
                if (p != null && p.userID == id) return p;
            return null;
        }

        // Keeps names safe inside the UI: removes rich-text brackets and limits the length.
        private static string CleanName(string name)
        {
            if (string.IsNullOrEmpty(name)) return "?";
            name = name.Replace("<", string.Empty).Replace(">", string.Empty);
            return name.Length > 24 ? name.Substring(0, 24) : name;
        }

        private List<BasePlayer> ListedPlayers()
        {
            var list = new List<BasePlayer>();
            foreach (BasePlayer p in BasePlayer.activePlayerList)
                if (p != null && p.IsConnected) list.Add(p);
            return list;
        }

        private bool TooFast(BasePlayer admin)
        {
            float now = Time.realtimeSinceStartup, last;
            if (lastAction.TryGetValue(admin.userID, out last) && now - last < config.ActionDelaySeconds) return true;
            lastAction[admin.userID] = now;
            return false;
        }
        #endregion

        #region Commands
        [ChatCommand("admindash")]
        private void CmdOpen(BasePlayer player, string command, string[] args)
        {
            if (!Allowed(player, PermUse)) { player.ChatMessage(Msg("NoPermission", player.UserIDString)); return; }
            ShowPanel(player, 0);
        }

        [ConsoleCommand("admindash_close")]
        private void CcClose(ConsoleSystem.Arg arg)
        {
            BasePlayer admin = GetCaller(arg);
            if (admin == null) return;
            CuiHelper.DestroyUi(admin, RootName);
            openPages.Remove(admin.userID);
        }

        [ConsoleCommand("admindash_page")]
        private void CcPage(ConsoleSystem.Arg arg)
        {
            BasePlayer admin = GetCaller(arg);
            if (admin == null || !Allowed(admin, PermUse)) return; // re-check: buttons are only console commands
            int page;
            if (!int.TryParse(FirstArg(arg), out page)) return;
            ShowPanel(admin, page);
        }

        [ConsoleCommand("admindash_notice")]
        private void CcNotice(ConsoleSystem.Arg arg) { RunAction(arg, "notice", PermUse); }

        [ConsoleCommand("admindash_heal")]
        private void CcHeal(ConsoleSystem.Arg arg) { RunAction(arg, "heal", PermHeal); }

        [ConsoleCommand("admindash_kick")]
        private void CcKick(ConsoleSystem.Arg arg) { RunAction(arg, "kick", PermKick); }

        private void RunAction(ConsoleSystem.Arg arg, string action, string neededPerm)
        {
            BasePlayer admin = GetCaller(arg);
            if (admin == null) { arg.ReplyWith(Msg("PlayersOnly")); return; }
            // Re-check everything on every press; never trust that the button was hidden.
            if (!Allowed(admin, PermUse) || !Allowed(admin, neededPerm))
            {
                admin.ChatMessage(Msg("NoPermission", admin.UserIDString));
                return;
            }
            if (!auditUsable) { admin.ChatMessage(Msg("AuditUnavailable", admin.UserIDString)); return; }
            if (TooFast(admin)) { admin.ChatMessage(Msg("TooFast", admin.UserIDString)); return; }

            string idText = FirstArg(arg);
            ulong parsed;
            if (!ulong.TryParse(idText, out parsed)) { admin.ChatMessage(Msg("BadTarget", admin.UserIDString)); return; }
            BasePlayer target = FindOnline(idText);
            if (target == null) { admin.ChatMessage(Msg("TargetGone", admin.UserIDString)); ShowPanel(admin, CurrentPage(admin)); return; }
            if (target == admin) { admin.ChatMessage(Msg("NotSelf", admin.UserIDString)); return; }
            if (Allowed(target, PermUse)) { admin.ChatMessage(Msg("Protected", admin.UserIDString)); return; }

            switch (action)
            {
                case "notice": target.ChatMessage(config.NoticeText); break;
                case "heal": HealPlayer(target, config.HealAmount); break;
                case "kick": target.Kick(config.KickReason); break; // UNVERIFIED: BasePlayer.Kick(string); confirm in your IDE
                default: return;
            }
            WriteAudit(admin, action, target);
            admin.ChatMessage(Msg("Done", admin.UserIDString, action, CleanName(target.displayName)));
            ShowPanel(admin, CurrentPage(admin));
        }

        // UNVERIFIED: health (get/set) and MaxHealth() appear in Oxide's own source; confirm in your IDE.
        private void HealPlayer(BasePlayer target, float amount)
        {
            target.health = Mathf.Min(target.health + amount, target.MaxHealth());
        }

        private int CurrentPage(BasePlayer admin)
        {
            int page;
            return openPages.TryGetValue(admin.userID, out page) ? page : 0;
        }
        #endregion

        #region UI
        private static string Pos(float x, float y)
        {
            return x.ToString("0.###", CultureInfo.InvariantCulture) + " " + y.ToString("0.###", CultureInfo.InvariantCulture);
        }

        private void ShowPanel(BasePlayer admin, int page)
        {
            if (admin == null || !admin.IsConnected) return;
            string uid = admin.UserIDString;
            List<BasePlayer> players = ListedPlayers();
            int perPage = config.PlayersPerPage;
            int pages = Math.Max(1, (players.Count + perPage - 1) / perPage);
            page = Mathf.Clamp(page, 0, pages - 1);
            openPages[admin.userID] = page;

            CuiHelper.DestroyUi(admin, RootName); // never stack panels
            var c = new CuiElementContainer();
            // Nested initialisers (Image = { ... }) match the Oxide basic-cui guide style.
            c.Add(new CuiPanel
            {
                Image = { Color = "0.08 0.09 0.11 0.96" },
                RectTransform = { AnchorMin = "0.25 0.12", AnchorMax = "0.75 0.88" },
                CursorEnabled = true
            }, "Overlay", RootName);

            AddLabel(c, Msg("Title", uid), 18, "0.03 0.91", "0.7 0.99", TextAnchor.MiddleLeft);
            AddButton(c, Msg("Close", uid), "admindash_close", "0.6 0.2 0.2 1", "0.84 0.92", "0.97 0.98");

            if (players.Count == 0) AddLabel(c, Msg("Empty", uid), 14, "0.03 0.5", "0.97 0.6", TextAnchor.MiddleCenter);

            float rowHeight = 0.74f / perPage;
            int start = page * perPage;
            for (int i = 0; i < perPage && start + i < players.Count; i++)
            {
                BasePlayer p = players[start + i];
                float top = 0.88f - i * rowHeight;
                float bottom = top - rowHeight + 0.01f;
                AddLabel(c, CleanName(p.displayName), 13, Pos(0.03f, bottom), Pos(0.55f, top), TextAnchor.MiddleLeft);
                string id = p.UserIDString;
                // Hiding a button is only a convenience. The handlers above re-check permissions.
                AddButton(c, Msg("Notice", uid), "admindash_notice " + id, "0.2 0.35 0.55 1", Pos(0.56f, bottom), Pos(0.69f, top));
                if (Allowed(admin, PermHeal))
                    AddButton(c, Msg("Heal", uid), "admindash_heal " + id, "0.2 0.5 0.3 1", Pos(0.70f, bottom), Pos(0.83f, top));
                if (Allowed(admin, PermKick))
                    AddButton(c, Msg("Kick", uid), "admindash_kick " + id, "0.6 0.2 0.2 1", Pos(0.84f, bottom), Pos(0.97f, top));
            }

            AddButton(c, Msg("Prev", uid), "admindash_page " + (page - 1), "0.25 0.25 0.3 1", "0.03 0.03", "0.2 0.09");
            AddLabel(c, Msg("PageInfo", uid, page + 1, pages), 12, "0.22 0.03", "0.4 0.09", TextAnchor.MiddleCenter);
            AddButton(c, Msg("Next", uid), "admindash_page " + (page + 1), "0.25 0.25 0.3 1", "0.42 0.03", "0.59 0.09");
            if (audit.Entries.Count > 0)
            {
                AuditEntry last = audit.Entries[audit.Entries.Count - 1];
                string text = Msg("LastAction", uid, last.Action + " " + CleanName(last.TargetName));
                AddLabel(c, text, 11, "0.6 0.03", "0.97 0.09", TextAnchor.MiddleRight);
            }
            CuiHelper.AddUi(admin, c);
        }

        private void AddLabel(CuiElementContainer c, string text, int size, string min, string max, TextAnchor align)
        {
            c.Add(new CuiLabel
            {
                Text = { Text = text, FontSize = size, Align = align, Color = "1 1 1 1" },
                RectTransform = { AnchorMin = min, AnchorMax = max }
            }, RootName);
        }

        private void AddButton(CuiElementContainer c, string text, string command, string color, string min, string max)
        {
            c.Add(new CuiButton
            {
                Button = { Command = command, Color = color },
                RectTransform = { AnchorMin = min, AnchorMax = max },
                Text = { Text = text, FontSize = 12, Align = TextAnchor.MiddleCenter, Color = "1 1 1 1" }
            }, RootName);
        }
        #endregion
    }
}
```

### AdminDashboard.data.example.json

```json
{
  "Entries": [
    {
      "TimeUtc": "2026-12-15 18:04:11Z",
      "AdminId": "76561198000000001",
      "AdminName": "ExampleAdmin",
      "Action": "notice",
      "TargetId": "76561198000000002",
      "TargetName": "ExamplePlayer"
    }
  ]
}
```

Repository folder: [academy/projects/P26-AdminDashboard](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P26-AdminDashboard)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
