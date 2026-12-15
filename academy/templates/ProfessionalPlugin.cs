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
