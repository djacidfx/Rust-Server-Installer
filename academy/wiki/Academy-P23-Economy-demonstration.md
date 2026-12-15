[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P23 Economy demonstration

Level: Advanced · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

EconomyDemo is a teaching economy: every player has a balance of "points", players can pay each other, and admins can give, take or set points. All changes go through two small methods so the rules live in one place. Every change is written to an audit log, and the whole state is saved to a data file. It does not use or provide any third-party economy API.

The goal is to show how to keep a ledger consistent: validate first, change second, record always, and refuse to run rather than overwrite a damaged file.

## Features

- Lazy account opening with a configurable starting balance.
- Transfers that validate everything before changing any balance, so a payment either happens completely or not at all.
- Balances can never become negative and can never exceed a configured maximum (overflow-safe).
- Amounts are parsed with digits only, so `-5`, `1e9`, `+3` and huge numbers are rejected.
- Per-player payment spacing to limit spam.
- Audit log with an incrementing id, UTC time, type, parties, amount and balances after the change, trimmed to a configured length.
- Saves on a timer, on `OnServerSave` and on unload; writes only when something changed.
- If the data file is malformed the economy switches itself off and does not overwrite the file.
- Messages in the Oxide lang system.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/points` | Players with `economydemo.use` | Shows your balance. |
| `/pay <player> <amount>` | Players with `economydemo.use` | Pays points to an online player (name or unique part of a name). |
| `/pointsadmin give <player or SteamID> <amount>` | Players with `economydemo.admin` | Adds points to an account. |
| `/pointsadmin take <player or SteamID> <amount>` | Players with `economydemo.admin` | Removes points; refuses if the balance is too low. |
| `/pointsadmin set <player or SteamID> <amount>` | Players with `economydemo.admin` | Sets the balance (0 or more). |
| `/pointsadmin log [count]` | Players with `economydemo.admin` | Shows the last 1 to 10 audit entries (default 5). |

A SteamID must be 17 digits and must already have an account.

## Permissions

| Permission | Purpose |
| --- | --- |
| `economydemo.use` | `/points` and `/pay`. |
| `economydemo.admin` | `/pointsadmin`. Checked on every use. Give it to staff only. |

## Configuration

The file `oxide/config/EconomyDemo.json` (Carbon: `carbon/configs/EconomyDemo.json`) is created on first load. Values are corrected when loaded (for example the starting balance cannot exceed the maximum balance).

| Setting | Meaning |
| --- | --- |
| `Currency name` | Word shown in messages (up to 20 characters). |
| `Starting balance` | Points a new account receives. |
| `Maximum balance` | Upper limit for any account. |
| `Minimum transfer` / `Maximum transfer` | Allowed size of one `/pay`. |
| `Seconds between payments` | Minimum gap between two `/pay` commands by one player (0 to 600). |
| `Save interval (seconds)` | How often pending changes are written (10 to 3600). |
| `Maximum audit entries kept` | Oldest entries are dropped beyond this (50 to 20000). |

Default file:

**EconomyDemo.config.json** (complete file)

```json
{
  "Currency name": "points",
  "Starting balance": 100,
  "Maximum balance": 1000000000,
  "Minimum transfer": 1,
  "Maximum transfer": 100000,
  "Seconds between payments": 3,
  "Save interval (seconds)": 120,
  "Maximum audit entries kept": 1000
}
```

Data is stored in `oxide/data/EconomyDemo.json` (Carbon: `carbon/data/EconomyDemo.json`); see `EconomyDemo.data.example.json` for its shape.

## Dependencies

None. No other plugin is required or called.

## Installation

1. Copy `EconomyDemo.cs` into the plugin folder (plugins hot-load).
   - Oxide, Windows: `<server>\oxide\plugins\`
   - Oxide, Ubuntu: `<server>/oxide/plugins/`
   - Carbon, Windows: `<server>\carbon\plugins\`
   - Carbon, Ubuntu: `<server>/carbon/plugins/`
2. Check the console for compile errors.
3. Grant permissions. Oxide: `oxide.grant group default economydemo.use` and `oxide.grant group admin economydemo.admin`. Carbon: `c.grant group default economydemo.use` and `c.grant group admin economydemo.admin`.
4. Reload after editing: Oxide `oxide.reload EconomyDemo`, Carbon `c.reload EconomyDemo`.
5. Back up the data file before editing it by hand, and stop or reload the plugin first so it does not overwrite your edit.

## Customization

- Change `Currency name` and the lang file to rename the currency.
- Add a transfer fee: compute the fee inside `TryTransfer`, subtract amount plus fee from the payer, credit only the amount, and record the fee in the audit entry.
- Add earn rules (for example a reward per kill) by calling `TryAdjust` from your own hook; keep every money change inside the two ledger methods.
- Raise `Maximum audit entries kept` if you need a longer history, or export the log before it is trimmed.

## Expected behavior

If the plugin loads and permissions are granted, `/points` should show 100 points for a new player. `/pay Alex 30` should move 30 points and message both players. Paying more than you own, paying yourself, or typing `-5` should be refused with a message. `/pointsadmin log` should list the entries. After a reload or restart, balances should persist.

## Known limitations

- The chat command `/points` is also registered by the PointsProvider plugin in [P29](Academy-P29-Plugin-interoperability); do not install both on one server.
- It is a demonstration: there are no shops, no interest and no other plugin can use the balances (no API is exposed).
- `/pay` works only for online players; admins can adjust offline accounts by SteamID.
- The whole data file is rewritten on each save, which is fine for small servers but not for very large player counts. A database (see [Database integration](Academy-L087-Database-integration)) would suit those.
- Edits made by hand to the data file while the plugin runs are overwritten at the next save.
- The audit log is trimmed, so old entries disappear. It is a diagnostic aid, not a legal record.
- Wipes: the plugin does not reset itself on `OnNewSave`; decide how you want balances to behave across a wipe (see [Wipes and data lifetime](Academy-L104-Wipes-and-data-lifetime)).
- "Atomic" here means all checks happen before any change on the single main thread; it does not protect against a crash between two disk writes (the game writes one file per save).

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here:

- `player.ChatMessage(...)` is not confirmed by the Oxide or Carbon documentation; it is used in the single `Say` helper.
- `OnServerSave` is documented for Oxide; Carbon behaviour for this hook is unverified, which is why the timer and `Unload` also save.
- The data API (`Interface.Oxide.DataFileSystem.ReadObject/WriteObject`) and config API follow Oxide's published source for Oxide; Carbon's equivalents are described as having the same shape but were not run.
- Dictionary keys of type `ulong` are expected to serialize as strings with Newtonsoft.Json; this was not run.
- Whether the compiler accepts every language construct used was not tested; the plugin sticks to conservative C#.

> **Unverified:** Game members such as `BasePlayer` members come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.


## Source files

### EconomyDemo.config.example.json

```json
{
  "Currency name": "points",
  "Starting balance": 100,
  "Maximum balance": 1000000000,
  "Minimum transfer": 1,
  "Maximum transfer": 100000,
  "Seconds between payments": 3,
  "Save interval (seconds)": 120,
  "Maximum audit entries kept": 1000
}
```

### EconomyDemo.cs

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// EconomyDemo - a self-contained points ledger with transfers, an audit log and persistence.
// Framework: Oxide RustPlugin style (Carbon loads Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is unofficial and is not affiliated with Facepunch, Oxide or Carbon.
// This plugin does not talk to any other plugin or economy API.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;
using Newtonsoft.Json;
using Oxide.Core;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("EconomyDemo", "WildCat Studio", "1.0.0")]
    [Description("A small points economy: balances, safe transfers, an audit log and saved data.")]
    public class EconomyDemo : RustPlugin
    {
        #region Constants and state

        private const string PermUse = "economydemo.use";
        private const string PermAdmin = "economydemo.admin";
        private const string DataName = "EconomyDemo"; // oxide/data/EconomyDemo.json

        private ConfigData _config;
        private StoredData _data;

        // True when the data file could not be read. In that case we never write,
        // so a corrupt file is never replaced by an empty one.
        private bool _readOnly;
        private bool _dirty;
        private Timer _saveTimer;

        private readonly Dictionary<ulong, float> _lastPay = new Dictionary<ulong, float>();

        #endregion

        #region Data model

        // One line of the audit log. Never edited after it is created.
        private class LedgerEntry
        {
            public long Id;
            public string TimeUtc;
            public string Type;     // open, transfer, give, take, set
            public ulong From;      // payer, or the admin who made the change; 0 = none
            public ulong To;        // 0 = none
            public long Amount;
            public long FromBalanceAfter;
            public long ToBalanceAfter;
            public string Note;
        }

        // The whole saved file. Needs a parameterless constructor for ReadObject<T>.
        private class StoredData
        {
            public long NextEntryId = 1;
            public Dictionary<ulong, long> Balances = new Dictionary<ulong, long>();
            public List<LedgerEntry> Ledger = new List<LedgerEntry>();
        }

        #endregion

        #region Configuration

        private class ConfigData
        {
            // CUSTOMIZE: all values can be changed in oxide/config/EconomyDemo.json.
            [JsonProperty("Currency name")]
            public string CurrencyName = "points";

            [JsonProperty("Starting balance")]
            public long StartingBalance = 100;

            [JsonProperty("Maximum balance")]
            public long MaxBalance = 1000000000;

            [JsonProperty("Minimum transfer")]
            public long MinTransfer = 1;

            [JsonProperty("Maximum transfer")]
            public long MaxTransfer = 100000;

            [JsonProperty("Seconds between payments")]
            public int SecondsBetweenPayments = 3;

            [JsonProperty("Save interval (seconds)")]
            public int SaveIntervalSeconds = 120;

            [JsonProperty("Maximum audit entries kept")]
            public int MaxAuditEntries = 1000;
        }

        protected override void LoadDefaultConfig()
        {
            _config = new ConfigData();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(_config, true);
        }

        private void LoadSettings()
        {
            bool parsed = true;
            try
            {
                _config = Config.ReadObject<ConfigData>();
            }
            catch (Exception ex)
            {
                parsed = false;
                _config = null;
                PrintWarning("Could not read the config file: " + ex.GetType().Name);
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
            }
            if (_config == null)
            {
                _config = new ConfigData();
                parsed = false;
            }

            // Sanitize: a typo must never allow negative money or an overflow.
            if (string.IsNullOrWhiteSpace(_config.CurrencyName) || _config.CurrencyName.Length > 20) _config.CurrencyName = "points";
            _config.MaxBalance = Math.Max(1, Math.Min(_config.MaxBalance, 4000000000000000L));
            _config.StartingBalance = Math.Max(0, Math.Min(_config.StartingBalance, _config.MaxBalance));
            _config.MinTransfer = Math.Max(1, _config.MinTransfer);
            _config.MaxTransfer = Math.Max(_config.MinTransfer, Math.Min(_config.MaxTransfer, _config.MaxBalance));
            _config.SecondsBetweenPayments = Mathf.Clamp(_config.SecondsBetweenPayments, 0, 600);
            _config.SaveIntervalSeconds = Mathf.Clamp(_config.SaveIntervalSeconds, 10, 3600);
            _config.MaxAuditEntries = Mathf.Clamp(_config.MaxAuditEntries, 50, 20000);

            if (parsed) SaveConfig();
        }

        #endregion

        #region Localization

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to use this command.",
                ["Unavailable"] = "The economy is unavailable because its data file could not be read. Tell an admin.",
                ["Balance"] = "Your balance: {0} {1}.",
                ["UsagePay"] = "Usage: /pay <player name> <amount>",
                ["UsageAdmin"] = "Usage: /pointsadmin give|take|set <player or SteamID> <amount>, or /pointsadmin log [count]",
                ["NotFound"] = "No online player matches '{0}'.",
                ["Ambiguous"] = "More than one player matches '{0}'. Type more of the name.",
                ["BadAmount"] = "The amount must be a whole number from {1} to {2}.",
                ["Self"] = "You cannot pay yourself.",
                ["TooFast"] = "Please wait a few seconds between payments.",
                ["Insufficient"] = "There are not enough {0} for that.",
                ["TooRich"] = "That would exceed the maximum balance of the receiver.",
                ["Paid"] = "You paid {0} {1} to {2}. New balance: {3}.",
                ["Received"] = "{0} paid you {1} {2}. New balance: {3}.",
                ["AdminDone"] = "{0}: {1} now has {2} {3}.",
                ["UnknownAccount"] = "That SteamID has no account.",
                ["LogEmpty"] = "The audit log is empty.",
                ["LogLine"] = "#{0} {1} {2} from {3} to {4}: {5}"
            }, this, "en");
        }

        private string Msg(BasePlayer player, string key, params object[] args)
        {
            string text = lang.GetMessage(key, this, player != null ? player.UserIDString : null);
            return args != null && args.Length > 0 ? string.Format(text, args) : text;
        }

        #endregion

        #region Lifecycle

        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
            permission.RegisterPermission(PermAdmin, this);
        }

        private void Loaded()
        {
            LoadSettings();
            LoadData();
            _saveTimer = timer.Every(_config.SaveIntervalSeconds, SaveIfDirty);
        }

        private void Unload()
        {
            if (_saveTimer != null) _saveTimer.Destroy();
            SaveIfDirty(); // always write pending changes before the plugin goes away
            _lastPay.Clear();
        }

        // Documented Oxide hook: void OnServerSave()
        private void OnServerSave()
        {
            SaveIfDirty();
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null) _lastPay.Remove(player.userID);
        }

        #endregion

        #region Persistence

        private void LoadData()
        {
            try
            {
                _data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
                if (_data == null) throw new Exception("data file was empty");
                if (_data.Balances == null) _data.Balances = new Dictionary<ulong, long>();
                if (_data.Ledger == null) _data.Ledger = new List<LedgerEntry>();
                _readOnly = false;
            }
            catch (Exception ex)
            {
                // Malformed JSON throws. Keep the file untouched and refuse to run the economy.
                _data = new StoredData();
                _readOnly = true;
                PrintError("Could not read oxide/data/" + DataName + ".json: " + ex.GetType().Name
                    + ". The economy is disabled and the file will not be overwritten. Fix or move the file, then reload.");
                PrintWarning("Check the data file with a JSON validator and keep a copy of it before changing anything.");
            }
        }

        private void SaveIfDirty()
        {
            if (!_dirty || _readOnly || _data == null) return;
            try
            {
                Interface.Oxide.DataFileSystem.WriteObject(DataName, _data);
                _dirty = false;
            }
            catch (Exception ex)
            {
                PrintError("Could not save data: " + ex.GetType().Name);
                PrintWarning("Check free disk space and that the server account can write to the data folder.");
            }
        }

        #endregion

        #region Ledger core (all money changes go through these methods)

        // Returns the balance, opening the account with the starting balance on first use.
        private long GetBalance(ulong id)
        {
            long balance;
            if (_data.Balances.TryGetValue(id, out balance)) return balance;

            balance = _config.StartingBalance;
            _data.Balances[id] = balance;
            AddEntry("open", 0, id, balance, 0, balance, "account opened");
            return balance;
        }

        // Moves points between two accounts. Every check happens BEFORE any balance is changed,
        // and the two balance writes have no failure point between them, so the transfer either
        // fully happens or does not happen at all. Plugin code runs on the main thread, so no
        // other command can run between the checks and the writes.
        // Returns null on success, or the lang key of the error.
        private string TryTransfer(ulong from, ulong to, long amount)
        {
            if (_readOnly) return "Unavailable";
            if (from == to) return "Self";
            if (amount < _config.MinTransfer || amount > _config.MaxTransfer) return "BadAmount";

            long fromBalance = GetBalance(from);
            long toBalance = GetBalance(to);
            if (fromBalance < amount) return "Insufficient";
            if (toBalance > _config.MaxBalance - amount) return "TooRich"; // no overflow: MaxBalance is capped

            long newFrom = fromBalance - amount;
            long newTo = toBalance + amount;

            _data.Balances[from] = newFrom;
            _data.Balances[to] = newTo;
            AddEntry("transfer", from, to, amount, newFrom, newTo, "player payment");
            return null;
        }

        // Admin change: type is give, take or set. Sets the new balance in one step.
        private string TryAdjust(ulong actor, ulong id, string type, long amount)
        {
            if (_readOnly) return "Unavailable";
            if (amount < 0 || amount > _config.MaxBalance) return "BadAmount";

            long balance = GetBalance(id);
            long newBalance;
            switch (type)
            {
                case "give":
                    if (balance > _config.MaxBalance - amount) return "TooRich";
                    newBalance = balance + amount;
                    break;
                case "take":
                    if (balance < amount) return "Insufficient";
                    newBalance = balance - amount;
                    break;
                case "set":
                    newBalance = amount;
                    break;
                default:
                    return "BadAmount";
            }

            _data.Balances[id] = newBalance;
            AddEntry(type, actor, id, amount, 0, newBalance, "admin " + actor);
            return null;
        }

        private void AddEntry(string type, ulong from, ulong to, long amount, long fromAfter, long toAfter, string note)
        {
            _data.Ledger.Add(new LedgerEntry
            {
                Id = _data.NextEntryId++,
                TimeUtc = DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ", CultureInfo.InvariantCulture),
                Type = type,
                From = from,
                To = to,
                Amount = amount,
                FromBalanceAfter = fromAfter,
                ToBalanceAfter = toAfter,
                Note = note
            });
            // Keep the log bounded so the file cannot grow forever.
            int extra = _data.Ledger.Count - _config.MaxAuditEntries;
            if (extra > 0) _data.Ledger.RemoveRange(0, extra);
            _dirty = true;
        }

        #endregion

        #region Commands

        [ChatCommand("points")]
        private void CmdPoints(BasePlayer player, string command, string[] args)
        {
            if (!CheckUse(player)) return;
            Say(player, Msg(player, "Balance", GetBalance(player.userID), _config.CurrencyName));
        }

        [ChatCommand("pay")]
        private void CmdPay(BasePlayer player, string command, string[] args)
        {
            if (!CheckUse(player)) return;
            if (args == null || args.Length != 2 || args[0].Length > 32)
            {
                Say(player, Msg(player, "UsagePay"));
                return;
            }

            long amount;
            if (!TryParseAmount(args[1], out amount))
            {
                Say(player, ErrorText(player, "BadAmount"));
                return;
            }

            float now = Time.realtimeSinceStartup;
            float last;
            if (_lastPay.TryGetValue(player.userID, out last) && now - last < _config.SecondsBetweenPayments)
            {
                Say(player, Msg(player, "TooFast"));
                return;
            }

            BasePlayer target;
            string findError = FindOnline(args[0], out target);
            if (findError != null)
            {
                Say(player, Msg(player, findError, args[0]));
                return;
            }

            string error = TryTransfer(player.userID, target.userID, amount);
            if (error != null)
            {
                Say(player, ErrorText(player, error));
                return;
            }

            _lastPay[player.userID] = now;
            Say(player, Msg(player, "Paid", amount, _config.CurrencyName, target.displayName, GetBalance(player.userID)));
            Say(target, Msg(target, "Received", player.displayName, amount, _config.CurrencyName, GetBalance(target.userID)));
        }

        [ChatCommand("pointsadmin")]
        private void CmdAdmin(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            // Permission is checked on EVERY privileged command.
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                Say(player, Msg(player, "NoPermission"));
                return;
            }
            if (args == null || args.Length < 1)
            {
                Say(player, Msg(player, "UsageAdmin"));
                return;
            }

            string action = args[0].ToLowerInvariant();
            if (action == "log")
            {
                ShowLog(player, args.Length > 1 ? args[1] : "5");
                return;
            }
            if ((action != "give" && action != "take" && action != "set") || args.Length != 3)
            {
                Say(player, Msg(player, "UsageAdmin"));
                return;
            }

            long amount;
            if (!TryParseAmount(args[2], out amount, true))
            {
                Say(player, Msg(player, "BadAmount", _config.CurrencyName, 0, _config.MaxBalance));
                return;
            }

            ulong targetId;
            string targetName;
            string resolveError = ResolveAccount(args[1], out targetId, out targetName);
            if (resolveError != null)
            {
                Say(player, Msg(player, resolveError, args[1]));
                return;
            }

            string error = TryAdjust(player.userID, targetId, action, amount);
            if (error != null)
            {
                Say(player, ErrorText(player, error));
                return;
            }
            Puts("Admin " + player.UserIDString + " did '" + action + " " + amount + "' on " + targetId);
            Say(player, Msg(player, "AdminDone", action, targetName, GetBalance(targetId), _config.CurrencyName));
        }

        private void ShowLog(BasePlayer player, string countText)
        {
            int count;
            if (!int.TryParse(countText, NumberStyles.None, CultureInfo.InvariantCulture, out count)) count = 5;
            count = Mathf.Clamp(count, 1, 10);

            if (_data.Ledger.Count == 0)
            {
                Say(player, Msg(player, "LogEmpty"));
                return;
            }
            var text = new StringBuilder();
            int start = Math.Max(0, _data.Ledger.Count - count);
            for (int i = start; i < _data.Ledger.Count; i++)
            {
                LedgerEntry e = _data.Ledger[i];
                if (text.Length > 0) text.Append('\n');
                text.Append(Msg(player, "LogLine", e.Id, e.Type, e.Amount, e.From, e.To, e.TimeUtc));
            }
            Say(player, text.ToString());
        }

        #endregion

        #region Helpers

        // Every error key can use the same three arguments: {0} currency, {1} minimum, {2} maximum.
        private string ErrorText(BasePlayer player, string key)
        {
            return Msg(player, key, _config.CurrencyName, _config.MinTransfer, _config.MaxTransfer);
        }

        private bool CheckUse(BasePlayer player)
        {
            if (player == null) return false;
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                Say(player, Msg(player, "NoPermission"));
                return false;
            }
            if (_readOnly)
            {
                Say(player, Msg(player, "Unavailable"));
                return false;
            }
            return true;
        }

        // Accepts digits only. A minus sign, plus sign, space, decimal point or exponent fails,
        // and so does a number too large for a long. That is what keeps negatives out.
        private bool TryParseAmount(string text, out long amount, bool allowZero = false)
        {
            amount = 0;
            if (string.IsNullOrEmpty(text) || text.Length > 18) return false;
            if (!long.TryParse(text, NumberStyles.None, CultureInfo.InvariantCulture, out amount)) return false;
            return allowZero ? amount >= 0 : amount >= _config.MinTransfer;
        }

        // Admins may name an online player or give a 17-digit SteamID of an existing account.
        private string ResolveAccount(string text, out ulong id, out string name)
        {
            id = 0;
            name = text;
            ulong parsed;
            if (text.Length == 17 && ulong.TryParse(text, NumberStyles.None, CultureInfo.InvariantCulture, out parsed))
            {
                if (!_data.Balances.ContainsKey(parsed)) return "UnknownAccount";
                id = parsed;
                return null;
            }
            BasePlayer found;
            string error = FindOnline(text, out found);
            if (error != null) return error;
            id = found.userID;
            name = found.displayName;
            return null;
        }

        // UNVERIFIED: BasePlayer.ChatMessage(string) is widely used but is not confirmed by the
        // Oxide or Carbon documentation. Confirm in your IDE.
        private void Say(BasePlayer player, string text)
        {
            if (player == null || !player.IsConnected) return;
            player.ChatMessage(text);
        }

        // Exact name first, then a unique partial match. Returns null on success or a lang key.
        private string FindOnline(string name, out BasePlayer found)
        {
            found = null;
            BasePlayer partial = null;
            int partialCount = 0;
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate == null || string.IsNullOrEmpty(candidate.displayName)) continue;
                if (string.Equals(candidate.displayName, name, StringComparison.OrdinalIgnoreCase))
                {
                    found = candidate;
                    return null;
                }
                if (candidate.displayName.IndexOf(name, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    partial = candidate;
                    partialCount++;
                }
            }
            if (partialCount == 1)
            {
                found = partial;
                return null;
            }
            return partialCount == 0 ? "NotFound" : "Ambiguous";
        }

        #endregion
    }
}
```

### EconomyDemo.data.example.json

```json
{
  "NextEntryId": 4,
  "Balances": {
    "76561198000000001": 70,
    "76561198000000002": 130
  },
  "Ledger": [
    {
      "Id": 1,
      "TimeUtc": "2026-12-15T10:00:00Z",
      "Type": "open",
      "From": 0,
      "To": 76561198000000001,
      "Amount": 100,
      "FromBalanceAfter": 0,
      "ToBalanceAfter": 100,
      "Note": "account opened"
    },
    {
      "Id": 2,
      "TimeUtc": "2026-12-15T10:00:05Z",
      "Type": "open",
      "From": 0,
      "To": 76561198000000002,
      "Amount": 100,
      "FromBalanceAfter": 0,
      "ToBalanceAfter": 100,
      "Note": "account opened"
    },
    {
      "Id": 3,
      "TimeUtc": "2026-12-15T10:01:00Z",
      "Type": "transfer",
      "From": 76561198000000001,
      "To": 76561198000000002,
      "Amount": 30,
      "FromBalanceAfter": 70,
      "ToBalanceAfter": 130,
      "Note": "player payment"
    }
  ]
}
```

Repository folder: [academy/projects/P23-EconomyDemo](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P23-EconomyDemo)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
