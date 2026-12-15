[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L092 Secure commands and permissions

| | |
| --- | --- |
| Module | 11 · Security and troubleshooting |
| Level | Advanced |
| Time | About 45 minutes |
| Framework | Oxide |

**What you will learn**

- Name the ten common ways a plugin command can be abused or can fail
- Check permissions and validate every argument on every path that reaches an action
- Make reward and item grants safe against duplicate claims and half-finished operations
- Treat a UI button as a convenience and never as access control
- Survive reloads, missing players and disconnects without losing or duplicating items

**Before you start**

- [L045 Permission registration](Academy-L045-Permission-registration)
- [L049 Console commands and command contexts](Academy-L049-Console-commands-and-command-contexts)
- [L050 Arguments and input validation](Academy-L050-Arguments-and-input-validation)
- [L051 Cooldowns and rate limiting](Academy-L051-Cooldowns-and-rate-limiting)
- [L059 Persistent player data](Academy-L059-Persistent-player-data)


## In plain English

A **chat command** is a line a player types, such as `/kit apple 5`. A **plugin** is a program that reacts to it. Every command is a door into your server. Most players use the door as intended. A few will try it in ways you did not plan: they type a huge number, press a button twice in the same instant, or send the command from a place you forgot to guard. Others never mean any harm, but their game crashes in the middle of a task and leaves your data half finished.

A **threat model** is a written list of "what could go wrong, and who or what would cause it". You write it before you write the code, and you check the code against it afterwards. This lesson gives you one for plugin commands. It has ten entries:

1. Permission bypass: the action runs for someone who should not be allowed.
2. Argument abuse: the words after the command are strange, huge, negative or missing.
3. Interface callback forgery: a button's command is sent without the button.
4. Rate abuse: the command is repeated very quickly.
5. Duplicate claims: a one-time reward is claimed twice.
6. Item duplication: an item is added without being taken from somewhere else.
7. Economy inconsistency: money and goods get out of step with each other.
8. Reload and restart races: the plugin is reloaded or the server restarts between two steps.
9. Missing or destroyed things: the player or object you are working on is gone.
10. Disconnect in the middle of an operation: the player leaves between step one and step two.

This module teaches defence only. Every unsafe snippet in this lesson is shown so you can recognise the mistake in your own code, not so you can use it. The pattern for each entry is the same: first the naive version, then why it is unsafe, then a safer version.

A **permission** is a named right, such as `safekit.use`, that an administrator grants to a player or to a group of players. Checking it is the plugin's job. The game does not do it for you.

## Compatibility and framework notes

This lesson targets Oxide, and the complete example also loads on Carbon in principle, because Carbon runs Oxide-style source plugins. Everything below is source-reviewed only: it is not compiled, not executed and not runtime-qualified.

- Both frameworks: `permission.RegisterPermission(name, this)`, `permission.UserHasPermission(player.UserIDString, name)`, `[ChatCommand]` and `[ConsoleCommand]`, the data file API and timers.
- Carbon only: the attributes `[Permission("...")]`, `[Group("...")]`, `[AuthLevel(n)]` and `[Cooldown(ms)]` on a command method, where the cooldown is in milliseconds. They do not exist on Oxide. The Carbon permission configuration also has a `BypassAdminCooldowns` key, which means a Carbon cooldown may be skipped for administrators; read the Carbon documentation before relying on it. On Carbon, `c.grant` replaces `oxide.grant`.
- Oxide registers a permission even without the plugin-name prefix and only logs a warning. Carbon lowercases the name and does not warn. Use the prefix on both.
- The rule "a button callback must re-check permissions" is the Academy's own security rule, inferred from how the button command is built. It is not a sentence in the Oxide or Carbon documentation.

> **Compatibility:** Carbon documents a `[ProtectedCommand]` attribute with a randomised, client-callable name meant for interface buttons. What it protects against exactly is not explained in the pages the Academy read, so this lesson does not rely on it.

> **Unverified:** Game members such as `BasePlayer`, `Item`, `ItemManager.CreateByName` and `player.GiveItem` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies. `UnityEngine.Time.realtimeSinceStartup` is a Unity member; confirm it the same way. `arg.Player()` and `arg.Args` on a console command argument are used in one fragment below and are not confirmed by the Oxide or Carbon documentation the Academy read either.

## Step by step

You will build a small plugin called `SafeKit` and then read the ten threats against it.

1. Open the plugin folder of your development server. On Oxide it is `oxide/plugins`. On Carbon it is `carbon/plugins`. Use a development server, never your live one (see [Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer)).
2. Create a file named exactly `SafeKit.cs`. The file name must equal the class name, including capital letters.
3. Paste the complete example below into the file and save it. Oxide and Carbon watch the folder and compile the file on their own.
4. Read the server console. You should see the plugin load. On the first load the framework writes a configuration file: `oxide/config/SafeKit.json` on Oxide, `carbon/configs/SafeKit.json` on Carbon.
5. Grant yourself the two permissions from the server console. On Oxide, with your own 17-digit Steam number in place of the example:

```text
oxide.grant user 76561190000000000 safekit.use
oxide.grant user 76561190000000000 safekit.claim
```

On Carbon use `c.grant` with the same arguments:

```text
c.grant user 76561190000000000 safekit.use
c.grant user 76561190000000000 safekit.claim
```

6. In the game chat, try `/safekit apple 5`, then `/safekit apple -5`, then `/safekit apple 5000`, then `/safekit stone 1`, and finally `/safeclaim` twice. Compare each result with the Expected behavior section.
7. To copy the file from a download folder to a server, use one of these:

```powershell
Copy-Item .\SafeKit.cs .\oxide\plugins\SafeKit.cs
```

```bash
cp ./SafeKit.cs ./oxide/plugins/SafeKit.cs
```

8. After any edit, save the file again. If the framework does not pick the change up, reload by hand with `oxide.reload SafeKit` (Carbon: `c.reload SafeKit`).

## Complete example

This is an Oxide-style plugin. It has two commands: `/safekit <item> <amount>` gives a limited amount of an allowed item, and `/safeclaim` gives a one-time reward. The comments mark which threat each guard answers.

**SafeKit.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("SafeKit", "WildCat Studio", "1.0.0")]
    [Description("Teaching example: guarded item commands with a permission, validation, a cooldown and a one-time claim")]
    public class SafeKit : RustPlugin
    {
        private const string UsePermission = "safekit.use";
        private const string ClaimPermission = "safekit.claim";
        private const string DataName = "SafeKit";

        private class StoredData
        {
            public List<string> Claimed = new List<string>();
        }

        private StoredData data = new StoredData();
        private bool dataHealthy;
        private readonly HashSet<string> claimed = new HashSet<string>();
        private readonly Dictionary<string, float> lastUse = new Dictionary<string, float>();
        private readonly HashSet<string> allowedItems = new HashSet<string>();
        private int cooldownSeconds = 30;
        private int maxAmount = 20;
        private int claimAmount = 5;
        private string claimItem = "apple";
        private Timer pruneTimer;

        protected override void LoadDefaultConfig()
        {
            Config["CooldownSeconds"] = 30;
            Config["MaxAmount"] = 20;
            Config["AllowedItems"] = "apple,bandage,wood";
            Config["ClaimItem"] = "apple";
            Config["ClaimAmount"] = 5;
        }

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
            permission.RegisterPermission(ClaimPermission, this);
        }

        private void Loaded()
        {
            cooldownSeconds = ReadInt("CooldownSeconds", 30, 0, 3600);
            maxAmount = ReadInt("MaxAmount", 20, 1, 1000);
            claimAmount = ReadInt("ClaimAmount", 5, 1, 1000);

            allowedItems.Clear();
            string rawList = Config["AllowedItems"] as string;
            if (!string.IsNullOrEmpty(rawList))
            {
                foreach (string part in rawList.Split(','))
                {
                    string name = part.Trim().ToLowerInvariant();
                    if (name.Length > 0)
                    {
                        allowedItems.Add(name);
                    }
                }
            }

            string rawClaim = Config["ClaimItem"] as string;
            claimItem = string.IsNullOrEmpty(rawClaim) ? "apple" : rawClaim.Trim().ToLowerInvariant();
            if (!allowedItems.Contains(claimItem))
            {
                PrintWarning("ClaimItem is not in AllowedItems. Claims are disabled until this is fixed.");
                claimItem = string.Empty;
            }

            LoadData();
            pruneTimer = timer.Every(300f, PruneCooldowns);
        }

        private void Unload()
        {
            if (dataHealthy)
            {
                SaveData();
            }
            timer.Destroy(ref pruneTimer);
            lastUse.Clear();
            claimed.Clear();
            allowedItems.Clear();
        }

        private int ReadInt(string key, int fallback, int min, int max)
        {
            object raw = Config[key];
            if (raw == null)
            {
                PrintWarning($"Config key {key} is missing, using {fallback}.");
                return fallback;
            }

            int value;
            try
            {
                value = Convert.ToInt32(raw);
            }
            catch (Exception)
            {
                PrintWarning($"Config key {key} is not a whole number, using {fallback}.");
                return fallback;
            }

            if (value < min || value > max)
            {
                PrintWarning($"Config key {key} must be between {min} and {max}, using {fallback}.");
                return fallback;
            }
            return value;
        }

        private void LoadData()
        {
            try
            {
                data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
                if (data == null)
                {
                    data = new StoredData();
                }
                dataHealthy = true;
            }
            catch (Exception ex)
            {
                // Fail closed: if we cannot trust the record of who already claimed, refuse claims.
                dataHealthy = false;
                data = new StoredData();
                PrintWarning($"Could not read the data file ({ex.GetType().Name}). Claims are disabled until it is repaired.");
            }

            claimed.Clear();
            foreach (string id in data.Claimed)
            {
                claimed.Add(id);
            }
        }

        private void SaveData()
        {
            data.Claimed = new List<string>(claimed);
            Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
        }

        private void PruneCooldowns()
        {
            float now = UnityEngine.Time.realtimeSinceStartup;
            List<string> stale = new List<string>();
            foreach (KeyValuePair<string, float> pair in lastUse)
            {
                if (now - pair.Value > cooldownSeconds)
                {
                    stale.Add(pair.Key);
                }
            }
            foreach (string id in stale)
            {
                lastUse.Remove(id);
            }
        }

        [ChatCommand("safekit")]
        private void CmdSafeKit(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }

            // Threat 1: permission check, by the stable id string, on this path.
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            // Threat 2: validate the shape of the input before using any of it.
            if (args == null || args.Length != 2)
            {
                player.ChatMessage("Usage: /safekit <item> <amount>");
                return;
            }

            string shortname = args[0].Trim().ToLowerInvariant();
            if (shortname.Length > 40 || !allowedItems.Contains(shortname))
            {
                player.ChatMessage("That item is not available.");
                return;
            }

            int amount;
            if (!int.TryParse(args[1], out amount) || amount < 1 || amount > maxAmount)
            {
                player.ChatMessage($"The amount must be a whole number from 1 to {maxAmount}.");
                return;
            }

            // Threat 4: a per-player cooldown, kept across disconnects.
            string id = player.UserIDString;
            float now = UnityEngine.Time.realtimeSinceStartup;
            float last;
            if (lastUse.TryGetValue(id, out last) && now - last < cooldownSeconds)
            {
                int wait = (int)Math.Ceiling(cooldownSeconds - (now - last));
                player.ChatMessage($"Please wait {wait} more seconds.");
                return;
            }

            Item item = ItemManager.CreateByName(shortname, amount);
            if (item == null)
            {
                PrintWarning($"Could not create item {shortname}. Check the AllowedItems list.");
                player.ChatMessage("That item could not be created.");
                return;
            }

            // Only start the cooldown once the grant is really happening.
            lastUse[id] = now;
            player.GiveItem(item);
            Puts($"{id} received {amount} x {shortname} from /safekit.");
        }

        [ChatCommand("safeclaim")]
        private void CmdClaim(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }

            if (!permission.UserHasPermission(player.UserIDString, ClaimPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (!dataHealthy || claimItem.Length == 0)
            {
                player.ChatMessage("Claims are unavailable right now. Please tell an administrator.");
                return;
            }

            string id = player.UserIDString;

            // Threat 5: record the claim BEFORE giving the reward, and save it at once.
            if (!claimed.Add(id))
            {
                player.ChatMessage("You have already claimed your reward.");
                return;
            }

            Item item = ItemManager.CreateByName(claimItem, claimAmount);
            if (item == null)
            {
                // Threat 10 in miniature: undo the record if the reward could not be created.
                claimed.Remove(id);
                PrintWarning($"Could not create the claim item {claimItem}.");
                player.ChatMessage("The reward could not be created. Please tell an administrator.");
                return;
            }

            SaveData();
            player.GiveItem(item);
            Puts($"{id} claimed the one-time reward.");
        }
    }
}
```

## How the code works

Read the file from top to bottom in six parts.

**Fields.** A **field** is a variable that belongs to the whole plugin and lives as long as the plugin is loaded. `claimed` is a set of player ids that have used their one-time reward. A **set** (`HashSet`) holds each value at most once, so adding a value twice is detectable. `lastUse` is a dictionary from player id to the moment of the last use. `allowedItems` is the list of items players may ask for. `dataHealthy` records whether the saved file could be read. `pruneTimer` is the handle of a repeating timer so that the plugin can stop it.

**Configuration.** `LoadDefaultConfig()` runs only when the configuration file does not exist yet. It writes the defaults. `Loaded()` then reads each setting through `ReadInt`, which refuses missing, non-numeric and out-of-range values and falls back to a safe default with a warning. An administrator who types `"MaxAmount": 99999999` or deletes the key does not get a broken plugin. The item list is stored as one comma-separated text value to keep the example short, then split into the set.

**Data.** `LoadData()` reads `oxide/data/SafeKit.json` (Carbon: `carbon/data/SafeKit.json`). The Oxide data file library throws an error if the file holds broken JSON, so the call sits inside `try`/`catch`. The catch block sets `dataHealthy` to false. This is called **failing closed**: when the plugin cannot trust the record of who has claimed, it refuses claims instead of treating everybody as new.

**`/safekit`.** The method checks the permission first, then the number of arguments, then the item against the allowed list, then the amount against a range, then the cooldown, and only then creates the item. Each failed check ends the method with `return` and a short message that does not repeat the player's raw input.

**`/safeclaim`.** `claimed.Add(id)` both tests and records: it returns false if the id was already in the set. Because the record is made before the reward is created, a second command cannot pass the same test. If the item cannot be created, the record is removed again. After the reward exists, `SaveData()` writes the file immediately, so a crash a moment later cannot allow a second claim.

**Unload and timers.** `Unload()` saves the claims, destroys the timer and clears the fields. `PruneCooldowns` removes entries older than the cooldown so the dictionary does not grow for ever. Notice what it does not do: it does not clear a player's cooldown when the player disconnects, because that would let someone reset the cooldown by leaving and rejoining.

## Expected behavior

If the plugin loads, you should see these results. They are expectations, not recorded output.

| You type | You should see |
| --- | --- |
| `/safekit apple 5` with the permission | Five apples in your inventory and a line in the console log |
| `/safekit apple 5` again at once | A "please wait" message with the seconds left |
| `/safekit apple -5` or `/safekit apple 5000` | The "whole number from 1 to 20" message, and no item |
| `/safekit stone 1` | "That item is not available." |
| `/safekit` with no arguments | The usage line |
| Either command without the permission | The "do not have permission" message |
| `/safeclaim` the first time | The reward, and `oxide/data/SafeKit.json` lists your id |
| `/safeclaim` the second time | "You have already claimed your reward." |

If you damage `oxide/data/SafeKit.json` on purpose (for example by deleting a closing brace) and reload the plugin, you should see a warning in the console and `/safeclaim` should refuse every player until the file is repaired.

## Common mistakes

- **File name differs from the class name.** `Safekit.cs` for `class SafeKit` is rejected by the loader. Match the capitals.
- **Class declaration split over two lines.** The line `public class SafeKit : RustPlugin` must stay on one line.
- **Permission not granted.** Everyone gets "You do not have permission" until you run the grant command. Permission names are case-insensitive, but the plugin prefix `safekit.` should be present.
- **Checking the display name.** Names can be changed and duplicated. Use `player.UserIDString`.
- **Ignoring the result of `TryParse`.** `int.TryParse` writes 0 to `amount` when it fails. Always test the returned true/false, not the number.
- **Starting the cooldown before the work succeeds.** A failed creation then punishes a player for nothing.
- **Clearing state on disconnect.** Doing so removes the cooldown and the duplicate-claim memory exactly when someone wants to abuse them.
- **Echoing raw input.** Printing `args[0]` back to chat or to the log lets a player place their own text, including formatting tags, into other people's screens and into your log file.

## Troubleshooting

| Symptom | Likely cause and fix |
| --- | --- |
| Nothing happens when you type `/safekit` | The plugin did not compile or load. Read the console for the compiler message (see [Compiler errors](Academy-L089-Compiler-errors)). |
| Warning "Missing plugin name prefix" | A permission name does not start with the lower-case plugin name and a dot. |
| Claims refused for everyone | The data file is unreadable, or `ClaimItem` is not in `AllowedItems`. Read the warning at load time. |
| Cooldown seems ignored after a reload | Cooldown times are kept in memory and are lost when the plugin reloads. See threat 8 below. |
| Configuration edits have no effect | The plugin reads settings in `Loaded()`. Reload it after editing. |

## Security considerations

Here is the full threat model. For each entry: the naive version, why it is unsafe, then the safer version. The naive snippets are intentionally incomplete and must never be used.

### Threat 1: permission bypass

Naive version:

*Fragment, not a complete file:*

```csharp
[ChatCommand("givemoney")]
private void CmdGiveMoney(BasePlayer player, string command, string[] args)
{
    // No permission check. The command name is the only "protection".
    AddMoney(args[0], int.Parse(args[1]));
}
```

Unsafe because players can read or guess command names, and a command with no check is available to everyone. The same mistake appears when an action has two ways in (a chat command and a console command) and only one of them is checked. The safer version runs one helper at the very start of every entry path:

*Fragment, not a complete file:*

```csharp
private bool CanUse(BasePlayer player, string perm)
{
    return player != null && permission.UserHasPermission(player.UserIDString, perm);
}
```

On Carbon you may also use `[Permission("safekit.use")]` on the method; it is a Carbon-only attribute. A console command run from the server console has no player. Decide on purpose whether that is allowed (a server owner at the console is trusted) and write the decision down in a comment.

### Threat 2: argument abuse

Naive: `int amount = int.Parse(args[1]);`. This throws an error when the text is not a number or when `args` is too short, and it accepts negative and enormous numbers. The safe version, shown in the example, checks the count, uses `TryParse`, and enforces a range. Other rules:

- Match items against a fixed list. Never pass player text to a method that looks things up by name and then trust the result.
- Limit text length before storing or comparing it.
- For decimal numbers, parse with the invariant culture and reject `NaN` and infinity:

*Fragment, not a complete file:*

```csharp
float value;
if (!float.TryParse(args[1], System.Globalization.NumberStyles.Float,
        System.Globalization.CultureInfo.InvariantCulture, out value)
    || float.IsNaN(value) || float.IsInfinity(value) || value < 0f || value > 100f)
{
    player.ChatMessage("Enter a number from 0 to 100.");
    return;
}
```

- When a command targets another player by name, a partial name can match the wrong person. Require an exact match, or stop when more than one player matches.

### Threat 3: interface callback forgery

A button in an interface carries a command string. When the button is pressed, the game runs that string as a console command. Nothing stops a player from typing the same console command without ever seeing the button. So hiding a button is not access control (the Academy's own inference, not a sentence in the Oxide documentation).

Naive: the button command is `safekit.buy apple 5 100`, meaning item, amount and price, and the handler trusts all three numbers. A player can send the same command with the price set to 0.

Safe: the server remembers what it offered, and the handler reads the offer from memory instead of from the arguments.

*Fragment, not a complete file:*

```csharp
private readonly Dictionary<string, string> pendingOffer = new Dictionary<string, string>();

[ConsoleCommand("safekit.confirm")]
private void CmdConfirm(ConsoleSystem.Arg arg)
{
    BasePlayer player = arg.Player();
    if (player == null) return;                        // run from the server console
    if (!CanUse(player, UsePermission)) return;        // re-check the permission

    string offered;
    if (!pendingOffer.TryGetValue(player.UserIDString, out offered)) return;  // no offer was made
    pendingOffer.Remove(player.UserIDString);          // an offer can be accepted once

    // Use the stored offer. Ignore any item, amount or price in arg.Args.
    GrantOffer(player, offered);
}
```

> **Security:** The button text is data that the client can replace. The offer, the price and the permission belong to the server.

### Threat 4: rate abuse

Naive: a command that does expensive work (reads a file, sends a web request, builds an interface) every time it is called, with no limit. Fast repetition can slow the server for everyone. Safe: a cooldown per player (as in the example), plus cheap checks first. Count the work, not only the commands: a command that sends a web request needs a limit on requests, because the outside service has its own limits (Discord, for example, answers with a "slow down" code and a wait time). Log throttling matters too: a line per refused attempt lets one player fill your log files.

On Carbon, `[Cooldown(10_000)]` expresses a 10 second cooldown in milliseconds. It is Carbon-only, so on Oxide you need the dictionary approach.

### Threat 5: duplicate claims

Naive:

*Fragment, not a complete file:*

```csharp
GiveReward(player);          // the reward is handed out
claimed.Add(player.UserIDString);   // the record is made afterwards
```

Unsafe because anything between the two lines (a second command that arrives first, an error thrown by `GiveReward`, a delayed web answer) can let the check pass twice. Safe: test and record in one step before the reward, as `/safeclaim` does with `claimed.Add(id)`, and write the record to disk at once. If the reward must wait for an asynchronous answer (a web request or timer), keep a set of in-progress ids and refuse a second attempt while an id is in it:

*Fragment, not a complete file:*

```csharp
private readonly HashSet<string> inProgress = new HashSet<string>();

if (!inProgress.Add(player.UserIDString)) return;   // already being handled
// ... start the asynchronous work; call inProgress.Remove(id) in every ending path
```

### Threat 6: item duplication

Duplication happens when an item appears in one place without leaving the other. Naive transfer:

*Fragment, not a complete file:*

```csharp
targetPlayer.GiveItem(item);       // given first
// if anything fails here, the item exists twice
sourcePlayer.inventory... remove   // removed second (member names depend on the game version)
```

Safe order: remove from the source first, confirm the removal, then add to the destination, and keep the removed item in a variable so that you can put it back if the add step fails. Never create an item from a command and also leave the original in place. Never trust an item count from the client. Treat every transfer like a bank transfer: both halves or neither.

### Threat 7: economy consistency

Naive: reading a balance, calculating, and writing it later, while another command changes the balance in between; storing money as a decimal that drifts; allowing a balance below zero. Safe:

*Fragment, not a complete file:*

```csharp
private bool TryCharge(string id, int price)
{
    if (price < 0) return false;                 // a negative price would pay the player
    int balance;
    if (!balances.TryGetValue(id, out balance) || balance < price) return false;
    balances[id] = balance - price;              // charge first
    return true;
}

// in the command:
if (!TryCharge(id, price)) { player.ChatMessage("Not enough funds."); return; }
Item item = ItemManager.CreateByName(shortname, amount);
if (item == null) { balances[id] += price; return; }   // refund, because the goods failed
player.GiveItem(item);
```

Use whole numbers for money, and use `checked` arithmetic when large numbers are possible, so an overflow raises an error instead of wrapping to a negative number. If you use a separate economy plugin, the Economics plugin page lists methods named Balance, Deposit, SetBalance, Transfer and Withdraw; their signatures are not given in the Academy's sources, so read that plugin's page before calling them.

### Threat 8: reload and restart races

Oxide reloads a plugin when its file is saved. The plugin's fields vanish and `Init`, `Loaded` and `OnServerInitialized` run again. A server restart does the same for every plugin. So:

- Save anything that matters at the moment it changes, not only in `Unload`. A crash never calls `Unload`.
- Expect memory-only values (cooldowns, pending offers) to be lost. Decide whether that is acceptable. Losing a cooldown is a small gift to a player; losing a pending payment is a bug.
- Oxide timers belong to the plugin and are destroyed when it unloads, and an Oxide web request is aborted without calling its callback if its plugin is removed. A flow that marks something as done before an aborted web call, and completes it in the callback, can be left half finished. Write down the in-between state and resolve it when the plugin loads.

### Threat 9: missing or destroyed entities

A player can die, leave or be removed between the moment you store a reference and the moment you use it. Naive: keeping a `BasePlayer` in a field and using it a minute later. Safe: keep the id string, and look the player up again when the time comes.

*Fragment, not a complete file:*

```csharp
timer.Once(5f, () =>
{
    BasePlayer target = null;
    foreach (BasePlayer p in BasePlayer.activePlayerList)
    {
        if (p.UserIDString == id) { target = p; break; }
    }
    if (target == null || !target.IsConnected) { RefundOrQueue(id); return; }
    GrantOffer(target, offered);
});
```

Check `== null` after every lookup. A destroyed Unity object can compare equal to null.

### Threat 10: disconnect in the middle of an operation

A player may leave after you charged them and before you delivered. Decide in advance what happens: refund, or deliver on the next login. Store the pending delivery in the data file, keyed by id, and resolve it in `OnPlayerConnected`. Do not drop the operation silently. Do not clear cooldown or claim records on `OnPlayerDisconnected`.

### Audit trail

Log each grant with the player's id, the item and the amount (the example does this with `Puts`). When a player claims the server lost items, you can then look at what the plugin did. Do not log secrets. Read [Credentials and player privacy](Academy-L093-Credentials-and-player-privacy) for what a log may contain.

## Performance considerations

A command handler runs on the server's main thread, so everything it does delays everyone's game for that moment. The checks in this example are cheap: a set lookup, a dictionary lookup and a few comparisons. Do the cheap checks first (permission, argument count) and the costly ones last (file writes, web requests). `SaveData()` writes a file on each claim. That is acceptable for a rare action, but a command used many times per second needs batching, for example "mark as changed and save every minute". Remember the trade-off: batching widens the window in which a crash loses data.

The `lastUse` dictionary gets one entry per player who ever used the command. Without `PruneCooldowns` it would grow until the server restarts. The repeating timer runs every 300 seconds, which is rare enough to cost nothing noticeable. Read more in [Performance and memory management](Academy-L094-Performance-and-memory-management). Timers in [Timers and scheduled tasks](Academy-L083-Timers-and-scheduled-tasks) are cleaned up by Oxide when the plugin unloads, and the example destroys its timer explicitly anyway, because Carbon's unload behaviour for timers was not confirmed.

## Practice exercises

1. Easy: add a third allowed item, `cloth`, by editing only the configuration file, then reload the plugin and request it.
2. Easy: change the `/safekit` handler so that a request with a third argument (`/safekit apple 5 extra`) gets the usage message. Find which line already does this and explain why.
3. Medium: add a per-day limit of 100 items per player to `/safekit`. Store the daily total in memory and decide, in a comment, what happens after a reload.
4. Medium: write a threat table for a command `/home` that teleports a player to a saved position. List at least five of the ten threats and the guard for each.
5. Hard: design (in comments or pseudocode) a `/safegift <player> <item> <amount>` command that moves an item from one player to another without ever duplicating or deleting it, including the case where the receiver disconnects half way.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Open `oxide/config/SafeKit.json` (Carbon: `carbon/configs/SafeKit.json`) and change the text value of `AllowedItems` to `apple,bandage,wood,cloth`. Save, then run `oxide.reload SafeKit` (Carbon: `c.reload SafeKit`). The plugin reads the setting in `Loaded()`, so a reload is needed. Type `/safekit cloth 3`. If the game does not know that short name, the plugin prints "Could not create item" to the console and tells the player the item could not be created, rather than failing silently.

</details>


<details>
<summary>Solution 2</summary>

The line `if (args == null || args.Length != 2)` already does it. `!= 2` rejects both too few and too many arguments, so `/safekit apple 5 extra` has three and receives the usage message. Using `< 2` instead would have silently ignored the extra word, which is often how hidden surprises start.

</details>


<details>
<summary>Solution 3</summary>

Add a dictionary `Dictionary<string, int> dailyTotal` and a day counter. Before creating the item, compute `int used; dailyTotal.TryGetValue(id, out used); if (used + amount > 100) { reply; return; }`. After the grant, store `used + amount`. Reset the dictionary when the day changes, for example by comparing `DateTime.UtcNow.Date` with a stored date. A comment should say that a plugin reload clears the memory-only totals, so a player could get a second 100 after a reload, and that saving the totals to the data file closes that gap at the cost of more file writes.

</details>


<details>
<summary>Solution 4</summary>

A sample table: (1) permission: check `home.use` on the chat path and on any console twin; (2) arguments: a home name from a fixed pattern, at most 20 letters; (4) rate: a 60 second cooldown kept across disconnects; (9) missing entities: re-resolve the player after any delay and check the saved position is not empty; (10) disconnect: cancel the pending teleport in `OnPlayerDisconnected` and do not charge a fee unless the teleport happened. Other good answers cover threat 8 (saved positions go in the data file at the moment they change).

</details>


<details>
<summary>Solution 5</summary>

Steps: (1) check the permission and the arguments; resolve the receiver by exact name or id and refuse if there are several matches; (2) refuse if the sender is the receiver; (3) remove the item and keep it in a variable, and stop if removal fails; (4) re-check that the receiver is still connected; (5) if so, give the item and log the transfer with both ids; (6) if not, put the item back into the sender and tell the sender, or store a pending delivery keyed by the receiver id and deliver on `OnPlayerConnected`; (7) never add before removing, so there is no moment at which the item exists twice.

</details>


## Knowledge check

**Question:** A button in your menu runs the console command `shop.buy apple 5 100`. What should the handler do?

- Trust the price because the button text came from your plugin
- Hide the button from players without permission and trust the rest
- Re-check the permission and use a server-side stored offer instead of the numbers in the command
- Reject the command if the player's name is unusual

<details>
<summary>Show the answer</summary>

**Answer:** Re-check the permission and use a server-side stored offer instead of the numbers in the command

A player can send the same console command without pressing the button, so only server-side state and checks can be trusted.

</details>


**Question:** Which order makes a one-time reward safest?

- Give the reward, then record the claim
- Record the claim (and save it), then give the reward, and undo the record if the reward could not be created
- Give the reward and never record the claim
- Record the claim in memory only and never save it

<details>
<summary>Show the answer</summary>

**Answer:** Record the claim (and save it), then give the reward, and undo the record if the reward could not be created

Recording first closes the gap in which a second request could pass the same check, and saving at once survives a crash.

</details>


**Question:** What does `int.TryParse(text, out amount)` leave in `amount` when the text is not a number?

- The previous value
- An error that stops the plugin
- Zero, with the method returning false, so you must test the returned value

<details>
<summary>Show the answer</summary>

**Answer:** Zero, with the method returning false, so you must test the returned value

Zero looks like a valid amount, so code that ignores the true/false result can accept bad input.

</details>


**Question:** A player's cooldown is cleared in `OnPlayerDisconnected`. What is the problem?

- The cooldown dictionary becomes too large
- The player can reset the cooldown by leaving and rejoining
- The hook does not exist
- The plugin will not reload

<details>
<summary>Show the answer</summary>

**Answer:** The player can reset the cooldown by leaving and rejoining

Cleanup that removes protective state at a moment the player controls hands them a way around the protection.

</details>


## Further reading

- [Oxide permissions guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/permissions.md): how permissions are registered, granted and checked on Oxide.
- [Carbon commands documentation](https://carbonmod.gg/devs/features/commands): the Carbon-only `[Permission]`, `[Group]`, `[AuthLevel]` and `[Cooldown]` attributes.
- [Oxide basic interface guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/basic-cui/basic-cui.md): shows that a button's command is run as a console command.
- [uMod approval guide](https://umod.org/guides/development/approval-guide): reviewers expect permissions, safeguards such as cooldowns, and configuration for values that differ per server.
- [Oxide data storage guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/data-storage.md): how data and configuration files are read and written.


---

← [L091 Hook debugging and plugin conflicts](Academy-L091-Hook-debugging-and-plugin-conflicts) | [L093 Credentials and player privacy](Academy-L093-Credentials-and-player-privacy) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
