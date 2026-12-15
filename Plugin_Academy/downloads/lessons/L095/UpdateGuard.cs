// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("UpdateGuard", "WildCat Studio", "2.0.0")]
    [Description("Teaching example: notices updates and rollbacks and migrates configuration without overwriting choices")]
    public class UpdateGuard : RustPlugin
    {
        private const string PluginVersion = "2.0.0";        // keep in step with the Info attribute
        private const int CurrentConfigVersion = 2;
        private const string StateName = "UpdateGuard/state";
        private const string AdminPermission = "updateguard.admin";

        private class State
        {
            public string LastVersion = string.Empty;
            public int LastConfigVersion;
            public Dictionary<string, string> ConfigSnapshot = new Dictionary<string, string>();
        }

        private State state = new State();

        private Dictionary<string, object> GetDefaults()
        {
            Dictionary<string, object> defaults = new Dictionary<string, object>();
            defaults["ConfigVersion"] = CurrentConfigVersion;
            defaults["WelcomeMessage"] = "Welcome to the server.";
            defaults["MaxHomes"] = 3;                        // new in configuration version 2
            return defaults;
        }

        protected override void LoadDefaultConfig()
        {
            foreach (KeyValuePair<string, object> pair in GetDefaults())
            {
                Config[pair.Key] = pair.Value;
            }
        }

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
        }

        private void Loaded()
        {
            LoadState();

            if (state.LastVersion.Length == 0)
            {
                Puts($"First load of version {PluginVersion}.");
            }
            else if (state.LastVersion != PluginVersion)
            {
                PrintWarning($"Plugin version changed from {state.LastVersion} to {PluginVersion}. Make sure you have a backup of the config and data folders, then compare the configuration with your backup.");
            }

            int fileVersion = ReadConfigVersion();
            if (fileVersion > CurrentConfigVersion)
            {
                PrintWarning($"The configuration file has version {fileVersion}, but this plugin expects {CurrentConfigVersion}. A newer version wrote it, so this may be a rollback. New settings can be ignored and some may be lost if the plugin saves the file.");
            }
            else if (fileVersion < CurrentConfigVersion)
            {
                TakeSnapshot();
                Migrate(fileVersion);
            }

            state.LastVersion = PluginVersion;
            state.LastConfigVersion = fileVersion > CurrentConfigVersion ? fileVersion : CurrentConfigVersion;
            SaveState();
        }

        private int ReadConfigVersion()
        {
            object raw = Config["ConfigVersion"];
            if (raw == null)
            {
                return 0;                                     // a very old file with no version key
            }
            try
            {
                return Convert.ToInt32(raw);
            }
            catch (Exception)
            {
                PrintWarning("ConfigVersion is not a whole number. Treating the file as version 0.");
                return 0;
            }
        }

        // Saves the owner's current values for the known keys before anything is changed.
        private void TakeSnapshot()
        {
            state.ConfigSnapshot.Clear();
            foreach (KeyValuePair<string, object> pair in GetDefaults())
            {
                object current = Config[pair.Key];
                if (current != null)
                {
                    state.ConfigSnapshot[pair.Key] = current.ToString();
                }
            }
            Puts("Saved a snapshot of the known settings before migrating the configuration.");
        }

        // Adds only the settings that are missing. Existing values are never overwritten.
        private void Migrate(int fromVersion)
        {
            int added = 0;
            foreach (KeyValuePair<string, object> pair in GetDefaults())
            {
                if (pair.Key == "ConfigVersion")
                {
                    continue;
                }
                if (Config[pair.Key] == null)
                {
                    Config[pair.Key] = pair.Value;
                    added++;
                }
            }
            Config["ConfigVersion"] = CurrentConfigVersion;
            SaveConfig();
            PrintWarning($"Migrated the configuration from version {fromVersion} to {CurrentConfigVersion}. Added {added} new setting(s). Review the file.");
        }

        private void LoadState()
        {
            try
            {
                state = Interface.Oxide.DataFileSystem.ReadObject<State>(StateName);
                if (state == null)
                {
                    state = new State();
                }
                if (state.LastVersion == null)
                {
                    state.LastVersion = string.Empty;
                }
                if (state.ConfigSnapshot == null)
                {
                    state.ConfigSnapshot = new Dictionary<string, string>();
                }
            }
            catch (Exception ex)
            {
                state = new State();
                PrintWarning($"Could not read the state file ({ex.GetType().Name}). Starting fresh.");
            }
        }

        private void SaveState()
        {
            Interface.Oxide.DataFileSystem.WriteObject(StateName, state);
        }

        private void Unload()
        {
            SaveState();
        }

        [ChatCommand("guardstatus")]
        private void CmdStatus(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }
            player.ChatMessage($"UpdateGuard {PluginVersion}, configuration version {state.LastConfigVersion}, snapshot keys saved: {state.ConfigSnapshot.Count}.");
        }
    }
}
