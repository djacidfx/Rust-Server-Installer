// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using Oxide.Core;
using Oxide.Core.Database;

namespace Oxide.Plugins
{
    [Info("VisitCounter", "WildCat Studio", "1.0.0")]
    [Description("Counts how many times each player has joined, using a SQLite database.")]
    public class VisitCounter : RustPlugin
    {
        private const string UsePermission = "visitcounter.use";

        private Oxide.Core.SQLite.Libraries.SQLite sqlite;
        private Connection connection;
        private readonly Dictionary<string, DateTime> lastLookup = new Dictionary<string, DateTime>();

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        private void OnServerInitialized()
        {
            try
            {
                sqlite = Interface.Oxide.GetLibrary<Oxide.Core.SQLite.Libraries.SQLite>();
                connection = sqlite.OpenDb("VisitCounter.db", this);
                Sql create = Sql.Builder.Append(
                    "CREATE TABLE IF NOT EXISTS visits (steam_id TEXT PRIMARY KEY, visit_count INTEGER NOT NULL)");
                sqlite.ExecuteNonQuery(create, connection);
            }
            catch (Exception ex)
            {
                connection = null;
                PrintError("Database could not be opened: " + ex.GetType().Name);
                PrintWarning("Check that the data folder exists and is writable, and that no other program has the database open.");
            }
        }

        private void Unload()
        {
            if (sqlite != null && connection != null)
            {
                sqlite.CloseDb(connection);
                connection = null;
            }
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (connection == null)
            {
                return;
            }
            RecordVisit(player.UserIDString);
        }

        private void RecordVisit(string steamId)
        {
            Sql select = Sql.Builder.Append(
                "SELECT visit_count FROM visits WHERE steam_id = @0", steamId);

            sqlite.Query(select, connection, rows =>
            {
                try
                {
                    if (connection == null)
                    {
                        return;
                    }
                    if (rows == null || rows.Count == 0)
                    {
                        Sql insert = Sql.Builder.Append(
                            "INSERT INTO visits (steam_id, visit_count) VALUES (@0, @1)", steamId, 1);
                        sqlite.ExecuteNonQuery(insert, connection);
                    }
                    else
                    {
                        int count = Convert.ToInt32(rows[0]["visit_count"]);
                        Sql update = Sql.Builder.Append(
                            "UPDATE visits SET visit_count = @0 WHERE steam_id = @1", count + 1, steamId);
                        sqlite.ExecuteNonQuery(update, connection);
                    }
                }
                catch (Exception ex)
                {
                    PrintWarning("Could not record a visit: " + ex.GetType().Name);
                    PrintWarning("Check free disk space and that the database is not locked by another program.");
                }
            });
        }

        [ChatCommand("visits")]
        private void CmdVisits(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }
            if (connection == null)
            {
                player.ChatMessage("The visit counter is not available right now.");
                return;
            }

            DateTime last;
            if (lastLookup.TryGetValue(player.UserIDString, out last) && (DateTime.UtcNow - last).TotalSeconds < 10)
            {
                player.ChatMessage("Please wait a few seconds before asking again.");
                return;
            }
            lastLookup[player.UserIDString] = DateTime.UtcNow;

            Sql select = Sql.Builder.Append(
                "SELECT visit_count FROM visits WHERE steam_id = @0", player.UserIDString);

            sqlite.Query(select, connection, rows =>
            {
                if (player == null || !player.IsConnected)
                {
                    return;
                }
                try
                {
                    if (rows == null || rows.Count == 0)
                    {
                        player.ChatMessage("No visits are recorded for you yet.");
                        return;
                    }
                    int count = Convert.ToInt32(rows[0]["visit_count"]);
                    player.ChatMessage("You have joined this server " + count + " times.");
                }
                catch (Exception)
                {
                    player.ChatMessage("The visit counter gave an unreadable answer.");
                }
            });
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            lastLookup.Remove(player.UserIDString);
        }
    }
}
