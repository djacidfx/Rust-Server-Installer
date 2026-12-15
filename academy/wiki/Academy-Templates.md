[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Starter templates

Use the [template generator instructions](Academy-Template-Generator) or copy a template below. Replace every `CUSTOMIZE` marker.


## Basic plugin

The smallest useful plugin: file shape, lifecycle methods, one player hook and one chat command.

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// BasicPlugin.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: the smallest useful plugin. It shows the file shape, the lifecycle methods
// (Init, OnServerInitialized, Unload), one player hook and one chat command.
// Framework:    Oxide-style RustPlugin. Carbon also loads Oxide-style source plugins,
//               but this project has not verified that.
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// How to use it: copy this file, rename the file AND the class (they must match exactly),
// then search for "CUSTOMIZE:" to find every place you are expected to change.
// Put the file in oxide/plugins (Oxide) or carbon/plugins (Carbon). The server compiles it
// automatically and reloads it whenever you save the file.

using System;
using Oxide.Core;

// The block-style namespace is required by the Oxide loader's line scan. Do not change it.
namespace Oxide.Plugins
{
    // CUSTOMIZE: title, author and version. The version must look like major.minor.patch.
    [Info("BasicPlugin", "WildCat Studio", "1.0.0")]
    // CUSTOMIZE: one sentence that says what the plugin does.
    [Description("Starter template: greets players when they connect and answers /basic.")]
    // The class declaration must stay on ONE line, and the class name must equal the file name.
    // The main class must not have a constructor; use Init() instead.
    public class BasicPlugin : RustPlugin
    {
        // CUSTOMIZE: the text sent to a player who joins. Keep messages short.
        private const string WelcomeText = "Welcome to the server!";

        // Init() runs first. Use it for cheap setup. Configuration and language files may not be
        // loaded yet, so do not read them here.
        private void Init()
        {
            Puts("BasicPlugin is starting."); // Puts writes a line to the server console and log.
        }

        // OnServerInitialized() runs when the server has finished starting. It also runs when you
        // reload the plugin on a server that is already running.
        private void OnServerInitialized()
        {
            Puts("Server is ready. Players online: " + BasePlayer.activePlayerList.Count);
        }

        // Unload() runs when the plugin is unloaded or reloaded. Undo everything you started:
        // timers, user interface, stored references. This template starts nothing, so it only logs.
        private void Unload()
        {
            Puts("BasicPlugin is unloading.");
        }

        // OnPlayerConnected is an Oxide hook. Oxide calls a method with this exact name and
        // parameters when a player connects. The hook has no return value that matters.
        private void OnPlayerConnected(BasePlayer player)
        {
            // Always check for null: a hook can be called for a player who is already gone.
            if (player == null || !player.IsConnected) return;

            // CUSTOMIZE: change what happens when a player joins.
            player.ChatMessage(WelcomeText);
        }

        // [ChatCommand("basic")] makes this method run when a player types /basic in chat.
        // CUSTOMIZE: command names are lowercase letters, digits and underscores.
        [ChatCommand("basic")]
        private void BasicCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            // args holds the words typed after the command. It is never null, but it can be empty.
            // Players can type anything, so never trust it blindly.
            if (args.Length > 0 && args[0].Equals("online", StringComparison.OrdinalIgnoreCase))
            {
                player.ChatMessage("Players online: " + BasePlayer.activePlayerList.Count);
                return;
            }

            // CUSTOMIZE: the reply to /basic with no argument.
            player.ChatMessage("Hello, " + player.displayName + "! Try /basic online.");
        }
    }
}
```


## Chat and console commands

Chat and console commands with argument validation and a per-player cooldown.

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// CommandsTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: chat commands and console commands, argument validation, a per-player
// cooldown and the difference between the two command kinds.
// Framework:    Oxide-style RustPlugin. Carbon also loads Oxide-style source plugins,
//               but this project has not verified that.
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// Search for "CUSTOMIZE:" to find every place you are expected to change.
// Chat commands are typed by players with a leading slash (/say_hi). Console commands are typed
// in the F1 console or the server console (commandstemplate.status).

using System;
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("CommandsTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: chat and console commands with validated arguments and a cooldown.")]
    public class CommandsTemplate : RustPlugin
    {
        // CUSTOMIZE: seconds a player must wait between uses of /say_hi.
        private const int CooldownSeconds = 10;

        // CUSTOMIZE: longest name a player may ask us to repeat.
        private const int MaxNameLength = 24;

        // The permission that guards the console command. Permissions use the lowercase plugin name
        // as a prefix. See PermissionsTemplate.cs for the full pattern.
        private const string PermAdmin = "commandstemplate.admin";

        private void Init()
        {
            permission.RegisterPermission(PermAdmin, this);
        }

        // Remember when each player last used the command. The key is the player's Steam ID
        // as text (UserIDString); the value is the time of the last use in UTC.
        private readonly Dictionary<string, DateTime> lastUse = new Dictionary<string, DateTime>();

        // Chat command: /say_hi or /say_hi <name>
        // Command names are lowercase with underscores.
        [ChatCommand("say_hi")]
        private void SayHiCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            // 1. Cooldown check. TryGetValue is safe when the player has never used the command.
            DateTime last;
            if (lastUse.TryGetValue(player.UserIDString, out last))
            {
                double waited = (DateTime.UtcNow - last).TotalSeconds;
                if (waited < CooldownSeconds)
                {
                    int remaining = (int)Math.Ceiling(CooldownSeconds - waited);
                    player.ChatMessage("Please wait " + remaining + " more second(s).");
                    return;
                }
            }

            // 2. Argument validation. Players can type anything, including nothing.
            string target = player.displayName;
            if (args.Length > 0)
            {
                target = args[0].Trim();
                if (target.Length == 0 || target.Length > MaxNameLength)
                {
                    player.ChatMessage("Usage: /say_hi [name] (1 to " + MaxNameLength + " characters).");
                    return;
                }
            }

            // 3. Do the work, then record the use.
            lastUse[player.UserIDString] = DateTime.UtcNow;
            // CUSTOMIZE: the greeting text.
            player.ChatMessage("Hi, " + target + "!");
        }

        // Console command: typed in the F1 console by a player, or in the server console.
        // Its handler receives a ConsoleSystem.Arg instead of a player.
        // CUSTOMIZE: use your plugin name as a prefix so the command does not clash with others.
        [ConsoleCommand("commandstemplate.status")]
        private void StatusConsoleCommand(ConsoleSystem.Arg arg)
        {
            // arg.Player() is expected to be null when the command comes from the server console
            // or RCON. A player typing it in F1 gives a BasePlayer. Confirm in your IDE.
            BasePlayer caller = arg.Player();

            // Console commands can be run by anyone who can reach the console, so privileged
            // commands must check permission here. A caller without a player is refused below.
            if (caller == null)
            {
                // An unidentified caller (server console, RCON or anything unexpected) is never trusted.
                arg.ReplyWith("This command needs an identified caller.");
                return;
            }

            if (!permission.UserHasPermission(caller.UserIDString, PermAdmin))
            {
                arg.ReplyWith("You need the " + PermAdmin + " permission.");
                return;
            }

            arg.ReplyWith("CommandsTemplate: " + lastUse.Count + " player(s) have used /say_hi since load.");
        }

        // Housekeeping: forget a player's cooldown when they leave so the dictionary cannot grow
        // without limit over a long-running server.
        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            lastUse.Remove(player.UserIDString);
        }

        private void Unload()
        {
            lastUse.Clear();
        }
    }
}
```


## Permissions and groups

Register permissions, gate chat and console commands behind them and check group membership.

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// PermissionsTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: registering permissions, checking them in chat and console commands, and
// checking group membership.
// Framework:    Oxide-style RustPlugin. Carbon also loads Oxide-style source plugins,
//               but this project has not verified that.
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// Search for "CUSTOMIZE:" to find every place you are expected to change.
//
// Grant a permission to a player or group from the server console:
//   Oxide:  oxide.grant user <name or id> permissionstemplate.use
//           oxide.grant group default permissionstemplate.use
//   Carbon: c.grant user <name or id> permissionstemplate.use
// Revoke with oxide.revoke (Carbon: c.revoke). Permission names are not case sensitive.

using System;

namespace Oxide.Plugins
{
    [Info("PermissionsTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: registers permissions and gates commands behind them.")]
    public class PermissionsTemplate : RustPlugin
    {
        // Permission names: lowercase plugin name, a dot, then the action. Oxide logs a warning
        // ("Missing plugin name prefix") when the prefix is missing.
        // CUSTOMIZE: rename the part after the dot and add more as needed.
        private const string PermUse = "permissionstemplate.use";
        private const string PermAdmin = "permissionstemplate.admin";

        // CUSTOMIZE: the name of a group that gets an extra command. Groups are created by the
        // server owner with oxide.group add <name>; this plugin never creates them.
        private const string VipGroup = "vip";

        private void Init()
        {
            // Register every permission once, in Init, before anything checks it.
            permission.RegisterPermission(PermUse, this);
            permission.RegisterPermission(PermAdmin, this);
        }

        // A reusable check. Keeping it in one place means every command behaves the same way.
        private bool HasUse(BasePlayer player)
        {
            return player != null && permission.UserHasPermission(player.UserIDString, PermUse);
        }

        // Anyone may ask what they can do. This command is not privileged.
        [ChatCommand("perm_status")]
        private void StatusCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            bool canUse = HasUse(player);
            bool isAdmin = permission.UserHasPermission(player.UserIDString, PermAdmin);

            // GroupExists protects us if the owner never created the group. UserHasGroup then tells
            // us whether this player is in it.
            bool isVip = permission.GroupExists(VipGroup) &&
                         permission.UserHasGroup(player.UserIDString, VipGroup);

            player.ChatMessage("use: " + canUse + ", admin: " + isAdmin + ", group " + VipGroup + ": " + isVip);
        }

        // A privileged command. The permission check is the first thing it does.
        [ChatCommand("perm_use")]
        private void UseCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!HasUse(player))
            {
                // Tell the player which permission is missing so they can ask an admin.
                player.ChatMessage("You need the " + PermUse + " permission.");
                return;
            }

            // CUSTOMIZE: the privileged action.
            player.ChatMessage("Permission accepted. Privileged action done.");
        }

        // An admin-only command that inspects another online player by name.
        [ChatCommand("perm_whois")]
        private void WhoisCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                player.ChatMessage("You need the " + PermAdmin + " permission.");
                return;
            }

            // Validate input: exactly one word, not too long.
            if (args.Length != 1 || args[0].Length < 2 || args[0].Length > 32)
            {
                player.ChatMessage("Usage: /perm_whois <part of a player name>");
                return;
            }

            BasePlayer target = FindOnlinePlayer(args[0]);
            if (target == null)
            {
                player.ChatMessage("No online player matches '" + args[0] + "'.");
                return;
            }

            bool targetUse = permission.UserHasPermission(target.UserIDString, PermUse);
            player.ChatMessage(target.displayName + " has " + PermUse + ": " + targetUse);
        }

        // Console version. Console commands also need a check. The server console and RCON have
        // no player; permission.UserHasPermission returns true for the id "server_console".
        [ConsoleCommand("permissionstemplate.check")]
        private void CheckConsoleCommand(ConsoleSystem.Arg arg)
        {
            BasePlayer caller = arg.Player(); // null when typed in the server console (confirm in your IDE)
            if (caller == null)
            {
                // An unidentified caller (server console, RCON or anything unexpected) is never trusted.
                arg.ReplyWith("This command needs an identified caller.");
                return;
            }

            if (!permission.UserHasPermission(caller.UserIDString, PermAdmin))
            {
                arg.ReplyWith("You need the " + PermAdmin + " permission.");
                return;
            }

            arg.ReplyWith("Registered permissions: " + PermUse + ", " + PermAdmin);
        }

        // Helper: finds the first online player whose name contains the text.
        private BasePlayer FindOnlinePlayer(string part)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate == null || string.IsNullOrEmpty(candidate.displayName)) continue;
                if (candidate.displayName.IndexOf(part, StringComparison.OrdinalIgnoreCase) >= 0)
                    return candidate;
            }
            return null;
        }
    }
}
```


## Configuration file

A typed JSON configuration with defaults, value validation and recovery from a damaged file.

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// ConfigurationTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: a typed configuration file with defaults, readable JSON keys, validation of
// values an owner might mistype, and a safe fallback when the file is damaged.
// Framework:    Oxide-style RustPlugin. Carbon also loads Oxide-style source plugins,
//               but this project has not verified that.
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// Search for "CUSTOMIZE:" to find every place you are expected to change.
//
// The file is created on first load at oxide/config/ConfigurationTemplate.json (Carbon:
// carbon/configs/). Owners edit it, then run  oxide.reload ConfigurationTemplate
// (Carbon: c.reload ConfigurationTemplate). Deleting the file regenerates the defaults.

using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("ConfigurationTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: a validated JSON configuration with safe defaults.")]
    public class ConfigurationTemplate : RustPlugin
    {
        // The loaded settings. Always replaced as a whole, never edited half-way.
        private Configuration config;

        // The shape of the configuration file. Each field becomes one JSON key.
        // [JsonProperty("...")] gives the key a readable name for server owners.
        private class Configuration
        {
            // CUSTOMIZE: add your own settings here, with a safe default for each.
            [JsonProperty("Enabled")]
            public bool Enabled = true;

            [JsonProperty("Chat prefix")]
            public string ChatPrefix = "[Config]";

            [JsonProperty("Cooldown seconds")]
            public int CooldownSeconds = 30;

            [JsonProperty("Maximum players listed")]
            public int MaxListed = 10;

            // ObjectCreationHandling.Replace stops the default entries being added again to the
            // list read from the file on every load.
            [JsonProperty("Blocked words", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> BlockedWords = new List<string> { "example", "sample" };
        }

        // Oxide calls LoadDefaultConfig when the file does not exist yet.
        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
        }

        // LoadConfig runs when the plugin loads. We call the base version first (it opens the
        // file), then convert it to our typed class and check the values.
        protected override void LoadConfig()
        {
            base.LoadConfig();
            try
            {
                config = Config.ReadObject<Configuration>();
                if (config == null) throw new Exception("the configuration file is empty");
                if (Validate()) SaveConfig(); // write back values we had to correct
            }
            catch (Exception ex)
            {
                // A typo in the JSON must not take the plugin down. Fall back to defaults.
                PrintWarning("Configuration could not be read (" + ex.GetType().Name + "). Using defaults. "
                    + "Fix or delete the file, then reload the plugin.");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                LoadDefaultConfig();
            }
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        // Owners edit files by hand, so values can be missing, negative or nonsense.
        // Correct them and return true when anything changed.
        private bool Validate()
        {
            bool changed = false;

            if (string.IsNullOrWhiteSpace(config.ChatPrefix)) { config.ChatPrefix = "[Config]"; changed = true; }

            // CUSTOMIZE: the limits for each numeric setting.
            if (config.CooldownSeconds < 0 || config.CooldownSeconds > 3600) { config.CooldownSeconds = 30; changed = true; }
            if (config.MaxListed < 1 || config.MaxListed > 100) { config.MaxListed = 10; changed = true; }

            if (config.BlockedWords == null) { config.BlockedWords = new List<string>(); changed = true; }

            if (changed) PrintWarning("Some configuration values were invalid and were reset to defaults.");
            return changed;
        }

        private void OnServerInitialized()
        {
            Puts("Configuration loaded. Enabled: " + config.Enabled);
        }

        // Shows the settings in use. Typing it proves the configuration was read.
        [ChatCommand("config_show")]
        private void ShowCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            // Every command respects the Enabled switch.
            if (!config.Enabled)
            {
                player.ChatMessage("This feature is switched off.");
                return;
            }

            player.ChatMessage(config.ChatPrefix + " cooldown " + config.CooldownSeconds
                + "s, list limit " + config.MaxListed + ", blocked words " + config.BlockedWords.Count);
        }

        // Uses a list setting: reject text that contains a blocked word.
        [ChatCommand("config_say")]
        private void SayCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null || !config.Enabled) return;
            if (args.Length == 0)
            {
                player.ChatMessage("Usage: /config_say <text>");
                return;
            }

            string text = string.Join(" ", args);
            foreach (string word in config.BlockedWords)
            {
                if (string.IsNullOrEmpty(word)) continue;
                if (text.IndexOf(word, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    player.ChatMessage(config.ChatPrefix + " That text is not allowed.");
                    return;
                }
            }

            player.ChatMessage(config.ChatPrefix + " " + text);
        }
    }
}
```


## Persistent data

Save and load per-player records in a data file with periodic saves and damaged-file recovery.

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// PersistentDataTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: saving and loading your own data (here, a visit counter per player) in a JSON
// file under oxide/data, with recovery from a damaged file.
// Framework:    Oxide-style RustPlugin. Carbon also loads Oxide-style source plugins,
//               but this project has not verified that.
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// Search for "CUSTOMIZE:" to find every place you are expected to change.
//
// The data file is oxide/data/PersistentDataTemplate.json (Carbon: carbon/data/). Do not edit
// it while the plugin is loaded: the plugin overwrites it on the next save.

using System;
using System.Collections.Generic;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("PersistentDataTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: stores a per-player record in a data file and saves it safely.")]
    public class PersistentDataTemplate : RustPlugin
    {
        // CUSTOMIZE: the facts you want to remember about one player.
        private class PlayerRecord
        {
            public string LastName = "";
            public int Visits;
            public string LastSeenUtc = "";
        }

        // The whole file. Keep a version number so a later release can migrate old files.
        // Classes stored with ReadObject need a parameterless constructor (the default one is fine).
        private class StoredData
        {
            public int SchemaVersion = 1;
            // Key: the player's Steam ID as text. Never key by display name, names can change.
            public Dictionary<string, PlayerRecord> Players = new Dictionary<string, PlayerRecord>();
        }

        private StoredData stored;

        // true when there are changes not yet written to disk.
        private bool dirty;

        // CUSTOMIZE: seconds between automatic saves. Writing files is slow, so do it rarely.
        private const float AutoSaveSeconds = 600f;

        private Timer saveTimer;

        // Loaded() runs after Init(). Read data here.
        private void Loaded()
        {
            LoadData();
        }

        private void OnServerInitialized()
        {
            // Also record players who were already online when the plugin was (re)loaded.
            foreach (BasePlayer player in BasePlayer.activePlayerList) Touch(player);

            saveTimer = timer.Every(AutoSaveSeconds, SaveIfDirty);
        }

        // Save when the server saves its world, and when the plugin unloads.
        private void OnServerSave()
        {
            SaveIfDirty();
        }

        private void Unload()
        {
            if (saveTimer != null) saveTimer.Destroy();
            saveTimer = null;
            SaveIfDirty();
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            Touch(player);
        }

        // Update or create the player's record.
        private void Touch(BasePlayer player)
        {
            if (player == null || stored == null) return;

            PlayerRecord record;
            if (!stored.Players.TryGetValue(player.UserIDString, out record))
            {
                record = new PlayerRecord();
                stored.Players[player.UserIDString] = record;
            }

            record.LastName = player.displayName ?? "";
            record.Visits++;
            record.LastSeenUtc = DateTime.UtcNow.ToString("o");
            dirty = true;
        }

        [ChatCommand("visits")]
        private void VisitsCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null || stored == null) return;

            PlayerRecord record;
            if (!stored.Players.TryGetValue(player.UserIDString, out record))
            {
                player.ChatMessage("No record for you yet.");
                return;
            }
            player.ChatMessage("You have connected " + record.Visits + " time(s). Last seen (UTC): " + record.LastSeenUtc);
        }

        #region Data helpers

        private void LoadData()
        {
            try
            {
                // ReadObject creates and writes a default object when the file does not exist.
                // It throws when the file contains malformed JSON, so we catch that.
                stored = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(Name);
            }
            catch (Exception ex)
            {
                PrintWarning("Stored data could not be read (" + ex.GetType().Name + "). Starting empty. "
                    + "Copy the damaged file now if you want to repair it: the next save replaces it.");
            }
            if (stored == null) stored = new StoredData();
            if (stored.Players == null) stored.Players = new Dictionary<string, PlayerRecord>();
        }

        private void SaveIfDirty()
        {
            if (!dirty || stored == null) return;
            Interface.Oxide.DataFileSystem.WriteObject(Name, stored);
            dirty = false;
        }

        #endregion
    }
}
```


## Localization

Keep player messages in a language file so owners can reword and translate them.

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// LocalizationTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: player-facing messages stored in a language file instead of the source code,
// so server owners can reword or translate them without recompiling.
// Framework:    Oxide-style RustPlugin. Carbon also loads Oxide-style source plugins,
//               but this project has not verified that.
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// Search for "CUSTOMIZE:" to find every place you are expected to change.
//
// The English file is written on first load to oxide/lang/en/LocalizationTemplate.json
// (the Carbon folder is not verified by this project). To translate, copy it to
// oxide/lang/<code>/LocalizationTemplate.json (for example oxide/lang/fr/) and edit the values.
// Keep the keys and the {0} markers.
// Players get the server language unless a language was set for them.

using System;
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("LocalizationTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: all player messages come from a language file.")]
    public class LocalizationTemplate : RustPlugin
    {
        // Message keys as constants, so a typo is a compile error instead of a silent missing text.
        private const string MsgWelcome = "Welcome";
        private const string MsgUsage = "Usage";
        private const string MsgGreeting = "Greeting";
        private const string MsgNoPlayer = "NoPlayer";

        // Called by Oxide to learn the default (English) texts. If a key is missing from the
        // file the owner has, these defaults are added.
        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                // CUSTOMIZE: one entry per message. {0}, {1} are filled in by Msg().
                [MsgWelcome] = "Welcome, {0}! Type /greet <player> to say hello.",
                [MsgUsage] = "Usage: /greet <part of a player name>",
                [MsgGreeting] = "{0} says hello to {1}.",
                [MsgNoPlayer] = "No online player matches '{0}'."
            }, this, "en");
        }

        // One helper that every message goes through. userId selects the player's language.
        // Pass null for server-console output (it then uses the server language).
        private string Msg(string key, string userId = null, params object[] args)
        {
            string template = lang.GetMessage(key, this, userId);
            try
            {
                return args.Length == 0 ? template : string.Format(template, args);
            }
            catch (FormatException)
            {
                // A translator removed or mistyped a {0}. Show the raw text rather than crash.
                return template;
            }
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null || !player.IsConnected) return;
            player.ChatMessage(Msg(MsgWelcome, player.UserIDString, player.displayName));
        }

        [ChatCommand("greet")]
        private void GreetCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            if (args.Length != 1 || args[0].Length < 2 || args[0].Length > 32)
            {
                player.ChatMessage(Msg(MsgUsage, player.UserIDString));
                return;
            }

            BasePlayer target = null;
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate != null && candidate.displayName != null &&
                    candidate.displayName.IndexOf(args[0], StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    target = candidate;
                    break;
                }
            }

            if (target == null)
            {
                player.ChatMessage(Msg(MsgNoPlayer, player.UserIDString, args[0]));
                return;
            }

            // Each recipient gets the text in their own language.
            target.ChatMessage(Msg(MsgGreeting, target.UserIDString, player.displayName, target.displayName));
            player.ChatMessage(Msg(MsgGreeting, player.UserIDString, player.displayName, target.displayName));
        }

        // Developer log lines do not need localizing. Only text shown to players does.
        private void OnServerInitialized()
        {
            Puts("LocalizationTemplate is ready.");
        }
    }
}
```


## Timers

Once, Every and Repeat timers, a per-player countdown and correct clean-up on unload.

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// TimersTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: the three plugin timers (Once, Every, Repeat), a per-player countdown that is
// cancelled correctly, and clean-up in Unload.
// Framework:    Oxide-style RustPlugin. Carbon also loads Oxide-style source plugins,
//               but this project has not verified that.
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// Search for "CUSTOMIZE:" to find every place you are expected to change.
//
// Timer callbacks run on the main server thread, like hooks. Keep them short: a slow callback
// delays the whole server for every player.

using System;
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("TimersTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: Once, Every and Repeat timers with safe clean-up.")]
    public class TimersTemplate : RustPlugin
    {
        // CUSTOMIZE: seconds between the repeating announcements (300 = every five minutes).
        private const float AnnounceIntervalSeconds = 300f;

        // CUSTOMIZE: how many seconds the /countdown command counts down from.
        private const int CountdownFrom = 5;

        // A timer you started and want to stop later must be kept in a field.
        private Timer announceTimer;

        // One countdown per player. Key: Steam ID as text.
        private readonly Dictionary<string, Timer> countdowns = new Dictionary<string, Timer>();

        private void OnServerInitialized()
        {
            // Every(seconds, action): runs again and again until destroyed or the plugin unloads.
            announceTimer = timer.Every(AnnounceIntervalSeconds, Announce);

            // Once(seconds, action): runs one time. We do not need to keep this one,
            // because it ends by itself.
            timer.Once(5f, () => Puts("Startup check finished."));
        }

        private void Announce()
        {
            // CUSTOMIZE: the repeating message.
            PrintToChat("TimersTemplate: this message repeats.");
        }

        [ChatCommand("countdown")]
        private void CountdownCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            // Refuse a second countdown instead of stacking timers.
            Timer existing;
            if (countdowns.TryGetValue(player.UserIDString, out existing) && existing != null && !existing.Destroyed)
            {
                player.ChatMessage("A countdown is already running.");
                return;
            }

            string userId = player.UserIDString;
            int step = CountdownFrom;

            // Repeat(interval, repeats, action): runs a fixed number of times, then stops.
            // The callback must NOT keep the player object. A player can disconnect while the timer
            // is waiting, so look the player up again each time.
            Timer countdown = timer.Repeat(1f, CountdownFrom + 1, () =>
            {
                BasePlayer current = FindById(userId);
                if (current == null)
                {
                    // Player left: stop and forget.
                    StopCountdown(userId);
                    return;
                }

                current.ChatMessage(step > 0 ? step.ToString() : "Go!");
                step--;
                if (step < 0) StopCountdown(userId);
            });
            countdowns[userId] = countdown;
        }

        private void StopCountdown(string userId)
        {
            Timer t;
            if (!countdowns.TryGetValue(userId, out t)) return;
            if (t != null && !t.Destroyed) t.Destroy();
            countdowns.Remove(userId);
        }

        // A player who leaves should not leave a timer behind.
        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            StopCountdown(player.UserIDString);
        }

        // Look a player up by Steam ID text. Returns null when they are offline.
        private BasePlayer FindById(string userId)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate != null && candidate.UserIDString == userId) return candidate;
            }
            return null;
        }

        // Oxide destroys timers created through the plugin's timer field when the plugin unloads
        // (per the Oxide source), but destroying your own is explicit, and Carbon behaviour on
        // unload is not verified. Do it anyway.
        private void Unload()
        {
            if (announceTimer != null && !announceTimer.Destroyed) announceTimer.Destroy();
            announceTimer = null;

            foreach (Timer t in countdowns.Values)
            {
                if (t != null && !t.Destroyed) t.Destroy();
            }
            countdowns.Clear();
        }
    }
}
```


## Custom user interface

A CUI panel with buttons whose handlers re-check permissions and validate input.

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// CuiTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: a small custom user interface (CUI) panel with a title, text and two buttons,
// opened by a command and removed on close, disconnect and unload.
// Framework:    Oxide-style RustPlugin using Oxide.Game.Rust.Cui. Carbon ships the same
//               CuiHelper namespace, but this project has not verified this template on Carbon.
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// Search for "CUSTOMIZE:" to find every place you are expected to change.
//
// SECURITY RULE (Academy guidance): a button runs an ordinary console command. A client can send
// the same command without ever seeing the button, so hiding a button is NOT access control.
// Every button handler below looks up the caller, checks the permission and validates the
// arguments again.

using System;
using System.Collections.Generic;
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("CuiTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: a custom UI panel with safe button handlers.")]
    public class CuiTemplate : RustPlugin
    {
        // The name of the panel. Naming it lets us remove it later. Start with the plugin name so
        // it cannot clash with another plugin's elements.
        private const string PanelName = "CuiTemplate.Panel";

        // Console commands the buttons run. Keep the plugin name as a prefix.
        private const string CloseCommand = "cuitemplate.close";
        private const string ClickCommand = "cuitemplate.click";

        private const string PermUse = "cuitemplate.use";

        // Steam IDs of the players who currently see the panel, so we can remove it for them.
        private readonly HashSet<string> open = new HashSet<string>();

        private int clicks;

        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
        }

        [ChatCommand("cui_demo")]
        private void OpenCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You need the " + PermUse + " permission.");
                return;
            }
            ShowPanel(player);
        }

        private void ShowPanel(BasePlayer player)
        {
            // Destroy first so opening twice never stacks two panels.
            CuiHelper.DestroyUi(player, PanelName);

            CuiElementContainer container = new CuiElementContainer();

            // Background panel. Anchors are fractions of the parent from 0 (left/bottom) to 1 (right/top).
            // They are strings with two numbers. "Overlay" is the top layer in front of most Rust UI.
            container.Add(new CuiPanel
            {
                // CUSTOMIZE: background colour as "red green blue alpha", each 0 to 1.
                Image = { Color = "0.1 0.1 0.12 0.92" },
                RectTransform = { AnchorMin = "0.35 0.35", AnchorMax = "0.65 0.65" },
                CursorEnabled = true // shows the mouse cursor so the player can click buttons
            }, "Overlay", PanelName);

            // Title label, a child of the panel.
            container.Add(new CuiLabel
            {
                // CUSTOMIZE: the title text.
                Text = { Text = "CuiTemplate", FontSize = 20, Align = TextAnchor.MiddleCenter },
                RectTransform = { AnchorMin = "0 0.75", AnchorMax = "1 0.95" }
            }, PanelName);

            container.Add(new CuiLabel
            {
                Text = { Text = "Clicks so far: " + clicks, FontSize = 14, Align = TextAnchor.MiddleCenter },
                RectTransform = { AnchorMin = "0 0.45", AnchorMax = "1 0.7" }
            }, PanelName);

            // Click button: runs "cuitemplate.click 1" as a console command when pressed.
            container.Add(new CuiButton
            {
                Button = { Command = ClickCommand + " 1", Color = "0.2 0.45 0.25 1" },
                RectTransform = { AnchorMin = "0.1 0.08", AnchorMax = "0.45 0.3" },
                Text = { Text = "Click", FontSize = 14, Align = TextAnchor.MiddleCenter }
            }, PanelName);

            // Close button.
            container.Add(new CuiButton
            {
                Button = { Command = CloseCommand, Color = "0.55 0.2 0.2 1" },
                RectTransform = { AnchorMin = "0.55 0.08", AnchorMax = "0.9 0.3" },
                Text = { Text = "Close", FontSize = 14, Align = TextAnchor.MiddleCenter }
            }, PanelName);

            // AddUi returns false when the player is gone. Only remember players who got the panel.
            if (CuiHelper.AddUi(player, container)) open.Add(player.UserIDString);
        }

        // The handlers receive a ConsoleSystem.Arg. arg.Player() gives the caller.
        // UNVERIFIED: arg.Player() and arg.Args come from the game's own assemblies. Confirm in your IDE.
        [ConsoleCommand(CloseCommand)]
        private void CloseHandler(ConsoleSystem.Arg arg)
        {
            BasePlayer player = arg.Player();
            if (player == null) return;
            ClosePanel(player);
        }

        [ConsoleCommand(ClickCommand)]
        private void ClickHandler(ConsoleSystem.Arg arg)
        {
            BasePlayer player = arg.Player();
            if (player == null) return;

            // Re-check permission: this command can be typed by hand.
            if (!permission.UserHasPermission(player.UserIDString, PermUse)) return;

            // Re-check state: only players who were shown the panel may click.
            if (!open.Contains(player.UserIDString)) return;

            // Validate the argument. Never assume it is the "1" our button sends.
            int amount;
            if (arg.Args == null || arg.Args.Length != 1 || !int.TryParse(arg.Args[0], out amount) || amount != 1)
                return;

            clicks += amount;
            ShowPanel(player); // redraw with the new number
        }

        private void ClosePanel(BasePlayer player)
        {
            CuiHelper.DestroyUi(player, PanelName);
            open.Remove(player.UserIDString);
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            open.Remove(player.UserIDString);
        }

        // Leaving panels behind after a reload leaves players with a stuck cursor and a dead UI.
        private void Unload()
        {
            foreach (BasePlayer player in BasePlayer.activePlayerList)
            {
                if (player != null) CuiHelper.DestroyUi(player, PanelName);
            }
            open.Clear();
        }
    }
}
```


## Plugin dependencies

Use another plugin through PluginReference and keep working when it is missing or unloads.

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// DependenciesTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: talking to another plugin through [PluginReference], and still working when
// that plugin is missing, loaded late or unloaded.
// Framework:    Oxide-style RustPlugin. Carbon also loads Oxide-style source plugins,
//               but this project has not verified that (including its handling of the
//               dependency comment line described below).
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// Search for "CUSTOMIZE:" to find every place you are expected to change.
//
// OPTIONAL versus HARD dependency:
//  - This template treats the other plugin as OPTIONAL: it works without it.
//  - To make a dependency mandatory on Oxide, put a comment line at the top of the file that
//    starts with the word Requires, a colon and the plugin name (see the Oxide attributes guide).
//    Then the plugin refuses to start when that plugin is not installed. This template does not
//    include that line on purpose.
// The example partner plugin is "Economics", which exists on uMod. Its method names and
// signatures below are NOT verified by this project: see the UNVERIFIED notes.

using System;
using Oxide.Core.Plugins;

namespace Oxide.Plugins
{
    [Info("DependenciesTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: optional use of another plugin through PluginReference.")]
    public class DependenciesTemplate : RustPlugin
    {
        // The field name must equal the other plugin's name. Oxide fills it in when that plugin is
        // loaded and sets it back to null when it unloads. It is null whenever the plugin is absent.
        // CUSTOMIZE: the partner plugin's exact name.
        [PluginReference]
        private Plugin Economics;

        private void OnServerInitialized()
        {
            // Check dependencies here or later, not in Init(): the reference may not be set yet in Init().
            if (Economics == null)
                Puts("Economics is not loaded. Balance features are switched off until it loads.");
            else
                Puts("Economics found. Balance features are on.");
        }

        // Hooks fired by Oxide when ANY plugin loads or unloads. Handy for logging.
        // Note: Oxide sets or clears the [PluginReference] field itself.
        private void OnPluginLoaded(Plugin plugin)
        {
            if (plugin != null && plugin.Name == "Economics") Puts("Economics loaded.");
        }

        private void OnPluginUnloaded(Plugin plugin)
        {
            if (plugin != null && plugin.Name == "Economics") Puts("Economics unloaded. Balance features are off.");
        }

        [ChatCommand("mybalance")]
        private void BalanceCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            // 1. The plugin may be missing. Always test before use.
            if (Economics == null)
            {
                player.ChatMessage("Balances are not available right now.");
                return;
            }

            // 2. The call may fail or return something unexpected. Be defensive.
            double balance;
            if (!TryGetBalance(player.UserIDString, out balance))
            {
                player.ChatMessage("Your balance could not be read.");
                return;
            }
            player.ChatMessage("Your balance: " + balance.ToString("0.##"));
        }

        // All contact with the other plugin lives in ONE method, so when its API changes you fix
        // one place. Call(name, args) finds a public method by name and runs it.
        // UNVERIFIED: the method name "Balance", the argument type (string id here) and the numeric
        // result type belong to the Economics plugin, not to Oxide. Read the partner plugin's page
        // and source, then adjust. The conversion below tolerates several numeric result types.
        private bool TryGetBalance(string userId, out double balance)
        {
            balance = 0;
            if (Economics == null) return false;
            try
            {
                object result = Economics.Call("Balance", userId);
                if (result == null) return false;
                balance = Convert.ToDouble(result);
                return true;
            }
            catch (Exception ex)
            {
                // The other plugin threw, or the result was not a number.
                PrintWarning("Economics call failed: " + ex.GetType().Name);
                PrintWarning("Check that the Economics plugin is loaded and that its API matches the calls in this plugin.");
                return false;
            }
        }

        // Finding a plugin by name without a field: plugins.Find returns null when it is not loaded.
        [ConsoleCommand("dependenciestemplate.status")]
        private void StatusConsoleCommand(ConsoleSystem.Arg arg)
        {
            // Read-only status, so no permission is needed here; keep privileged actions out of it.
            Plugin found = plugins.Find("Economics");
            arg.ReplyWith("Economics via plugins.Find: " + (found != null ? "loaded" : "not loaded"));
        }
    }
}
```


## External integrations

Web requests with a timeout, defensive parsing and a webhook secret kept in config.

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// IntegrationsTemplate.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: calling an outside web service safely. One GET with a timeout and defensive
// JSON parsing, and one POST to a Discord-style webhook whose URL is a secret kept in the
// configuration file. While a URL is empty the plugin sends nothing.
// Framework:    Oxide-style RustPlugin. Carbon also loads Oxide-style source plugins,
//               but this project has not verified that.
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// Search for "CUSTOMIZE:" to find every place you are expected to change.
//
// SECURITY NOTES
//  - A webhook URL contains its own token. Anyone who has it can post to your channel. Keep it
//    only in the config file. Never put it in source code, logs, chat or screenshots.
//  - Oxide's web request library accepts all TLS certificates (seen in the develop-branch source),
//    so a network attacker could read or alter requests. Do not send secrets you would not
//    send over an untrusted link, and only call hosts you control or trust.
//  - Never put player-typed text into a URL or request without validating and limiting it.

using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;
using Oxide.Core.Libraries;

namespace Oxide.Plugins
{
    [Info("IntegrationsTemplate", "WildCat Studio", "1.0.0")]
    [Description("Starter template: web requests with timeouts, defensive parsing and a secret kept in config.")]
    public class IntegrationsTemplate : RustPlugin
    {
        private const string PermAdmin = "integrationstemplate.admin";

        // CUSTOMIZE: seconds before a request is given up. The library default is 30 when 0 is passed.
        private const float TimeoutSeconds = 10f;

        // Discord limits message text to 2000 characters. Stay below it.
        private const int MaxMessageLength = 1800;

        private Configuration config;

        // Remember the last send so we cannot flood the service.
        private DateTime lastSendUtc = DateTime.MinValue;

        private class Configuration
        {
            // The URL stays empty by default, so the plugin does nothing until the owner sets it.
            [JsonProperty("Webhook URL (keep secret)")]
            public string WebhookUrl = "";

            [JsonProperty("Status URL")]
            public string StatusUrl = "";

            [JsonProperty("Minimum seconds between webhook messages")]
            public int MinSecondsBetween = 5;
        }

        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();
            try
            {
                config = Config.ReadObject<Configuration>();
                if (config == null) throw new Exception("the configuration file is empty");
                if (config.MinSecondsBetween < 1) config.MinSecondsBetween = 5;
            }
            catch (Exception ex)
            {
                PrintWarning("Configuration could not be read (" + ex.GetType().Name + "). Using defaults.");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                LoadDefaultConfig();
            }
            SaveConfig();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        private void Init()
        {
            permission.RegisterPermission(PermAdmin, this);
        }

        // ----- POST: send a message to a webhook ---------------------------------------------

        // Returns true only when a request was really queued, so the caller can tell the truth.
        private bool SendWebhook(string text)
        {
            // Do nothing when unset. Never log the URL itself.
            if (string.IsNullOrWhiteSpace(config.WebhookUrl)) return false;
            if (string.IsNullOrWhiteSpace(text)) return false;

            // The URL came from a file a person edited. Accept only https.
            if (!config.WebhookUrl.StartsWith("https://", StringComparison.OrdinalIgnoreCase))
            {
                PrintWarning("Webhook URL must start with https://. Nothing was sent.");
                return false;
            }

            // Simple rate limit.
            if ((DateTime.UtcNow - lastSendUtc).TotalSeconds < config.MinSecondsBetween) return false;
            lastSendUtc = DateTime.UtcNow;

            if (text.Length > MaxMessageLength) text = text.Substring(0, MaxMessageLength);

            // Build the JSON with a serializer, never by gluing strings, so quotes in the text
            // cannot break the body or inject fields.
            string body = JsonConvert.SerializeObject(new Dictionary<string, string> { { "content", text } });

            // UNVERIFIED: that this exact Content-Type header is required for the webhook; it is
            // the usual value for a JSON body. Confirm in the service's own documentation.
            var headers = new Dictionary<string, string> { { "Content-Type", "application/json" } };

            webrequest.Enqueue(config.WebhookUrl, body, (int code, string response) =>
            {
                // The callback runs on the main thread. Code 0 means the network failed or timed out.
                // Codes 200 to 299 mean success; Discord answers 204 with an empty body. 429 means rate limited.
                if (code >= 200 && code < 300) return;
                if (code == 429) PrintWarning("Webhook is being rate limited. Increase the minimum seconds between messages.");
                else PrintWarning("Webhook failed with code " + code + ".");
            }, this, RequestMethod.POST, headers, TimeoutSeconds);
            return true;
        }

        // ----- GET: read a small JSON document ------------------------------------------------

        private void CheckStatus(Action<string> reply)
        {
            if (string.IsNullOrWhiteSpace(config.StatusUrl))
            {
                reply("No status URL is configured.");
                return;
            }
            // Same rule as the webhook: the URL came from an edited file, so accept only https.
            if (!config.StatusUrl.StartsWith("https://", StringComparison.OrdinalIgnoreCase))
            {
                reply("The status URL must start with https://.");
                return;
            }

            webrequest.Enqueue(config.StatusUrl, null, (int code, string response) =>
            {
                // 1. Check the status code first. Any 4xx or 5xx also arrives here.
                if (code != 200 || string.IsNullOrEmpty(response))
                {
                    reply("Status request failed (code " + code + ").");
                    return;
                }

                // 2. Parse defensively. The other side can send anything.
                try
                {
                    JObject json = JObject.Parse(response);
                    // CUSTOMIZE: the field your service returns. Missing fields give null, not a crash.
                    string status = (string)json["status"];
                    if (string.IsNullOrEmpty(status) || status.Length > 100) status = "unknown";
                    reply("Service status: " + status);
                }
                catch (Exception)
                {
                    reply("Status response was not valid JSON.");
                }
            }, this, RequestMethod.GET, null, TimeoutSeconds);
        }

        // ----- Commands -----------------------------------------------------------------------

        [ChatCommand("integration_status")]
        private void StatusCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                player.ChatMessage("You need the " + PermAdmin + " permission.");
                return;
            }

            string userId = player.UserIDString;
            CheckStatus(message =>
            {
                // The callback runs later. The player may be gone, so look them up again.
                foreach (BasePlayer p in BasePlayer.activePlayerList)
                {
                    if (p != null && p.UserIDString == userId) { p.ChatMessage(message); return; }
                }
            });
        }

        [ChatCommand("integration_notify")]
        private void NotifyCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                player.ChatMessage("You need the " + PermAdmin + " permission.");
                return;
            }
            if (args.Length == 0)
            {
                player.ChatMessage("Usage: /integration_notify <text>");
                return;
            }

            // Only send text that came from a trusted admin, and send only the text, not the player's ID.
            if (string.IsNullOrWhiteSpace(config.WebhookUrl))
                player.ChatMessage("No webhook is configured, nothing was sent.");
            else if (SendWebhook(string.Join(" ", args)))
                player.ChatMessage("Message queued.");
            else
                player.ChatMessage("Nothing was sent. Wait a few seconds and check the webhook URL starts with https://.");
        }
    }
}
```


## Professional structure

A full plugin skeleton organised in regions for config, data, language, hooks, commands, UI and cleanup.

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// ProfessionalPlugin.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: a full plugin skeleton with the layout used in maintainable plugins: constants,
// permissions, configuration, data, language, lifecycle, hooks, commands, helpers, user interface
// and clean-up, each in its own region. Replace the small demo feature (a "pat" counter) with yours.
// Framework:    Oxide-style RustPlugin. Carbon also loads Oxide-style source plugins,
//               but this project has not verified that.
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// Search for "CUSTOMIZE:" to find every place you are expected to change.
// Before publishing: bump the version in [Info] on every change, keep a CHANGELOG.md, choose
// an open-source licence, and never include game or framework DLLs with your source.

using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core;
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("ProfessionalPlugin", "WildCat Studio", "1.0.0")]
    [Description("Starter template: a structured plugin with config, data, language, commands and UI.")]
    public class ProfessionalPlugin : RustPlugin
    {
        #region Constants

        // CUSTOMIZE: names. The prefix is the lowercase plugin name.
        private const string PermUse = "professionalplugin.use";
        private const string PermAdmin = "professionalplugin.admin";
        private const string PanelName = "ProfessionalPlugin.Panel";
        private const string CloseCommand = "professionalplugin.close";

        // Message keys
        private const string MsgNoPermission = "NoPermission";
        private const string MsgPatted = "Patted";
        private const string MsgDisabled = "Disabled";

        #endregion

        #region Configuration

        private Configuration config;

        private class Configuration
        {
            [JsonProperty("Enabled")]
            public bool Enabled = true;

            // CUSTOMIZE: your settings.
            [JsonProperty("Maximum pats per player")]
            public int MaxPats = 100;

            [JsonProperty("Save interval seconds")]
            public float SaveSeconds = 600f;
        }

        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();
            try
            {
                config = Config.ReadObject<Configuration>();
                if (config == null) throw new Exception("the configuration file is empty");
                if (config.MaxPats < 1 || config.MaxPats > 100000) config.MaxPats = 100;
                if (config.SaveSeconds < 30f) config.SaveSeconds = 600f;
            }
            catch (Exception ex)
            {
                PrintWarning("Configuration could not be read (" + ex.GetType().Name + "). Using defaults.");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                LoadDefaultConfig();
            }
            SaveConfig();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        #endregion

        #region Data

        // CUSTOMIZE: what you store. Keys are Steam IDs as text.
        private class StoredData
        {
            public int SchemaVersion = 1;
            public Dictionary<string, int> Pats = new Dictionary<string, int>();
        }

        private StoredData stored;
        private bool dirty;
        private Timer saveTimer;

        private void LoadData()
        {
            try
            {
                stored = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(Name);
            }
            catch (Exception ex)
            {
                PrintWarning("Stored data could not be read (" + ex.GetType().Name + "). Starting empty.");
            }
            if (stored == null) stored = new StoredData();
            if (stored.Pats == null) stored.Pats = new Dictionary<string, int>();
        }

        private void SaveData()
        {
            if (!dirty || stored == null) return;
            Interface.Oxide.DataFileSystem.WriteObject(Name, stored);
            dirty = false;
        }

        #endregion

        #region Localization

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                // CUSTOMIZE: player-facing texts. {0}, {1} are filled in by Msg().
                [MsgNoPermission] = "You do not have permission to use this command.",
                [MsgPatted] = "You have patted {0} time(s). Limit: {1}.",
                [MsgDisabled] = "This feature is switched off."
            }, this, "en");
        }

        private string Msg(string key, string userId, params object[] args)
        {
            string template = lang.GetMessage(key, this, userId);
            try { return args.Length == 0 ? template : string.Format(template, args); }
            catch (FormatException) { return template; }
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
            LoadData(); // config and language files are available from Loaded() onward
        }

        private void OnServerInitialized()
        {
            saveTimer = timer.Every(config.SaveSeconds, SaveData);
        }

        #endregion

        #region Hooks

        private void OnServerSave()
        {
            SaveData();
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            // CUSTOMIZE: forget per-session state for this player here.
            DestroyUi(player);
        }

        #endregion

        #region Commands

        [ChatCommand("pat")]
        private void PatCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!config.Enabled) { player.ChatMessage(Msg(MsgDisabled, player.UserIDString)); return; }
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage(Msg(MsgNoPermission, player.UserIDString));
                return;
            }

            int count = AddPat(player.UserIDString);
            player.ChatMessage(Msg(MsgPatted, player.UserIDString, count, config.MaxPats));
            ShowPanel(player, count);
        }

        // Admin console command: professionalplugin.reset <steamid>
        [ConsoleCommand("professionalplugin.reset")]
        private void ResetConsoleCommand(ConsoleSystem.Arg arg)
        {
            BasePlayer caller = arg.Player(); // null from the server console (confirm in your IDE)
            if (caller == null)
            {
                // An unidentified caller (server console, RCON or anything unexpected) is never trusted.
                arg.ReplyWith("This command needs an identified caller.");
                return;
            }

            if (!permission.UserHasPermission(caller.UserIDString, PermAdmin))
            {
                arg.ReplyWith(Msg(MsgNoPermission, caller.UserIDString));
                return;
            }

            // Validate: exactly one argument, 17 digits like a Steam ID.
            if (arg.Args == null || arg.Args.Length != 1 || !IsSteamId(arg.Args[0]))
            {
                arg.ReplyWith("Usage: professionalplugin.reset <17-digit Steam ID>");
                return;
            }

            if (stored != null && stored.Pats.Remove(arg.Args[0])) dirty = true;
            arg.ReplyWith("Reset done.");
        }

        #endregion

        #region Helpers

        private int AddPat(string userId)
        {
            int count;
            stored.Pats.TryGetValue(userId, out count);
            if (count < config.MaxPats) count++;
            stored.Pats[userId] = count;
            dirty = true;
            return count;
        }

        private static bool IsSteamId(string text)
        {
            if (string.IsNullOrEmpty(text) || text.Length != 17) return false;
            foreach (char c in text)
            {
                if (c < '0' || c > '9') return false;
            }
            return true;
        }

        #endregion

        #region User interface

        private void ShowPanel(BasePlayer player, int count)
        {
            CuiHelper.DestroyUi(player, PanelName);
            CuiElementContainer container = new CuiElementContainer();
            container.Add(new CuiPanel
            {
                Image = { Color = "0.1 0.1 0.12 0.9" },
                RectTransform = { AnchorMin = "0.4 0.45", AnchorMax = "0.6 0.6" },
                CursorEnabled = true
            }, "Overlay", PanelName);
            container.Add(new CuiLabel
            {
                Text = { Text = "Pats: " + count, FontSize = 16, Align = TextAnchor.MiddleCenter },
                RectTransform = { AnchorMin = "0 0.4", AnchorMax = "1 1" }
            }, PanelName);
            container.Add(new CuiButton
            {
                Button = { Command = CloseCommand, Color = "0.55 0.2 0.2 1" },
                RectTransform = { AnchorMin = "0.3 0.05", AnchorMax = "0.7 0.35" },
                Text = { Text = "Close", FontSize = 12, Align = TextAnchor.MiddleCenter }
            }, PanelName);
            CuiHelper.AddUi(player, container);
        }

        private void DestroyUi(BasePlayer player)
        {
            CuiHelper.DestroyUi(player, PanelName);
        }

        // A close button needs no privilege, but it still resolves the caller and ignores nulls.
        // UNVERIFIED: arg.Player() comes from the game's own assemblies. Confirm in your IDE.
        [ConsoleCommand(CloseCommand)]
        private void CloseUiCommand(ConsoleSystem.Arg arg)
        {
            BasePlayer player = arg.Player();
            if (player == null) return;
            DestroyUi(player);
        }

        #endregion

        #region Cleanup

        private void Unload()
        {
            if (saveTimer != null && !saveTimer.Destroyed) saveTimer.Destroy();
            saveTimer = null;

            foreach (BasePlayer player in BasePlayer.activePlayerList)
            {
                if (player != null) DestroyUi(player);
            }

            SaveData();
            // Clear references so the old plugin instance can be collected.
            stored = null;
            config = null;
        }

        #endregion
    }
}
```


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
