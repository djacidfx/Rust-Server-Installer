---
id: P23
title: Economy demonstration
summary: A self-contained points ledger with safe transfers, no negative balances, an audit log and saved data, using no other plugin.
level: a
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /points
  - /pay
  - /pointsadmin
permissions:
  - economydemo.use
  - economydemo.admin
dependencies:
  - None
lessons:
  - L050
  - L054
  - L059
  - L060
  - L092
---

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

```json file=EconomyDemo.config.json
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

- The chat command `/points` is also registered by the PointsProvider plugin in [P29](project:P29); do not install both on one server.
- It is a demonstration: there are no shops, no interest and no other plugin can use the balances (no API is exposed).
- `/pay` works only for online players; admins can adjust offline accounts by SteamID.
- The whole data file is rewritten on each save, which is fine for small servers but not for very large player counts. A database (see [Database integration](lesson:L087)) would suit those.
- Edits made by hand to the data file while the plugin runs are overwritten at the next save.
- The audit log is trimmed, so old entries disappear. It is a diagnostic aid, not a legal record.
- Wipes: the plugin does not reset itself on `OnNewSave`; decide how you want balances to behave across a wipe (see [Wipes and data lifetime](lesson:L104)).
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
