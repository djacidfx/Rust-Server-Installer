// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.Collections.Generic;
using System.Globalization;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("AdminToolkit", "WildCat Studio", "1.0.0")]
    [Description("Permission-controlled admin commands with validation and an audit trail.")]
    public class AdminToolkit : RustPlugin
    {
        private const string PermHeal = "admintoolkit.heal";
        private const string PermKick = "admintoolkit.kick";
        private const string PermGive = "admintoolkit.give";
        private const string PermPlayers = "admintoolkit.players";
        private const string PermAudit = "admintoolkit.audit";
        private const string PermProtected = "admintoolkit.protected";

        private const string ServerConsoleId = "server_console";
        private const string AuditFileName = "AdminToolkit_Audit";

        // Fail closed: a console command with no identified player is refused. Set this to true only after
        // you have tested on a private server that arg.Player() is null just for the server console and RCON.
        private bool allowServerConsole = false;

        private const int MaxAuditEntries = 500;
        private const int AuditPageSize = 10;
        private const int MaxReasonLength = 60;
        private const int MinAmount = 1;
        private const int MaxAmount = 1000;
        private const long MaxGivePerActor = 5000;
        private const int MinPartialLength = 3;
        private const int MaxCandidatesShown = 5;
        private const int MaxPlayersListed = 20;

        private static readonly HashSet<string> AllowedItems =
            new HashSet<string>(StringComparer.OrdinalIgnoreCase) { "wood", "stones", "metal.fragments", "scrap" };

        private readonly Dictionary<string, long> givenByActor = new Dictionary<string, long>();

        private AuditData audit = new AuditData();
        private string auditFile = AuditFileName;

        public class AuditEntry
        {
            public string Utc;
            public string Actor;
            public string Action;
            public string Target;
        }

        public class AuditData
        {
            public List<AuditEntry> Entries = new List<AuditEntry>();
        }

        private class Caller
        {
            public string Id;
            public Action<string> Reply;
        }

        private void Init()
        {
            permission.RegisterPermission(PermHeal, this);
            permission.RegisterPermission(PermKick, this);
            permission.RegisterPermission(PermGive, this);
            permission.RegisterPermission(PermPlayers, this);
            permission.RegisterPermission(PermAudit, this);
            permission.RegisterPermission(PermProtected, this);
        }

        private void Loaded()
        {
            try
            {
                audit = Interface.Oxide.DataFileSystem.ReadObject<AuditData>(auditFile);
            }
            catch (Exception ex)
            {
                // Keep the damaged file for inspection and write new entries to a different file.
                auditFile = AuditFileName + "_" + DateTime.UtcNow.ToString("yyyyMMddHHmmss", CultureInfo.InvariantCulture);
                audit = new AuditData();
                PrintWarning("Audit file could not be read (" + ex.GetType().Name + "). Starting a new file: " + auditFile);
            }

            if (audit == null || audit.Entries == null)
            {
                audit = new AuditData();
            }
        }

        private void Unload()
        {
            SaveAudit();
            givenByActor.Clear();
        }

        // ---- Entry points: every route builds a Caller and calls Run. ----

        [ChatCommand("at_heal")]
        private void CmdHeal(BasePlayer player, string command, string[] args)
        {
            Run(FromPlayer(player), "heal", args);
        }

        [ChatCommand("at_kick")]
        private void CmdKick(BasePlayer player, string command, string[] args)
        {
            Run(FromPlayer(player), "kick", args);
        }

        [ChatCommand("at_give")]
        private void CmdGive(BasePlayer player, string command, string[] args)
        {
            Run(FromPlayer(player), "give", args);
        }

        [ChatCommand("at_players")]
        private void CmdPlayers(BasePlayer player, string command, string[] args)
        {
            Run(FromPlayer(player), "players", args);
        }

        [ChatCommand("at_audit")]
        private void CmdAudit(BasePlayer player, string command, string[] args)
        {
            Run(FromPlayer(player), "audit", args);
        }

        [ConsoleCommand("admintoolkit")]
        private void CmdConsole(ConsoleSystem.Arg arg)
        {
            string[] all = arg.Args ?? new string[0];
            if (all.Length == 0)
            {
                arg.ReplyWith("Usage: admintoolkit <heal|kick|give|players|audit> ...");
                return;
            }

            string[] rest = new string[all.Length - 1];
            Array.Copy(all, 1, rest, 0, rest.Length);
            Caller who = FromConsole(arg);
            if (who == null)
            {
                arg.ReplyWith("This command needs an identified caller.");
                return;
            }

            Run(who, all[0].ToLowerInvariant(), rest);
        }

        private Caller FromPlayer(BasePlayer player)
        {
            return new Caller { Id = player.UserIDString, Reply = text => player.ChatMessage(text) };
        }

        private Caller FromConsole(ConsoleSystem.Arg arg)
        {
            BasePlayer player = arg.Player();
            string id = null;
            if (player != null)
            {
                id = player.UserIDString;
            }
            else if (allowServerConsole)
            {
                id = ServerConsoleId;
            }

            if (id == null)
            {
                return null;
            }

            return new Caller { Id = id, Reply = text => arg.ReplyWith(text) };
        }

        // ---- The single shared code path. ----

        private void Run(Caller caller, string action, string[] args)
        {
            if (args == null)
            {
                args = new string[0];
            }

            switch (action)
            {
                case "heal":
                    DoHeal(caller, args);
                    break;
                case "kick":
                    DoKick(caller, args);
                    break;
                case "give":
                    DoGive(caller, args);
                    break;
                case "players":
                    DoPlayers(caller);
                    break;
                case "audit":
                    DoAudit(caller, args);
                    break;
                default:
                    caller.Reply("Unknown command.");
                    break;
            }
        }

        private bool Authorize(Caller caller, string perm)
        {
            if (permission.UserHasPermission(caller.Id, perm))
            {
                return true;
            }

            caller.Reply("You do not have permission to use this command.");
            Puts("DENIED " + caller.Id + " needs " + perm);
            return false;
        }

        private void DoHeal(Caller caller, string[] args)
        {
            if (!Authorize(caller, PermHeal))
            {
                return;
            }

            if (args.Length != 1)
            {
                caller.Reply("Usage: heal <SteamID or name>");
                return;
            }

            string error;
            BasePlayer target = ResolveTarget(args[0], out error);
            if (target == null)
            {
                caller.Reply(error);
                return;
            }

            target.health = target.MaxHealth();
            caller.Reply("Healed " + target.UserIDString + ".");
            Record(caller.Id, "heal", target.UserIDString);
        }

        private void DoKick(Caller caller, string[] args)
        {
            if (!Authorize(caller, PermKick))
            {
                return;
            }

            if (args.Length < 1)
            {
                caller.Reply("Usage: kick <SteamID or name> [reason]");
                return;
            }

            string error;
            BasePlayer target = ResolveTarget(args[0], out error);
            if (target == null)
            {
                caller.Reply(error);
                return;
            }

            if (target.UserIDString == caller.Id)
            {
                caller.Reply("You cannot kick yourself.");
                return;
            }

            if (permission.UserHasPermission(target.UserIDString, PermProtected))
            {
                caller.Reply("That player is protected and cannot be kicked.");
                return;
            }

            string reason = "Removed by staff";
            if (args.Length > 1)
            {
                reason = string.Join(" ", args, 1, args.Length - 1).Replace("<", string.Empty).Trim();
                if (reason.Length == 0)
                {
                    reason = "Removed by staff";
                }
                if (reason.Length > MaxReasonLength)
                {
                    reason = reason.Substring(0, MaxReasonLength);
                }
            }

            target.Kick(reason);
            caller.Reply("Kicked " + target.UserIDString + ".");
            Record(caller.Id, "kick", target.UserIDString);
        }

        private void DoGive(Caller caller, string[] args)
        {
            if (!Authorize(caller, PermGive))
            {
                return;
            }

            if (args.Length < 2 || args.Length > 3)
            {
                caller.Reply("Usage: give <SteamID or name> <item> [amount]");
                return;
            }

            string itemName = args[1].ToLowerInvariant();
            if (!AllowedItems.Contains(itemName))
            {
                caller.Reply("That item is not on the allowed list.");
                return;
            }

            int amount = 1;
            if (args.Length == 3 &&
                !int.TryParse(args[2], NumberStyles.None, CultureInfo.InvariantCulture, out amount))
            {
                caller.Reply("The amount must be a whole number made of digits only.");
                return;
            }

            if (amount < MinAmount || amount > MaxAmount)
            {
                caller.Reply("The amount must be between " + MinAmount + " and " + MaxAmount + ".");
                return;
            }

            string error;
            BasePlayer target = ResolveTarget(args[0], out error);
            if (target == null)
            {
                caller.Reply(error);
                return;
            }

            long already;
            givenByActor.TryGetValue(caller.Id, out already);
            if (caller.Id != ServerConsoleId && already + (long)amount > MaxGivePerActor)
            {
                caller.Reply("This would pass your give limit for this session.");
                return;
            }

            var item = ItemManager.CreateByName(itemName, amount);
            if (item == null)
            {
                caller.Reply("The game does not know that item.");
                return;
            }

            target.GiveItem(item);
            givenByActor[caller.Id] = already + amount;
            caller.Reply("Gave " + amount + " x " + itemName + " to " + target.UserIDString + ".");
            Record(caller.Id, "give " + amount + " " + itemName, target.UserIDString);
        }

        private void DoPlayers(Caller caller)
        {
            if (!Authorize(caller, PermPlayers))
            {
                return;
            }

            int total = 0;
            int shown = 0;
            foreach (BasePlayer connected in BasePlayer.activePlayerList)
            {
                total++;
                if (shown < MaxPlayersListed)
                {
                    caller.Reply(connected.UserIDString + "  " + SafeName(connected));
                    shown++;
                }
            }

            caller.Reply(total + " connected" + (total > shown ? ", " + (total - shown) + " not shown." : "."));
        }

        private void DoAudit(Caller caller, string[] args)
        {
            if (!Authorize(caller, PermAudit))
            {
                return;
            }

            int page = 1;
            if (args.Length > 0 &&
                (!int.TryParse(args[0], NumberStyles.None, CultureInfo.InvariantCulture, out page) || page < 1))
            {
                caller.Reply("Usage: audit [page number]");
                return;
            }

            int count = audit.Entries.Count;
            if (count == 0)
            {
                caller.Reply("The audit list is empty.");
                return;
            }

            int pages = (count + AuditPageSize - 1) / AuditPageSize;
            if (page > pages)
            {
                caller.Reply("There are only " + pages + " page(s).");
                return;
            }

            int end = count - (page - 1) * AuditPageSize;
            int start = Math.Max(0, end - AuditPageSize);
            for (int i = end - 1; i >= start; i--)
            {
                AuditEntry e = audit.Entries[i];
                caller.Reply(e.Utc + " " + e.Actor + " " + e.Action + " " + e.Target);
            }
            caller.Reply("Page " + page + " of " + pages);
        }

        // ---- Helpers. ----

        private BasePlayer ResolveTarget(string text, out string error)
        {
            error = null;

            ulong id;
            if (ulong.TryParse(text, NumberStyles.None, CultureInfo.InvariantCulture, out id))
            {
                foreach (BasePlayer candidate in BasePlayer.activePlayerList)
                {
                    if (candidate.userID == id)
                    {
                        return candidate;
                    }
                }
                error = "No connected player has that SteamID.";
                return null;
            }

            List<BasePlayer> exact = new List<BasePlayer>();
            List<BasePlayer> partial = new List<BasePlayer>();
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                string name = candidate.displayName ?? string.Empty;
                if (string.Equals(name, text, StringComparison.OrdinalIgnoreCase))
                {
                    exact.Add(candidate);
                }
                else if (text.Length >= MinPartialLength &&
                         name.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    partial.Add(candidate);
                }
            }

            List<BasePlayer> pool = exact.Count > 0 ? exact : partial;
            if (pool.Count == 1)
            {
                return pool[0];
            }

            if (pool.Count == 0)
            {
                error = text.Length < MinPartialLength
                    ? "Use a SteamID, an exact name, or at least " + MinPartialLength + " letters of a name."
                    : "No connected player matches that name.";
                return null;
            }

            List<string> shown = new List<string>();
            for (int i = 0; i < pool.Count && i < MaxCandidatesShown; i++)
            {
                shown.Add(pool[i].UserIDString);
            }
            error = "More than one player matches. Use one of these SteamIDs: " + string.Join(", ", shown.ToArray());
            return null;
        }

        private static string SafeName(BasePlayer player)
        {
            string name = (player.displayName ?? "unknown").Replace("<", string.Empty);
            return name.Length > 20 ? name.Substring(0, 20) : name;
        }

        private void Record(string actor, string action, string target)
        {
            AuditEntry entry = new AuditEntry
            {
                Utc = DateTime.UtcNow.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture),
                Actor = actor,
                Action = action,
                Target = target
            };

            audit.Entries.Add(entry);
            if (audit.Entries.Count > MaxAuditEntries)
            {
                audit.Entries.RemoveRange(0, audit.Entries.Count - MaxAuditEntries);
            }

            Puts("AUDIT " + entry.Actor + " " + entry.Action + " " + entry.Target);
            SaveAudit();
        }

        private void SaveAudit()
        {
            try
            {
                Interface.Oxide.DataFileSystem.WriteObject(auditFile, audit);
            }
            catch (Exception ex)
            {
                PrintWarning("Audit file could not be written: " + ex.GetType().Name);
            }
        }
    }
}
