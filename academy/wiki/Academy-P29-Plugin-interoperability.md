[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P29 Plugin interoperability

Level: Advanced · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

This project is a pair of plugins that cooperate. `PointsProvider.cs` is a small ledger of points per player with a public API. `PluginBridge.cs` uses that API to award points for playtime, show a balance and sell a "perk". The point is the contract between them: the provider validates everything it receives, the consumer assumes the provider can disappear at any moment. Read [lesson L080](Academy-L080-Plugin-dependencies), [lesson L081](Academy-L081-Inter-plugin-communication) and [lesson L082](Academy-L082-Reusable-plugin-APIs) first.

Both files are complete plugins with their own class and file name. Install both, or install only the provider to see it work alone, or only the bridge to see it cope without a provider.

## Features

- Provider: `GetPoints`, `AddPoints`, `TakePoints`, `ApiVersion`, with validation of the id and the amounts, a maximum balance and a maximum per call.
- Provider: balances stored in a data file, written only when something changed, and on unload.
- Bridge: `[PluginReference]` field that can be null; every call goes through small wrapper methods that return "unknown" (-1) or false when the provider is missing.
- Bridge: checks the provider's API version before using it.
- Bridge: reacts to the provider being loaded or unloaded, and re-checks the provider on demand, so it recovers even if those hooks never fire.
- Bridge: timer-based playtime award and a purchase that takes points before giving anything.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/points` | Any player | PointsProvider: shows your own balance. |
| `pointsprovider_give <steamid> <amount>` | Players with `pointsprovider.admin` only; an unidentified caller (server console, RCON) is always refused | PointsProvider: adds points to a 17-digit Steam id. |
| `/mypoints` | `pluginbridge.use` | PluginBridge: shows your balance, or says the system is unavailable. |
| `/perk` | `pluginbridge.use` | PluginBridge: takes the configured cost and, if that worked, gives the perk message. |

## Permissions

| Permission | Plugin | Purpose |
| --- | --- | --- |
| `pointsprovider.admin` | PointsProvider | Use the give command as a player. |
| `pluginbridge.use` | PluginBridge | Use `/mypoints` and `/perk`. |

## Configuration

PointsProvider writes `oxide/config/PointsProvider.json` (Carbon: `carbon/configs/`):

```json
{
  "Maximum balance": 100000,
  "Maximum amount per call": 1000,
  "Seconds between saves when something changed": 60.0
}
```

PluginBridge writes `oxide/config/PluginBridge.json`:

```json
{
  "Points per award": 5,
  "Minutes between awards": 10.0,
  "Perk cost": 10,
  "Perk message": "Thank you for playing! Your perk is active."
}
```

| Setting | Meaning |
| --- | --- |
| `Maximum balance` | Highest balance a player can hold (1 to 100,000,000). |
| `Maximum amount per call` | Largest single add or take, never more than the maximum balance. |
| `Seconds between saves...` | 10 to 3600. The data file is written at most this often, and only if changed. |
| `Points per award` | Points added each award (1 to 1000). |
| `Minutes between awards` | 1 to 1440. |
| `Perk cost` | Price of `/perk` (1 to 1000). |
| `Perk message` | Sent to the player after a successful purchase. |

The provider's data file is `oxide/data/PointsProvider.json` (Carbon: `carbon/data/`); a sample is in `PointsProvider.data.example.json`. It stores Steam ids, which is personal data: see [lesson L093](Academy-L093-Credentials-and-player-privacy).

## Dependencies

PluginBridge needs PointsProvider for its points features but loads without it. To make it a hard dependency add `// Requires: PointsProvider` at the top of `PluginBridge.cs` (documented for Oxide; whether Carbon reads that comment is not verified). The provider needs nothing.

## Installation

1. Copy `PointsProvider.cs` and `PluginBridge.cs` into the plugins folder. Oxide: `oxide/plugins` (Windows `<server>\oxide\plugins`, Ubuntu `<server>/oxide/plugins`). Carbon: `carbon/plugins` (Windows `<server>\carbon\plugins`, Ubuntu `<server>/carbon/plugins`).
2. Watch the console. The bridge should say whether it found the provider.
3. Grant permissions. Oxide: `oxide.grant group default pluginbridge.use` and `oxide.grant user <name or id> pointsprovider.admin`. Carbon: the same with `c.grant`.
4. Reload after editing a configuration. Oxide: `oxide.reload PointsProvider` and `oxide.reload PluginBridge`. Carbon: `c.reload PointsProvider` and `c.reload PluginBridge`.
5. Try the experiment: run `oxide.unload PointsProvider`, then `/mypoints` in game, then `oxide.load PointsProvider`. (These are Oxide commands; Carbon equivalents were not checked here, so use `c.reload` or restart there.)

## Customization

- Add a new API method to the provider (public, validated) and a matching wrapper in the bridge.
- Change `ExpectedApi` when you change the API, so old consumers refuse to use the new provider.
- Replace the perk message with a real reward (see the item lessons) while keeping the take-first, give-second order.
- Replace the playtime award with a reward for another event.

## Expected behavior

If both plugins load, the bridge should print that the provider was found. After the first award interval connected players should receive a chat line and `/mypoints` should show the increased balance. `/perk` with too few points should refuse and leave the balance unchanged. If the provider is unloaded, `/mypoints` should say the system is unavailable and no errors should appear; loading it again should re-enable the features.

## Known limitations

- A hard unload and reload of the provider during a playtime award is not specially handled beyond null checks.
- The balance is not cleaned up for players who never return, and the data file survives wipes unless you delete it.
- Calls through `Call` use method names as text, so a typo fails silently with a null result; the wrapper methods in the bridge turn that into "unavailable".
- Amounts are limited per call but the provider does not limit how often a caller may call.
- The bridge's `OnPluginLoaded` and `OnPluginUnloaded` methods may never be called by the framework (see below); `ProviderReady` is therefore the real protection.
- `/points` in the provider needs no permission by design.
- Both `PointsProvider` and the economy plugin in [P23](Academy-P23-Economy-demonstration) register the chat command `/points`. Do not install both on one server.
- If the provider's data file contains malformed JSON the provider logs an error, refuses to add or take points and does not overwrite the file; fix or move the file and reload.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here:

- `OnPluginLoaded` and `OnPluginUnloaded` as hooks that a plugin may declare (Oxide's published source shows them only as internal subscriptions). The bridge does not depend on them: `ProviderReady` re-checks the field itself.
- That `Plugin.Call` reaches public methods of another plugin by name and returns their value as `object` (members confirmed; behaviour when a method is absent is not read).
- `[PluginReference]` field naming and null-on-unload are described for Oxide in its published source; Carbon behaviour is not run.
- `arg.Player()`, `arg.Args` and `arg.ReplyWith(...)` in the provider's console command (not confirmed by the Oxide or Carbon documentation).
- Carbon behaviour of unloading one plugin while another references it.


## Source files

### PluginBridge.config.example.json

```json
{
  "Points per award": 5,
  "Minutes between awards": 10.0,
  "Perk cost": 10,
  "Perk message": "Thank you for playing! Your perk is active."
}
```

### PluginBridge.cs

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// PluginBridge - Rust Plugin Academy project P29, file 2 of 2 (advanced).
// Consumes the public API of PointsProvider.cs without requiring it: if the provider is missing,
// unloaded or reloading, this plugin keeps running and simply skips the points features.
// Features: a periodic playtime award, /mypoints, and /perk which spends points.
//
// Soft dependency on purpose. For a hard dependency you would add the comment line
//   // Requires: PointsProvider
// at the top of the file (Oxide); Carbon parsing of that comment is not verified.
//
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an unofficial community project and is not affiliated with Facepunch Studios.

using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core.Plugins;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("Plugin Bridge", "WildCat Studio", "1.0.0")]
    [Description("Uses the PointsProvider API safely: null checks, version check, load and unload handling.")]
    public class PluginBridge : RustPlugin
    {
        private const string PermUse = "pluginbridge.use";
        private const string ProviderName = "PointsProvider";
        private const int ExpectedApi = 1;

        // The field name must match the plugin name. Oxide fills it when that plugin is loaded and
        // sets it back to null when it is unloaded, so it can be null at any moment.
        [PluginReference] private Plugin PointsProvider;

        private Configuration config;
        private Timer awardTimer;
        private bool providerUsable;

        #region Configuration
        private class Configuration
        {
            // CUSTOMIZE: points given to every connected player each award.
            [JsonProperty("Points per award")]
            public int PointsPerAward = 5;

            // CUSTOMIZE: minutes between awards.
            [JsonProperty("Minutes between awards")]
            public float MinutesBetweenAwards = 10f;

            // CUSTOMIZE: price of the /perk command.
            [JsonProperty("Perk cost")]
            public int PerkCost = 10;

            // CUSTOMIZE: the perk is only a chat message here; replace it with something real.
            [JsonProperty("Perk message")]
            public string PerkMessage = "Thank you for playing! Your perk is active.";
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
            config.PointsPerAward = Mathf.Clamp(config.PointsPerAward, 1, 1000);
            config.MinutesBetweenAwards = Mathf.Clamp(config.MinutesBetweenAwards, 1f, 1440f);
            config.PerkCost = Mathf.Clamp(config.PerkCost, 1, 1000);
            if (readable) SaveConfig(); // never overwrite a file we could not read
        }

        protected override void SaveConfig() => Config.WriteObject(config, true);
        #endregion

        #region Lifecycle
        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
        }

        private void Loaded()
        {
            LoadConfiguration();
        }

        // References are filled in by now, so this is the first safe place to look at the provider.
        private void OnServerInitialized(bool initial)
        {
            CheckProvider(false);
            awardTimer = timer.Every(config.MinutesBetweenAwards * 60f, AwardPlaytime);
        }

        private void Unload()
        {
            if (awardTimer != null) timer.Destroy(ref awardTimer);
        }

        // UNVERIFIED: Oxide's own plugin class subscribes to OnPluginLoaded/OnPluginUnloaded internally;
        // whether a plugin may declare them as hooks of its own is not confirmed.
        // Nothing here depends on them: ProviderReady() below re-checks the provider whenever it is needed.
        private void OnPluginLoaded(Plugin plugin)
        {
            if (plugin != null && plugin.Name == ProviderName) CheckProvider(false);
        }

        private void OnPluginUnloaded(Plugin plugin)
        {
            if (plugin != null && plugin.Name == ProviderName)
            {
                providerUsable = false;
                Puts("PointsProvider unloaded: points features are paused.");
            }
        }
        #endregion

        #region Talking to the provider
        // Confirms the provider exists and speaks the API version we were written for.
        // quiet = true is used by ProviderReady(), so a repeated silent re-check does not fill the console.
        private void CheckProvider(bool quiet)
        {
            bool wasUsable = providerUsable;
            providerUsable = false;
            if (PointsProvider == null)
            {
                if (!quiet) Puts("PointsProvider is not loaded: points features are paused.");
                return;
            }
            object version = PointsProvider.Call("ApiVersion");
            if (!(version is int) || (int)version != ExpectedApi)
            {
                if (!quiet) PrintWarning("PointsProvider has an unexpected API version: points features stay off.");
                return;
            }
            providerUsable = true;
            if (!wasUsable) Puts("PointsProvider found: points features are active.");
        }

        // The field is set to null by the framework when the provider unloads and filled again when it
        // loads, so the answer is worked out from the field itself rather than from a hook that may not fire.
        private bool ProviderReady()
        {
            if (PointsProvider == null)
            {
                providerUsable = false;
                return false;
            }
            if (!providerUsable) CheckProvider(true);
            return providerUsable;
        }

        // Returns -1 when the answer is unavailable, so callers never mistake "unknown" for zero.
        private int GetPoints(string playerId)
        {
            if (!ProviderReady()) return -1;
            object result = PointsProvider.Call("GetPoints", playerId);
            return result is int ? (int)result : -1;
        }

        private bool AddPoints(string playerId, int amount)
        {
            if (!ProviderReady()) return false;
            object result = PointsProvider.Call("AddPoints", playerId, amount);
            return result is bool && (bool)result;
        }

        private bool TakePoints(string playerId, int amount)
        {
            if (!ProviderReady()) return false;
            object result = PointsProvider.Call("TakePoints", playerId, amount);
            return result is bool && (bool)result;
        }
        #endregion

        #region Features
        private void AwardPlaytime()
        {
            if (!ProviderReady()) return;
            foreach (BasePlayer player in BasePlayer.activePlayerList)
            {
                if (player == null || !player.IsConnected) continue;
                if (AddPoints(player.UserIDString, config.PointsPerAward))
                    player.ChatMessage($"You earned {config.PointsPerAward} points for playing.");
            }
        }

        [ChatCommand("mypoints")]
        private void CmdMyPoints(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse)) { player.ChatMessage("You do not have permission to do that."); return; }
            int points = GetPoints(player.UserIDString);
            player.ChatMessage(points < 0 ? "The points system is not available right now." : $"You have {points} points.");
        }

        [ChatCommand("perk")]
        private void CmdPerk(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse)) { player.ChatMessage("You do not have permission to do that."); return; }
            if (!ProviderReady()) { player.ChatMessage("The points system is not available right now."); return; }
            // Take first, give second: if taking fails the player gets nothing and loses nothing.
            if (!TakePoints(player.UserIDString, config.PerkCost))
            {
                player.ChatMessage($"You need {config.PerkCost} points for the perk.");
                return;
            }
            player.ChatMessage(config.PerkMessage);
        }
        #endregion
    }
}
```

### PointsProvider.config.example.json

```json
{
  "Maximum balance": 100000,
  "Maximum amount per call": 1000,
  "Seconds between saves when something changed": 60.0
}
```

### PointsProvider.cs

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// PointsProvider - Rust Plugin Academy project P29, file 1 of 2 (advanced).
// A tiny points ledger that other plugins can use through a public API. Its partner file,
// PluginBridge.cs, consumes the API. Each file is a complete plugin with its own class; save
// both in the plugins folder, with the file name equal to the class name.
//
// Public API (called by other plugins with plugin.Call("Name", arguments)):
//   int  ApiVersion()                            returns 1
//   int  GetPoints(string playerId)              balance, 0 when unknown, -1 for an invalid id
//   bool AddPoints(string playerId, int amount)  false when invalid or it would pass the cap
//   bool TakePoints(string playerId, int amount) false when invalid or the balance is too low
//
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an unofficial community project and is not affiliated with Facepunch Studios.

using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("Points Provider", "WildCat Studio", "1.0.0")]
    [Description("A small points ledger with a public API for other plugins.")]
    public class PointsProvider : RustPlugin
    {
        private const string PermAdmin = "pointsprovider.admin";
        private const int Api = 1;

        private Configuration config;
        private StoredData data;
        private bool dirty;
        private bool dataReadable = true; // false when the data file could not be read: then nothing is written
        private Timer flushTimer;

        #region Configuration
        private class Configuration
        {
            // CUSTOMIZE: largest balance one player may hold.
            [JsonProperty("Maximum balance")]
            public int MaxBalance = 100000;

            // CUSTOMIZE: largest amount one single API call may add or take.
            [JsonProperty("Maximum amount per call")]
            public int MaxPerCall = 1000;

            [JsonProperty("Seconds between saves when something changed")]
            public float SaveSeconds = 60f;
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
            config.MaxBalance = Mathf.Clamp(config.MaxBalance, 1, 100000000);
            config.MaxPerCall = Mathf.Clamp(config.MaxPerCall, 1, config.MaxBalance);
            config.SaveSeconds = Mathf.Clamp(config.SaveSeconds, 10f, 3600f);
            if (readable) SaveConfig(); // never overwrite a file we could not read
        }

        protected override void SaveConfig() => Config.WriteObject(config, true);
        #endregion

        #region Data
        private class StoredData
        {
            // Key: Steam id as text. Value: points.
            public Dictionary<string, int> Balances = new Dictionary<string, int>();
        }

        private void LoadData()
        {
            try { data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>("PointsProvider"); }
            catch (Exception ex)
            {
                dataReadable = false;
                data = null;
                PrintError($"Data file unreadable. Changes are refused and the file is left untouched; fix or move it, then reload: {ex.GetType().Name}");
            }
            if (data == null || data.Balances == null) data = new StoredData();
        }

        private void SaveData()
        {
            if (!dataReadable) return; // never replace a damaged file with an empty one
            Interface.Oxide.DataFileSystem.WriteObject("PointsProvider", data);
            dirty = false;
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
            LoadData();
        }

        private void OnServerInitialized(bool initial)
        {
            // Save only when something changed, and not more often than the configured delay.
            flushTimer = timer.Every(config.SaveSeconds, () => { if (dirty) SaveData(); });
        }

        private void Unload()
        {
            if (flushTimer != null) timer.Destroy(ref flushTimer);
            if (data != null) SaveData();
        }
        #endregion

        #region Public API (other plugins call these through plugin.Call)
        // Increase this number when a method signature changes in a way that would break callers.
        public int ApiVersion() => Api;

        public int GetPoints(string playerId)
        {
            if (data == null || !ValidId(playerId)) return -1; // data is null if called before this plugin finished loading
            int balance;
            return data.Balances.TryGetValue(playerId, out balance) ? balance : 0;
        }

        public bool AddPoints(string playerId, int amount)
        {
            if (data == null || config == null || !dataReadable) return false;
            if (!ValidId(playerId) || amount < 1 || amount > config.MaxPerCall) return false;
            int balance = GetPoints(playerId);
            if ((long)balance + amount > config.MaxBalance) return false;
            data.Balances[playerId] = balance + amount;
            dirty = true;
            return true;
        }

        public bool TakePoints(string playerId, int amount)
        {
            if (data == null || config == null || !dataReadable) return false;
            if (!ValidId(playerId) || amount < 1 || amount > config.MaxPerCall) return false;
            int balance = GetPoints(playerId);
            if (balance < amount) return false;
            data.Balances[playerId] = balance - amount;
            dirty = true;
            return true;
        }

        // Steam ids are 17 digits. Other callers may pass anything, so check before using it as a key.
        private static bool ValidId(string playerId)
        {
            if (string.IsNullOrEmpty(playerId) || playerId.Length != 17) return false;
            foreach (char ch in playerId)
                if (ch < '0' || ch > '9') return false;
            return true;
        }
        #endregion

        #region Commands
        [ChatCommand("points")]
        private void CmdPoints(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage($"You have {GetPoints(player.UserIDString)} points.");
        }

        // Server console or an admin: pointsprovider_give <steamid> <amount>
        [ConsoleCommand("pointsprovider_give")]
        private void CcGive(ConsoleSystem.Arg arg)
        {
            // UNVERIFIED: arg.Player() is expected to be null for the server console, and arg.Args holds the words after the command.
            // Neither is confirmed by the Oxide or Carbon documentation.
            BasePlayer caller = arg.Player();
            if (caller == null)
            {
                // An unidentified caller (server console, RCON or anything unexpected) is never trusted.
                arg.ReplyWith("This command needs an identified caller.");
                return;
            }

            if (!permission.UserHasPermission(caller.UserIDString, PermAdmin))
            {
                caller.ChatMessage("You do not have permission to do that.");
                return;
            }
            string[] args = arg.Args;
            int amount;
            if (args == null || args.Length < 2 || !int.TryParse(args[1], out amount))
            {
                arg.ReplyWith("Usage: pointsprovider_give <steamid> <amount>");
                return;
            }
            arg.ReplyWith(AddPoints(args[0], amount) ? "Points added." : "Nothing changed: check the id and the amount.");
        }
        #endregion
    }
}
```

### PointsProvider.data.example.json

```json
{
  "Balances": {
    "76561198000000001": 25,
    "76561198000000002": 140
  }
}
```

Repository folder: [academy/projects/P29-PluginBridge](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P29-PluginBridge)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
