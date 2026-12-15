[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L052 Complete permission-controlled administration plugin

| | |
| --- | --- |
| Module | 6 · Permissions and commands |
| Level | Intermediate |
| Time | About 70 minutes |
| Framework | Oxide |

**What you will learn**

- Design an administration plugin from a permission and command table before writing code
- Route chat and console commands through one shared, permission-checked code path
- Resolve targets safely, cap amounts and protect staff from each other
- Record an audit trail that stores SteamIDs only and survives a damaged data file
- Review a finished plugin against a security checklist

**Before you start**

- [L048 Administrative commands](Academy-L048-Administrative-commands)
- [L049 Console commands and command contexts](Academy-L049-Console-commands-and-command-contexts)
- [L050 Arguments and input validation](Academy-L050-Arguments-and-input-validation)
- [L105 Designing commands: names, help text and conflicts](Academy-L105-Designing-commands-names-help-text-and-conflicts)
- [L051 Cooldowns and rate limiting](Academy-L051-Cooldowns-and-rate-limiting)


## In plain English

This lesson puts the six earlier ideas together into one plugin you could realistically run on a private server: **AdminToolkit**. It has five administrative actions:

| Action | Permission | What it does |
| --- | --- | --- |
| `heal` | `admintoolkit.heal` | Restores a player's health |
| `kick` | `admintoolkit.kick` | Removes a player from the server with a short reason |
| `give` | `admintoolkit.give` | Gives an allow-listed item, capped |
| `players` | `admintoolkit.players` | Lists connected SteamIDs |
| `audit` | `admintoolkit.audit` | Shows the most recent audit entries |

A sixth permission, `admintoolkit.protected`, marks players who cannot be kicked.

Every action can be reached two ways: as a **chat command** (`/at_kick <player>`) and as a **console command** (`admintoolkit kick <player>`, from the server console, RCON or the F1 console). Both routes call the same method, so there is one copy of every check. That matters for security: two copies drift apart, and the weaker one becomes the way in.

The plugin also keeps an **audit trail**: a list of "who did what to whom, and when". It stores only SteamIDs, a UTC timestamp, an action word and, for some actions, nothing else. It does not store names, IP addresses, chat text or the free text typed for a kick reason. A SteamID is still an identifier of a person, so the audit file should be treated as private: keep it out of public repositories and support posts, and delete old entries according to the privacy rules of your community.

Before looking at the code, practise the habit that this lesson teaches: write the design down first.

**Design checklist (answer before coding):**

1. Which actions exist, and which permission guards each one?
2. Which contexts reach each action (chat, F1 console, server console, RCON)?
3. What can go wrong with each argument, and what are the limits?
4. Which players should be immune, and how do you mark them?
5. What gets logged, and what must never be logged?
6. What happens if the data file is damaged or the plugin reloads?

## Compatibility and framework notes

- **Targets:** Oxide-style `RustPlugin` source (`namespace Oxide.Plugins`), also loaded by Carbon. The example has not been compiled or run: it is source-reviewed only.
- **Same on both:** `[ChatCommand]`, `[ConsoleCommand]`, `permission.*`, `Interface.Oxide.DataFileSystem` (`ReadObject<T>`, `WriteObject`), `Puts`, `PrintWarning`, `Loaded()` and `Unload()`.
- **Data location:** Oxide writes `oxide/data/AdminToolkit_Audit.json`. Carbon uses `carbon/data/`.
- **Console commands and the owner syntax:** Oxide grants with `oxide.grant`, `oxide.group`, `oxide.usergroup`; Carbon uses `c.grant`, `c.group`, `c.usergroup`. The Carbon notes confirm these command names exist but record exact syntax only for `c.grant`, `c.revoke` and `c.show`, so confirm the group commands on Carbon before relying on them.
- **Carbon-only:** `[Permission]`, `[Group]`, `[AuthLevel]` and `[Cooldown]` attributes. This plugin does not use them, which is why it loads on both frameworks. A labelled Carbon variation is described below.
- **Covalence (a different API surface):** a `CovalencePlugin` would use `[Command]` and `[Permission]` with `IPlayer`; the shared-code-path idea is the same.
- **Game members:** `BasePlayer`, `activePlayerList`, `userID`, `displayName`, `health`, `MaxHealth()`, `Kick(string)`, `ItemManager.CreateByName` and `GiveItem` come from the game's assemblies.

> **Unverified:** Game members such as `BasePlayer.Kick`, `ItemManager.CreateByName` and `BasePlayer.GiveItem` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** `ConsoleSystem.Arg.Args`, `arg.Player()` and `arg.ReplyWith(...)` are not confirmed for Oxide in the sources used for this course (Carbon documents `ReplyWith`). The example treats a null `arg.Player()` as the server console. Confirm that rule for your build before using the plugin on a live server, as described in [Console commands and command contexts](Academy-L049-Console-commands-and-command-contexts).

### Carbon variation (Carbon-only, not on Oxide)

On Carbon you could add `[Permission("admintoolkit.kick")]` above `CmdKick` and `[Cooldown(5_000)]` to slow repeated use. Keep the in-code `Authorize` check as well: it is the only version that also guards the console route and the one that behaves the same on Oxide.

## Step by step

1. Create a folder on your computer for your plugin sources and a file named `AdminToolkit.cs` in it. The file name must equal the class name.
2. Paste in the complete example.
3. Copy the file to `oxide/plugins` (Carbon: `carbon/plugins`). Watch the console for the load line.
4. Check that the permissions exist. Oxide: `oxide.show perms`. Carbon: `c.show perms` (syntax recorded only for `c.show` generally; confirm).
5. Create a staff group and give it limited powers. Oxide, in the server console:

```text
oxide.group add moderator
oxide.grant group moderator admintoolkit.heal
oxide.grant group moderator admintoolkit.kick
oxide.grant group moderator admintoolkit.players
oxide.usergroup add 76561198000000000 moderator
```

6. Give your own owner account the extra powers directly, so you can test them: `oxide.grant user 76561198000000000 admintoolkit.give` and `... admintoolkit.audit`.
7. Mark yourself and other owners as protected: `oxide.grant user 76561198000000000 admintoolkit.protected`.
8. Test from three places with a second test account: the server console (`admintoolkit players`), your own chat (`/at_players`) and the F1 console of an account that has **no** permission (`admintoolkit players`, which must be refused).
9. Run the kick tests: kick yourself (refused), kick a protected player (refused), kick an ordinary test account with a reason (allowed), and kick a SteamID that is not online (refused).
10. Open `oxide/data/AdminToolkit_Audit.json` (Carbon: `carbon/data/AdminToolkit_Audit.json`) in a text editor and confirm it holds IDs and actions only.
11. On Ubuntu you can read the audit file safely from a terminal with `cat oxide/data/AdminToolkit_Audit.json`. On Windows PowerShell: `Get-Content oxide\data\AdminToolkit_Audit.json`.

## Complete example

**AdminToolkit.cs** (complete file)

```csharp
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
```

Source-reviewed only: not compiled, not executed, not runtime-qualified.

## How the code works

**Constants and design.** All limits sit at the top: caps on audit size, kick reason length, give amounts and partial-name rules. The six permission names are written once and used both in `Init()` and in the checks.

**Nested types.** `AuditEntry` and `AuditData` are small classes that describe what is stored in the data file: a list of entries, each with a time, an actor, an action and a target. They are `public` so the JSON library can read and write them. A `Caller` is a private helper that says who is calling (`Id`) and how to answer them (`Reply`). `Reply` is an `Action<string>`: a piece of code that takes a piece of text and does something with it. For a chat caller it sends a chat line; for a console caller it sends a console reply. The commands never need to know which.

**`Loaded()`.** It reads the audit file through `Interface.Oxide.DataFileSystem.ReadObject<AuditData>`. Reading a file with malformed JSON throws an error, so the call is wrapped in `try`/`catch`. If reading fails, the plugin keeps the damaged file untouched (so an owner can inspect it), switches to a new, time-stamped file name for this session and logs a warning. It also repairs a file that loaded but lacked a list. If the file does not exist, the data library creates a default for you.

**Entry points.** There are five chat commands and one console command. They are deliberately thin: each builds a `Caller` and calls `Run` with an action word. The console command `admintoolkit` takes the action as its first word and passes the remaining words on. A chat caller's `Id` is the SteamID string. A console caller's `Id` is the player's SteamID if `arg.Player()` returns one, or nothing at all when it returns nothing: the caller is then refused, unless you set `allowServerConsole` to `true` after testing, in which case the id is `server_console`.

**`Run`.** A `switch` statement chooses what to do based on the action word. Unknown actions get a neutral "Unknown command." that reveals nothing.

**`Authorize`.** The first thing every action does. It asks `permission.UserHasPermission(caller.Id, perm)`. On failure it tells the caller and logs a `DENIED` line with the caller id and the permission that was needed. For `server_console`, Oxide's library answers true, so the operator passes.

**Per-action methods.** Each follows the same shape: authorise, check the argument count, resolve the target, apply extra rules, act, tell the caller, record.

- `DoHeal` sets the target's health to its maximum.
- `DoKick` additionally refuses self-targeting and protected players, cleans and shortens the reason, then kicks. The reason is never stored in the audit.
- `DoGive` applies the allow-list, digits-only parsing, the range check, the `long` arithmetic for the per-actor cap, and a null check on the created item. The cap does not apply to the `server_console` identity, which is the operator at the machine.
- `DoPlayers` lists at most 20 players and states how many were not shown.
- `DoAudit` pages through the stored entries, newest first, with a validated page number.

**`ResolveTarget`.** The same logic as [Arguments and input validation](Academy-L050-Arguments-and-input-validation): digits-only text is a SteamID looked up exactly; otherwise exact names win; otherwise a partial name of at least three letters must match exactly one player. Several matches produce a message listing at most five SteamIDs.

**`Record` and `SaveAudit`.** `Record` adds an entry, trims the list to the newest 500 so the file cannot grow forever, writes a console line and saves. Saving after every admin action is acceptable because administrative commands are rare; a hook that fires many times a second should never write a file. `SaveAudit` is wrapped in `try`/`catch` so a full disk or a locked file produces a warning instead of an unhandled error halfway through a command.

**`Unload()`.** It saves once more and clears the per-actor totals.

## Expected behavior

If the plugin loads and the permissions are granted as in the steps, you should expect:

- `/at_players` from a granted account lists up to 20 SteamIDs with shortened names and a total line.
- `admintoolkit players` from the server console works without a grant.
- The same console command from an ungranted account in the F1 console is refused and the server console shows a `DENIED` line.
- `/at_kick <id>` on yourself or a protected player is refused; on an ordinary player it removes them and adds an audit entry.
- `/at_give <id> wood 100` gives wood; `/at_give <id> wood 5000` is refused by the range check; `/at_give <id> rocket.launcher` is refused by the allow-list.
- `/at_audit` lists the most recent entries, newest first; `/at_audit 99` reports the page count.
- The data file holds timestamps, SteamIDs and action words only.

These are expectations from reading the code. No part of it has been run by the course authors.

## Common mistakes

- **Two copies of the checks** (one in the chat handler, another in the console handler). Use one path, as here.
- **Checking permission only in the chat route.** The console route is reachable by players via the F1 console.
- **Granting `admintoolkit.*` to everyone on the `admin` group without thought.** A wildcard grants every current and future permission of the plugin, including `give`.
- **Forgetting to grant `protected`** to owners, so a moderator can kick them.
- **Logging free text or names into the audit file.** Log identifiers and action words.
- **Writing the audit file from a hook that fires many times a second.** Here it is written only after rare admin actions.
- **No handling of a damaged data file.** Without the `try`/`catch`, a hand-edited audit file with a missing comma stops the plugin loading.
- **Changing a permission name in one place only.**
- **Testing only with an account that has all permissions.** Always test the refusal paths with an ungranted account.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Plugin does not load; "must match the main class" | File name differs from class name | Name it `AdminToolkit.cs` |
| Compile error about `Interface` | Missing `using Oxide.Core;` | Add the using line |
| Warning "Audit file could not be read" | Damaged JSON in the data file | Open the named file, repair the JSON, rename it back; the plugin has been using a new time-stamped file |
| Console command does nothing | `arg.Args` or `arg.Player()` differ in your build | Check `ConsoleSystem.Arg` members in your IDE |
| Everyone is refused | Permissions not granted | `oxide.show perm admintoolkit.kick` (Carbon: `c.show`) and grant to a group |
| A moderator can kick an owner | The owner lacks `admintoolkit.protected` | Grant it |
| Audit file grows | The cap is not applied | Check `MaxAuditEntries` and the trim in `Record` |
| Console says "DENIED" repeatedly | Someone is probing the command | Revoke access, consider rate limiting denials (exercise 4) |

## Security considerations

### The naive version

*Fragment, not a complete file:*

```csharp
[ChatCommand("admin")]
private void CmdAdmin(BasePlayer player, string command, string[] args)
{
    if (args[0] == "give")
    {
        BasePlayer target = BasePlayer.Find(args[1]);
        target.GiveItem(ItemManager.CreateByName(args[2], int.Parse(args[3])));
    }
    else if (args[0] == "kick")
    {
        BasePlayer.Find(args[1]).Kick(args[2]);
    }
    Puts(player.displayName + " (" + player.net.connection.ipaddress + ") ran: " + string.Join(" ", args));
}
```

Why this plugin should never run on a server:

- **No permission check** on either action, so every player is an administrator.
- **Unvalidated indices.** Missing words throw an error (`args[0]`, `args[3]`).
- **Wrong or missing target.** A partial name picks an arbitrary player or none, then a null reference error.
- **Unlimited give.** Any item, any amount, with numeric overflow possible in later arithmetic.
- **No self or protected checks.** Staff can be kicked by lesser staff.
- **Logging too much.** The log line stores a player name and an IP address, and the full text typed, which may include a private message. Logs are copied into support threads and backups, so personal data in them spreads.
- **No audit trail that survives a restart**, and no way to see who did what.
- **Console route unconsidered.** Anything exposed as a console command is reachable from the F1 console.

### The safer version

AdminToolkit addresses each point: one authorisation gate per action, validation of every argument, allow-listed and capped items, exact-or-unique targeting, self and protected checks, an audit trail with SteamIDs, UTC time and action words only, bounded size, and recovery from a damaged file.

### Final security review checklist

Use this list on any administration plugin, yours or someone else's.

1. Is there a permission check before every action, on every route (chat, console)?
2. Does any argument reach the game without being counted, parsed and range-checked?
3. Can a partial name pick the wrong player?
4. Can any number overflow, go negative or be enormous?
5. Are items allow-listed rather than free text?
6. Can staff harm each other or themselves (self, protected)?
7. What is logged? Are names, addresses or message text avoided?
8. Is any log or data file unbounded?
9. What happens when a data file is malformed?
10. Are secrets (passwords, webhook addresses) kept out of the plugin file, logs and messages?
11. Is every permission granted to the smallest group that needs it, and never as a wildcard to everyone?
12. Has the plugin been reviewed for denial-of-service by repeated commands (limits, bounded loops)?

### Remaining risks

- **Console identity is fail-closed by default.** `FromConsole` returns no caller when `arg.Player()` is null, so the console command refuses it with "This command needs an identified caller." Oxide's permission library answers true for the special id `server_console`, so if you set `allowServerConsole` to `true`, anything that produces a null player passes every check, including `give` and `kick`. Only enable it on a server where you tested the null rule step by step (see [Console commands and command contexts](Academy-L049-Console-commands-and-command-contexts)). Which `ConsoleSystem.Arg` member would identify the calling connection was not confirmed in the sources used for this course, so the lesson does not use one. Anyone holding the RCON password also acts as `server_console` when it is enabled.
- The `DENIED` console line is unbounded: a hostile player could spam it. Rate limit denials (see [Cooldowns and rate limiting](Academy-L051-Cooldowns-and-rate-limiting)) if your logs are shipped somewhere.
- Compromised staff accounts can use their granted permissions. Grant narrowly and remove permissions when people leave.
- The audit list lives in a JSON file that anyone with file access can edit. It is an operational record, not tamper-proof evidence.

## Performance considerations

- Chat and console handlers run only when a command is typed. The most expensive step is `ResolveTarget`, which loops once or twice over connected players and allocates two small lists.
- `Record` writes the file synchronously on every successful admin action. With 500 entries the file is small. If you raise the cap to many thousands, or if an action can run many times a second, move to periodic saving (a timer that writes only when something changed).
- `DoAudit` copies nothing; it reads from the in-memory list.
- Do not read the data file on every command. It is read once in `Loaded()`.
- All of this runs on the main thread, so keep any later additions (web calls, large loops) out of the handlers.
- Clearing `givenByActor` in `Unload()` keeps nothing alive after a reload; the dictionary is tiny because it has one entry per staff member.

## Practice exercises

1. **Easy.** Add a `players` filter: `/at_players <text>` lists only players whose name contains the text (at least three letters), still capped at 20.
2. **Easy.** Add `admintoolkit.heal` to your moderator group, remove `kick`, and describe how you confirm the change with the show commands.
3. **Medium.** Add a `freeze`-style action of your own design that follows the same shape (authorise, count, resolve, rules, act, reply, record). Write the design table row first. Do not implement anything that gives unfair gameplay advantages or evades server rules.
4. **Medium.** Add rate limiting for denied attempts: at most 5 `DENIED` console lines per caller per minute, using a sliding window from the previous lesson.
5. **Hard.** Add a retention rule: at load time, drop audit entries older than 30 days, and write a short privacy note an owner could post (what is stored, why, how long, who can read it).

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add an optional `args[0]` in `DoPlayers(caller, args)`. If present, require `args[0].Length >= MinPartialLength` and test `name.IndexOf(args[0], StringComparison.OrdinalIgnoreCase) >= 0` inside the loop. Update `Run` to pass `args`. The permission gate and the cap of 20 stay unchanged, so the new filter cannot expose more than before.

</details>


<details>
<summary>Solution 2</summary>

Run `oxide.revoke group moderator admintoolkit.kick` (Carbon `c.revoke`), then `oxide.show group moderator` (Carbon `c.show`) to list what the group holds. Test with an account in the group: kick should now be refused and a `DENIED` line shown.

</details>


<details>
<summary>Solution 3</summary>

Example design row: action `mute`, permission `admintoolkit.mute`, arguments `<player> [minutes]`, limits 1 to 60 minutes, protected players excluded, audit action `mute 10`. Implement it as a new `Do...` method plus a `case` in `Run` and a new constant and `RegisterPermission`. Whatever you add, the six-step shape stays the same; this is the point of the shared path.

</details>


<details>
<summary>Solution 4</summary>

Create `Dictionary<string, Queue<DateTime>> deniedTimes` and a method that dequeues timestamps older than 60 seconds, returns false if five remain, otherwise enqueues. In `Authorize`, call it before `Puts`; always reply to the caller, but only log when the method returns true. Clear the dictionary in `Unload()` and prune old keys as in the cooldown lesson.

</details>


<details>
<summary>Solution 5</summary>

In `Loaded()` after reading, remove entries where `DateTime.TryParse(entry.Utc, CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out parsed)` succeeds and `parsed < DateTime.UtcNow.AddDays(-30)`, using `RemoveAll`. A privacy note should state: stored items (UTC time, staff SteamID, action word, target SteamID), purpose (accountability for staff actions), retention (30 days, maximum 500 entries), access (server owners), and a contact for deletion questions. This is a template for your own community and is not legal advice.

</details>


## Knowledge check

**Question:** Why does AdminToolkit send both chat and console commands through one `Run` method?

- The framework requires it
- There is one copy of every check, so the routes cannot differ in strength
- It makes the plugin load faster
- Console commands cannot be validated otherwise

<details>
<summary>Show the answer</summary>

**Answer:** There is one copy of every check, so the routes cannot differ in strength

Duplicated checks drift apart over time; the weaker route becomes the attack route.

</details>


**Question:** What does the plugin do when the audit file contains broken JSON?

- Crashes the server
- Deletes the file silently
- Keeps the damaged file, starts a new time-stamped file and logs a warning
- Ignores all permissions

<details>
<summary>Show the answer</summary>

**Answer:** Keeps the damaged file, starts a new time-stamped file and logs a warning

Reading malformed JSON throws an error. The `try`/`catch` in `Loaded()` turns that into a recoverable situation.

</details>


**Question:** Which of these is stored in the audit file?

- Display names and IP addresses
- The kick reason text
- UTC time, actor SteamID, an action word and the target SteamID
- The full chat command text

<details>
<summary>Show the answer</summary>

**Answer:** UTC time, actor SteamID, an action word and the target SteamID

Only what is needed to answer who did what to whom, and when. Names, addresses and free text add privacy risk without adding accountability.

</details>


**Question:** A moderator tries to kick an owner. What stops it?

- The kick command is hidden from moderators
- The owner is on a different group
- The owner holds `admintoolkit.protected` and the kick method checks it
- Nothing; moderators can always kick owners

<details>
<summary>Show the answer</summary>

**Answer:** The owner holds `admintoolkit.protected` and the kick method checks it

The protected permission is checked on the target before the kick, in code, not by hiding anything.

</details>


## Further reading

- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): naming, validation and malicious-code rules a plugin should follow.
- [Oxide best practices](https://docs.oxidemod.com/guides/developers/best-practices): the security section on protecting secrets and validating input.
- [Oxide owner guide: permissions](https://docs.oxidemod.com/guides/owners/permissions): the grant, revoke, group and show commands used in the steps.
- [Oxide developer guide: data storage](https://docs.oxidemod.com/guides/developers/data-storage): reading and writing data files.
- [Carbon permissions](https://carbonmod.gg/devs/features/permissions): the same permission API on Carbon.
- [Carbon commands](https://carbonmod.gg/devs/features/commands): the Carbon attribute variants and command contexts.

Next: the configuration and data lessons ([JSON fundamentals](Academy-L053-JSON-fundamentals) and the lessons after it) show how to move these limits out of the source file and into a configuration file an owner can edit.


---

← [L051 Cooldowns and rate limiting](Academy-L051-Cooldowns-and-rate-limiting) | [L053 JSON fundamentals](Academy-L053-JSON-fundamentals) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
