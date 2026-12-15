[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L048 Administrative commands

| | |
| --- | --- |
| Module | 6 · Permissions and commands |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Explain why an admin command needs its own permission check inside the handler
- Register a ChatCommand that checks a permission before doing anything
- Look up a target player by exact SteamID without guessing
- Protect staff and the caller from their own mistakes (self-targeting, protected players)
- Recognise the Covalence and Carbon forms of the same idea

**Before you start**

- [L045 Permission registration](Academy-L045-Permission-registration)
- [L046 Granting and revoking permissions](Academy-L046-Granting-and-revoking-permissions)
- [L047 Permission groups and roles](Academy-L047-Permission-groups-and-roles)
- [L028 First chat command](Academy-L028-First-chat-command)


## In plain English

An **administrative command** is a command that changes the server or another player: healing someone, kicking someone, giving items, reloading a setting. A **chat command** is a line a player types into the in-game chat that starts with a slash, such as `/admin_heal`. Your plugin listens for that word and runs a **method** (a named block of instructions) when it arrives.

Here is the part that matters most in this lesson. **A command is a door, and the plugin is the only lock on it.** The game does not know that `/admin_kick` is meant for staff. If the method behind the command does not check who is calling, every player on the server can call it. Hiding the command name does not help; players share command names, read plugin pages and guess.

So every administrative command follows the same shape:

1. Work out **who** is calling.
2. Check that this caller holds the **permission** for this action. A permission is a named switch such as `adminbasics.kick` that an owner grants to a user or a group (you met permissions in [Permission registration](Academy-L045-Permission-registration), [Granting and revoking permissions](Academy-L046-Granting-and-revoking-permissions) and [Permission groups and roles](Academy-L047-Permission-groups-and-roles)).
3. Check the **arguments** (the words typed after the command). In this lesson we accept only one safe kind of target: an exact SteamID, the long number that identifies a Steam account.
4. Check that the target is a sensible one (not the caller, not a protected player).
5. Do the action.
6. Leave a short record in the server log.

Rust also has its own notion of staff: the server console commands `ownerid` and `moderatorid` give a Steam account owner or moderator rights, and the `users` command lists connected players and their SteamIDs. Those are Facepunch's built-in controls. Plugin permissions are a separate layer that you control, and they are the layer this course teaches, because they let an owner give a trusted helper exactly one power (kick, but not give items) instead of all or nothing.

> **Unverified:** The console commands `ownerid`, `moderatorid` and `users`, and the Oxide command `oxide.plugins`, are not recorded in the sources used for this course (Carbon's `c.plugins` is). They are widely used, but check each one on your own server (type the command without arguments, or consult Facepunch's and Oxide's documentation) before relying on its exact syntax or output.

> **Unverified:** Some tutorials check a property such as `player.IsAdmin` to decide who is staff. the sources used for this course behind this course did not confirm that member, so the lessons do not use it. If you want to read it, look it up in your IDE after referencing your server's assemblies, and treat it as a convenience, not a replacement for a named plugin permission.

## Compatibility and framework notes

- **Targets:** Oxide-style plugins (`namespace Oxide.Plugins`, `RustPlugin`). The complete example is written to load on Oxide and, because Carbon loads Oxide-style source plugins, in principle on Carbon too. It has not been compiled or run by the authors: it is source-reviewed only.
- **Same on both:** `[ChatCommand("name")]` with the handler `(BasePlayer player, string command, string[] args)`, and `permission.RegisterPermission`, `permission.UserHasPermission(player.UserIDString, perm)`.
- **Different on Oxide:** Oxide warns "Missing plugin name prefix" if a permission does not start with the lower-case plugin name and a dot. Carbon lowercases names and does not warn. Follow the prefix rule on both.
- **Covalence form (a different API surface):** Oxide also has a cross-game base class, `CovalencePlugin`, where commands use `[Command("name")]` and `[Permission("perm.name")]` and the handler receives an `IPlayer` instead of a `BasePlayer`. This lesson mentions it but does not mix it into the Rust examples.
- **Carbon-only:** Carbon adds `[Permission]`, `[Group]`, `[AuthLevel]` and `[Cooldown]` attributes on command methods. They do not exist on Oxide. A Carbon-labelled section follows below.
- **Game members:** `BasePlayer`, its `health` and `MaxHealth()`, `activePlayerList` and `Kick(...)` come from Rust's own assemblies.

> **Unverified:** Game members such as `BasePlayer.activePlayerList`, `health`, `MaxHealth()` and `Kick(string)` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

### Carbon section: the same command with Carbon-only attributes

This fragment is **Carbon-native** (`namespace Carbon.Plugins`, `CarbonPlugin`). It does not load on Oxide. The attributes stack on the method; the permission still has to be registered and granted.

*Fragment, not a complete file:*

```csharp
namespace Carbon.Plugins
{
    [Info("AdminBasicsCarbon", "WildCat Studio", "1.0.0")]
    public class AdminBasicsCarbon : CarbonPlugin
    {
        private void Init()
        {
            permission.RegisterPermission("adminbasicscarbon.heal", this);
        }

        [ChatCommand("admin_heal"), Permission("adminbasicscarbon.heal"), AuthLevel(2)]
        private void CmdHeal(BasePlayer player, string command, string[] args)
        {
            player.health = player.MaxHealth();
        }
    }
}
```

Carbon's documentation describes `[Permission]` as repeatable, `[AuthLevel(n)]` as a numeric staff level (0 player, 1 moderator, 2 owner, 3 developer) and `[Cooldown(ms)]` as a per-player delay in milliseconds. Keep a manual check in the body if the plugin must also run on Oxide.

> **Unverified:** Whether `[Permission]`, `[Group]` or `[AuthLevel]` may be used on a plugin declared in `namespace Oxide.Plugins` on Carbon is not confirmed. The source suggests it is possible because both base classes derive from `RustPlugin`, but no one has tested it.

### Covalence form (a different API surface)

Oxide's cross-game base class has its own command form. The method receives an `IPlayer` (a game-neutral player object) and the attributes stack:

*Fragment, not a complete file:*

```csharp
// CovalencePlugin, not RustPlugin. Different handler signature.
[Command("admin_heal"), Permission("adminbasics.heal")]
private void CmdHealCovalence(IPlayer player, string command, string[] args)
{
    // Reply to the player here. Check the IPlayer members in your IDE.
}
```

Use this form only when you intend to write a game-neutral plugin. The rest of this course uses `RustPlugin`.

## Step by step

1. Create a file named exactly `AdminBasics.cs`. The file name must equal the class name, including capital letters, or the loader refuses it.
2. Paste in the complete example below.
3. Copy the file into your server's plugin folder. On Oxide that is `oxide/plugins`. On Carbon it is `carbon/plugins`. The server compiles it on its own when the file appears.
4. Watch the server console. You should see a line that the plugin loaded (on Oxide, `Loading plugin "AdminBasics" v1.0.0`). If you see a compile error, read the Troubleshooting section.
5. Grant yourself the permission. In the server console (not in chat), on Oxide:

```text
oxide.grant user 76561198000000000 adminbasics.heal
oxide.grant user 76561198000000000 adminbasics.kick
```

On Carbon the same two lines start with `c.grant` instead of `oxide.grant`. Replace the long number with your own SteamID (the game's `users` console command is commonly used to list connected players with their SteamIDs; see the Unverified note above, or read the ID from your server panel or Steam profile).

6. Join the server and type `/admin_heal` in chat. Then try `/admin_kick` with the SteamID of a second test account.
7. Remove the permission with `oxide.revoke user <id> adminbasics.kick` (Carbon: `c.revoke`) and try again. The command should now refuse you. That refusal is the whole point of this lesson.

## Complete example

This is an original Oxide-style plugin. It has two commands and one "protected" permission that stops a kick.

**AdminBasics.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("AdminBasics", "WildCat Studio", "1.0.0")]
    [Description("Two permission-protected admin chat commands.")]
    public class AdminBasics : RustPlugin
    {
        private const string PermHeal = "adminbasics.heal";
        private const string PermKick = "adminbasics.kick";
        private const string PermProtected = "adminbasics.protected";
        private const int MaxReasonLength = 60;

        private void Init()
        {
            permission.RegisterPermission(PermHeal, this);
            permission.RegisterPermission(PermKick, this);
            permission.RegisterPermission(PermProtected, this);
        }

        [ChatCommand("admin_heal")]
        private void CmdHeal(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermHeal))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            player.health = player.MaxHealth();
            player.ChatMessage("You were healed.");
            Puts("AUDIT " + player.UserIDString + " used /" + command);
        }

        [ChatCommand("admin_kick")]
        private void CmdKick(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermKick))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (args == null || args.Length < 1)
            {
                player.ChatMessage("Usage: /admin_kick <SteamID> [reason]");
                return;
            }

            ulong targetId;
            if (!ulong.TryParse(args[0], out targetId))
            {
                player.ChatMessage("The first argument must be a SteamID (digits only).");
                return;
            }

            BasePlayer target = FindActivePlayer(targetId);
            if (target == null)
            {
                player.ChatMessage("No connected player has that SteamID.");
                return;
            }

            if (target == player)
            {
                player.ChatMessage("You cannot kick yourself.");
                return;
            }

            if (permission.UserHasPermission(target.UserIDString, PermProtected))
            {
                player.ChatMessage("That player is protected and cannot be kicked.");
                return;
            }

            string reason = "Removed by staff";
            if (args.Length > 1)
            {
                reason = string.Join(" ", args, 1, args.Length - 1);
                if (reason.Length > MaxReasonLength)
                {
                    reason = reason.Substring(0, MaxReasonLength);
                }
            }

            target.Kick(reason);
            player.ChatMessage("Kicked " + target.UserIDString + ".");
            Puts("AUDIT " + player.UserIDString + " kicked " + target.UserIDString);
        }

        private BasePlayer FindActivePlayer(ulong id)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate.userID == id)
                {
                    return candidate;
                }
            }
            return null;
        }
    }
}
```

Source-reviewed only: not compiled, not executed, not runtime-qualified.

## How the code works

**The top of the file.** `namespace Oxide.Plugins { ... }` wraps the plugin in the namespace (a named container for code) that Oxide expects. The `[Info(...)]` line is an **attribute**: a label in square brackets that attaches information to the class below it (title, author, version). The class declaration `public class AdminBasics : RustPlugin` is on one line on purpose; the Oxide loader reads it line by line. `: RustPlugin` means the class **inherits** from the Rust base class, which is how it gains `permission`, `Puts` and the command machinery.

**The three constants.** A `const` is a value that never changes. Naming each permission once, in one place, prevents the classic mistake of registering `adminbasics.kick` and checking `adminbasics.Kick` or `adminbasics.kik`. (Permission names are not case-sensitive in Oxide, but a misspelling still creates a different name.)

**`Init()`.** The server calls `Init()` once when the plugin loads. `permission.RegisterPermission(name, this)` tells the permission system that this plugin owns the name; `this` means "this plugin". Registering is what makes the permission appear in `oxide.show perms` and lets an owner grant it.

**`CmdHeal`.** The attribute `[ChatCommand("admin_heal")]` binds the command to the method. The three parameters are fixed: the player who typed it, the command word, and the list of words after it (`args`). The first statement is the lock: if the caller does not hold `adminbasics.heal`, the method sends a message and ends with `return`. The line that does the work comes only after that check. `player.health = player.MaxHealth();` sets health to the maximum.

**`CmdKick`.** Read it from the top as a series of gates, each ending in `return` when it fails:

- permission gate;
- argument count gate: `args == null || args.Length < 1` stops an empty command (without it, `args[0]` would throw an error because there is nothing at position 0);
- number gate: `ulong.TryParse` converts the text to a SteamID number. `TryParse` never throws; it returns `false` when the text is not a valid number. A `ulong` is an unsigned 64-bit whole number, the type Rust uses for `userID`;
- existence gate: the helper `FindActivePlayer` returns `null` ("no object") when no connected player has that ID;
- self gate and protected gate: you cannot kick yourself, and a player holding `adminbasics.protected` cannot be kicked by this command.

Only then does it build the reason, shorten it to 60 characters, and call `target.Kick(reason)`.

**`FindActivePlayer`.** It walks `BasePlayer.activePlayerList` (the list of connected players) and compares the numeric `userID`. It returns the first match or `null`. Comparing the whole number is exact: there is no way to hit the wrong player.

**The log lines.** `Puts(...)` writes to the server console. Each admin action logs the caller's SteamID and the target's SteamID, and nothing else. No names, no addresses.

## Expected behavior

If the plugin loads, you should see it listed by the plugin-list command of your framework (`oxide.plugins` on Oxide, `c.plugins` on Carbon), and the three permissions should appear when you list permissions (`oxide.show perms`).

- A player with no grants who types `/admin_heal` should see "You do not have permission to use this command." and nothing else should happen.
- A player with `adminbasics.heal` should be healed and the console should show an `AUDIT` line.
- `/admin_kick` with no argument should show the usage line. `/admin_kick abc` should say the argument must be a SteamID. A valid ID that is not online should say no connected player has it.
- A protected player should survive the kick attempt.

These are expectations from reading the code. Confirm them on a private test server.

## Common mistakes

- **File name differs from the class name.** `adminbasics.cs` or `Admin_Basics.cs` will not load; the loader reports that the file name must match the main class.
- **Class declaration split over two lines.** Writing `public class AdminBasics` and then `: RustPlugin` on the next line breaks the loader's line scan.
- **Adding a constructor.** The main plugin class must not have one. Use `Init()` instead.
- **Registering a permission but never checking it** (or checking a different spelling). The command then works for everyone, or for nobody.
- **Forgetting to grant the permission** and concluding the plugin is broken. A fresh permission is held by nobody until an owner grants it.
- **Checking the permission after doing the work.** Order matters; the check is the first thing the handler does.
- **Using `args[0]` without checking `args.Length`.** The handler throws an error on an empty command.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Console says the file "is a uMod plugin, not an Oxide plugin" | The namespace line says `uMod.Plugins` | Use `namespace Oxide.Plugins` |
| "Missing plugin name prefix" warning | The permission does not start with `adminbasics.` | Rename it with the lower-case plugin name and a dot |
| Command prints nothing and nothing happens | You typed the command in the F1 console, not chat | Chat commands start with `/` in the chat box |
| Permission check always fails for you | Not granted, or granted to a different SteamID | Use `oxide.show user <id>` (Carbon: `c.show`) to see what the user holds |
| "Main plugin class should not have a constructor defined" | A constructor was added | Remove it and use `Init()` |
| You edited the file and nothing changed | The file watcher is off or the save failed | Reload by hand: `oxide.reload AdminBasics` (Carbon: `c.reload AdminBasics`) |

## Security considerations

### The naive version

This is what many first attempts look like. It is shown so you can recognise it; do not use it.

*Fragment, not a complete file:*

```csharp
[ChatCommand("kick")]
private void CmdKick(BasePlayer player, string command, string[] args)
{
    BasePlayer target = BasePlayer.Find(args[0]);
    target.Kick(args[1]);
}
```

Why this is unsafe, precisely:

- **No permission check.** Any connected player can kick any other player. The command name is the only "protection", and names are easy to guess.
- **No argument check.** `args[0]` and `args[1]` throw an error when the player types a short command, spamming your logs and wasting server time.
- **Unchecked target.** If no player matches, `target` is `null`, and `target.Kick(...)` throws a null-reference error. A match by partial name could also pick the wrong player (the next lessons cover why).
- **Unbounded text.** `args[1]` goes straight to the kick screen; a huge or misleading string is shown to the victim.
- **No record.** Nothing says who kicked whom.
- **Name collision.** A short word like `kick` is a likely clash with other plugins (see [Designing commands](Academy-L105-Designing-commands-names-help-text-and-conflicts)).

### The safer version

The complete example above fixes each point: permission first, argument count, exact SteamID, self and protected checks, a length limit and an audit line.

### Wider points

- **Hiding a command is not security.** Players can type any command name. Only the permission check counts.
- **Granting `*` or a plugin wildcard hands over everything.** Grant one permission at a time, to a group, and keep the `protected` permission on the people who must not be kicked.
- **Staff accounts are targets.** Anyone who steals an account that holds `adminbasics.kick` can use it. Keep the number of holders small.
- **Server console is trusted.** On Oxide, `UserHasPermission` returns true for the special id `server_console`. That is why [console commands](Academy-L049-Console-commands-and-command-contexts) must refuse any caller they cannot identify instead of mapping it to that id.
- **Check the framework's own rules too.** A player cannot become an admin by typing your command, but a plugin that runs `ownerid` for them can. Never write a command that grants staff rights from player input.

## Performance considerations

Chat commands run only when someone types them, so they are cheap. Still:

- Walking `BasePlayer.activePlayerList` is fast for a few hundred players, but do it once per command, not once per word of the argument.
- `Puts` writes to the console and a log file. Admin commands are rare, so logging every one is fine. Do not log inside a hook that fires many times a second.
- Commands run on the main thread (the one thread that also runs the game). A slow command freezes the server for everyone, so keep command bodies short and avoid file reads and web requests inside them.
- The `Init()` registration runs once; do not register permissions inside a command.

## Practice exercises

1. **Easy.** Add a third permission, `adminbasics.sethealth`, and a command `/admin_sethealth <SteamID> <number>` that sets the target's health. Clamp the number between 1 and the player's maximum.
2. **Easy.** Change the "no permission" message so it names the permission the caller needs. Decide whether that leaks anything useful to an attacker.
3. **Medium.** Add a `/admin_whois <SteamID>` command that replies with whether the player is online and whether they hold `adminbasics.protected`. Which permission should guard it?
4. **Medium.** Make the kick log line say how many characters of reason were supplied but not the reason itself. Explain why that is a better audit record.
5. **Hard.** Write down the six gates of `CmdKick` in order, then explain what bug you could introduce by moving the protected-player check before the permission check.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Register `adminbasics.sethealth` in `Init()`. In the handler: check the permission, require `args.Length >= 2`, parse the id with `ulong.TryParse`, parse the number with `float.TryParse`, find the player, then clamp:

*Fragment, not a complete file:*

```csharp
float value;
if (!float.TryParse(args[1], out value)) { player.ChatMessage("Health must be a number."); return; }
float max = target.MaxHealth();
if (value < 1f) value = 1f;
if (value > max) value = max;
target.health = value;
```

Clamping means a typo such as 99999 cannot produce an invalid health value.

</details>


<details>
<summary>Solution 2</summary>

Naming the permission helps staff debug their own setup. It reveals only a permission name that is already visible on the plugin page, so the leak is small. Many owners prefer a neutral message so players cannot map the plugin's powers. Either choice is defensible; decide on purpose.

</details>


<details>
<summary>Solution 3</summary>

Guard it with its own permission (for example `adminbasics.whois`), because even "who is online" is information staff may not want every helper to have. Use the same gate order: permission, argument count, parse, find, then reply.

</details>


<details>
<summary>Solution 4</summary>

Log `"AUDIT " + id + " kicked " + targetId + " reasonLength=" + reason.Length`. Free text typed by staff may contain a player's name, a link or other personal data. Logging only the length keeps the audit useful (an action happened, with or without a reason) while avoiding storing text you did not need.

</details>


<details>
<summary>Solution 5</summary>

The gates are: permission, argument count, number parse, target exists, not self, not protected. If the protected check runs first, an unprivileged player could probe which SteamIDs are protected (the reply differs) without ever holding the kick permission. Authorisation checks come first so unauthorised callers learn nothing.

</details>


## Knowledge check

**Question:** What decides whether a chat command is "admin only"?

- The command name is hard to guess
- The plugin checks a permission inside the handler
- The game hides the command from non-admins automatically
- The file name ends in `Admin`

<details>
<summary>Show the answer</summary>

**Answer:** The plugin checks a permission inside the handler

The game does not know your command is for staff. Only your own check, performed before the action, restricts it.

</details>


**Question:** Why use `ulong.TryParse` instead of `ulong.Parse` on a typed argument?

- It runs faster
- It returns false for bad text instead of throwing an error
- It accepts names as well as numbers
- It removes the need for a permission check

<details>
<summary>Show the answer</summary>

**Answer:** It returns false for bad text instead of throwing an error

Players type anything. `TryParse` lets you reply politely; `Parse` throws on bad input.

</details>


**Question:** In `CmdKick`, why is the permission checked before the arguments?

- Permissions are cheaper to check
- The compiler requires this order
- Unauthorised callers should learn nothing about targets or valid input
- Arguments cannot be checked until later

<details>
<summary>Show the answer</summary>

**Answer:** Unauthorised callers should learn nothing about targets or valid input

Different error replies for different inputs would let an unauthorised caller probe the server.

</details>


**Question:** Which line is a Carbon-only feature?

- `[ChatCommand("admin_kick")]`
- `permission.UserHasPermission(...)`
- `[AuthLevel(2)]` on a command method
- `permission.RegisterPermission(...)`

<details>
<summary>Show the answer</summary>

**Answer:** `[AuthLevel(2)]` on a command method

`[AuthLevel]`, `[Permission]`, `[Group]` and `[Cooldown]` are Carbon attributes and do not exist on Oxide.

</details>


## Further reading

- [Oxide attributes (ChatCommand, ConsoleCommand, Command, Permission)](https://docs.oxidemod.com/guides/developers/attributes): the official list of command attributes and their handler shapes.
- [Oxide permissions for developers](https://docs.oxidemod.com/guides/developers/permissions): registering and checking permissions.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): naming rules for commands and permissions, and the advice to validate input.
- [Oxide owner guide: permissions](https://docs.oxidemod.com/guides/owners/permissions): the `oxide.grant`, `oxide.revoke` and `oxide.show` commands used above.
- [Carbon commands](https://carbonmod.gg/devs/features/commands): Carbon's command attributes, including `[Permission]` and `[AuthLevel]`.

Next: [Console commands and command contexts](Academy-L049-Console-commands-and-command-contexts) covers the same powers when they are reached from a console instead of chat.


---

← [L047 Permission groups and roles](Academy-L047-Permission-groups-and-roles) | [L049 Console commands and command contexts](Academy-L049-Console-commands-and-command-contexts) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
