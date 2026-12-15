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
    [Info("NoteKeeper", "WildCat Studio", "1.0.0")]
    [Description("Teaches null checks and try/catch with a tiny per-player note.")]
    public class NoteKeeper : RustPlugin
    {
        private const string UsePermission = "notekeeper.use";
        private const string DataName = "NoteKeeper";
        private const int MaxNoteLength = 100;

        // Key: player ID text. Value: the note.
        private Dictionary<string, string> notes;

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        private void Loaded()
        {
            LoadNotes();
        }

        private void Unload()
        {
            SaveNotes();
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            // '?.' and '??' keep a missing player from causing an error.
            string who = player?.displayName ?? "unknown player";
            Puts($"{who} connected; notes stored: {notes.Count}");
        }

        [ChatCommand("note")]
        private void NoteCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (args.Length == 0)
            {
                player.ChatMessage("Usage: /note <text>");
                return;
            }

            string text = string.Join(" ", args).Trim();
            if (text.Length == 0)
            {
                player.ChatMessage("Usage: /note <text>");
                return;
            }

            if (text.Length > MaxNoteLength)
            {
                text = text.Substring(0, MaxNoteLength);
            }

            notes[player.UserIDString] = text;
            player.ChatMessage("Note saved.");
        }

        [ChatCommand("mynote")]
        private void MyNoteCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            string text;
            if (notes.TryGetValue(player.UserIDString, out text))
            {
                player.ChatMessage($"Your note: {text}");
            }
            else
            {
                player.ChatMessage("You have no note yet. Use /note <text>.");
            }
        }

        private void LoadNotes()
        {
            try
            {
                if (Interface.Oxide.DataFileSystem.ExistsDatafile(DataName))
                {
                    // ReadObject throws if the JSON file is damaged.
                    notes = Interface.Oxide.DataFileSystem.ReadObject<Dictionary<string, string>>(DataName);
                }
            }
            catch (Exception ex)
            {
                // Log the real reason for the administrator, then carry on with an empty set.
                PrintWarning($"Could not read the data file {DataName}: {ex.GetType().Name}");
            }
            finally
            {
                // Runs whether the read worked or not: never leave 'notes' as null.
                if (notes == null)
                {
                    notes = new Dictionary<string, string>();
                }
            }
        }

        private void SaveNotes()
        {
            if (notes == null)
            {
                return;
            }

            try
            {
                Interface.Oxide.DataFileSystem.WriteObject(DataName, notes);
            }
            catch (Exception ex)
            {
                PrintWarning($"Could not save the data file {DataName}: {ex.GetType().Name}");
            }
        }
    }
}
