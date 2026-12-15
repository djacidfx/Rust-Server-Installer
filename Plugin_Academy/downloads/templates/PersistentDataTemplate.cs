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
