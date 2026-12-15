[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L046 Granting and revoking permissions

| | |
| --- | --- |
| Module | 6 · Permissions and commands |
| Level | Intermediate |
| Time | About 35 minutes |
| Framework | Oxide |

**What you will learn**

- Grant and revoke a permission for a player with the Oxide and the Carbon console commands
- Use wildcards and the show commands to inspect permissions
- Call GrantUserPermission and RevokeUserPermission from a plugin with validated input
- Log permission changes with the OnUserPermissionGranted and OnUserPermissionRevoked hooks

**Before you start**

- [L045 Permission registration](Academy-L045-Permission-registration)


## In plain English

[Permission registration](Academy-L045-Permission-registration) taught you how a plugin declares a right and checks it. Nothing in that lesson gave the right to anyone, so by default no player passes the check. This lesson is about the other side: **granting** a permission means giving a player (or a group, which the next lesson covers) the right; **revoking** it means taking it away again.

There are two ways to change who holds a permission:

1. **From the server console.** The person who runs the server types a command such as `oxide.grant user 76561198000000000 permissionbasics.use`. This is the normal way, needs no plugin and is the way to try everything in this course.
2. **From plugin code.** A plugin can call `permission.GrantUserPermission(...)` or `permission.RevokeUserPermission(...)`. This is what a shop plugin does when a player buys VIP, or what an administration plugin does when a moderator uses a command. Because code that grants rights can be used to hand out all rights, it needs more care than any other code in this course.

The console is also where an owner asks questions: who has this permission, which permissions does this player hold? The `show` commands answer those.

Three small ideas you need first. A **Steam ID** is the long number that identifies a player's Steam account (for Rust it is a 17-digit number such as `76561198000000000`; this one is made up). A **wildcard** is a pattern that stands for many things at once: `*` means every permission and `permissionbasics.*` means every permission whose name starts with `permissionbasics.`. And an **audit log** is a written record of who changed what, which you use to answer "who gave this person that right?" after something goes wrong. The permission system helps with the last one by calling a hook every time a right is granted or revoked.

## Compatibility and framework notes

Everything in this lesson is **framework-specific** because the console commands differ:

| Task | Oxide | Carbon |
|---|---|---|
| Grant to a player | `oxide.grant user <name or id> <permission>` | `c.grant user <name or id> <permission>` |
| Grant to a group | `oxide.grant group <group> <permission>` | `c.grant group <group> <permission>` |
| Revoke | `oxide.revoke user\|group <name> <permission>` | `c.revoke user\|group <name> <permission>` |
| Inspect | `oxide.show perms`, `oxide.show perm <permission>`, `oxide.show user <name>`, `oxide.show group <name>`, `oxide.show groups` | `c.show` (run it without arguments to print its syntax) |
| Prefix shortcut | `o.grant` is a shortcut for `oxide.grant` | `o.` commands do not exist; use `c.` |
| Stored in | files `oxide.users` and `oxide.groups` (protobuf, saved on server shutdown) | SQLite file `<root>/servers/<identity>/carbon.perms.db` (or protobuf; see below) |

The Oxide forms come from the owners' permission guide. Wildcards (`*` and `prefix.*`) are documented there. the sources used for this course record that Carbon registers `c.grant`, `c.revoke` and `c.show` in its core plugin and that they print their syntax when run without arguments. They do *not* record the full argument grammar of the Carbon commands, so the table assumes the same shapes as Oxide; confirm by running the command with no arguments.

> **Unverified:** The exact Carbon argument forms for `c.grant`, `c.revoke` and `c.show`, and whether Carbon accepts a player name in place of an id, were not recorded in the sources used for this course. Run each command without arguments on your Carbon server to see its help text.

> **Unverified:** Carbon introduced SQLite permission storage in August 2025 and a command `c.migrate_perms_sql` (back: `c.migrate_perms_proto`). The config key `Permissions.PermissionSerialization` defaults to `0`, but which number means SQL is not stated in the sources used for this course. Do not edit permission files by hand; use the commands.

Plugin API differences: on Oxide `GrantUserPermission(string playerId, string permission, Plugin owner)` and `RevokeUserPermission(string playerId, string permission)` return nothing (`void`). On Carbon `GrantUserPermission(string id, string perm, BaseHookable owner)` returns a `bool` that is `false` unless the permission exists for that owner. A line that calls the method as a statement and ignores the result compiles on both. In both frameworks permission names are case-insensitive.

Hooks `OnUserPermissionGranted(string playerId, string permission)` and `OnUserPermissionRevoked(string playerId, string permission)` are documented for Oxide (category Permission). Carbon's community hooks include group permission events such as `OnGroupPermissionGranted` and `OnGroupPermissionRevoked`; the user-level hooks were not confirmed for Carbon.

> **Unverified:** Game members such as `BasePlayer.UserIDString`, `BasePlayer.displayName` and `ChatMessage` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

#### Step 1: Load a plugin that registers a permission

Use `PermissionBasics` from the previous lesson. Confirm in the console that it printed `permissionbasics.use registered: True`.

#### Step 2: Find your Steam ID

You need the id of the player to grant. While that player is on the server you can read it from the console's player list (the command for that is a game command, not an Oxide one, and is not covered by the sources used for this course, so use your server panel or a Steam profile tool). The id must be the 17-digit number, not the nickname. Names can change and two players can share one.

#### Step 3: Grant from the console

On Oxide, from the server console or RCON (remote console):

```text
oxide.grant user 76561198000000000 permissionbasics.use
```

On Carbon:

```text
c.grant user 76561198000000000 permissionbasics.use
```

Replace the sample id with the real one. You should see a confirmation line from the server.

#### Step 4: Check it

Oxide:

```text
oxide.show user 76561198000000000
oxide.show perm permissionbasics.use
```

Carbon: use `c.show` (with no arguments to read its help). Then, in game, type `/perks`.

#### Step 5: Revoke it

```text
oxide.revoke user 76561198000000000 permissionbasics.use
```

Carbon: `c.revoke user 76561198000000000 permissionbasics.use`. Type `/perks` again and expect the refusal message.

#### Step 6: Use a wildcard (carefully)

`oxide.grant user 76561198000000000 permissionbasics.*` grants every permission whose name starts with `permissionbasics.`. The owner's guide also documents a bare `*` for everything. A bare `*` hands over every permission of every plugin; use it for yourself on a private test server only.

#### Step 7: Make a plugin that grants with validation

Create `PermissionDesk.cs` from the next section. Copy it to the plugin folder. On Windows (PowerShell):

```powershell
Copy-Item .\PermissionDesk.cs C:\rustserver\oxide\plugins\PermissionDesk.cs
```

On Ubuntu (bash):

```bash
cp PermissionDesk.cs /home/rust/server/oxide/plugins/PermissionDesk.cs
```

On Carbon use `carbon/plugins`. The paths are examples. The allow-list names `permissionbasics.vip`, which exists only if you completed practice exercise 2 of [Permission registration](Academy-L045-Permission-registration); until then the desk will refuse it. Then grant yourself its management permission from the console: `oxide.grant user <yourId> permissiondesk.manage` (Carbon: `c.grant ...`).

## Complete example

**PermissionDesk.cs** (complete file)

```csharp
using System;

namespace Oxide.Plugins
{
    [Info("Permission Desk", "WildCat Studio", "1.0.0")]
    [Description("Lets a trusted staff member grant or revoke a short allow-list of permissions.")]
    public class PermissionDesk : RustPlugin
    {
        private const string ManagePermission = "permissiondesk.manage";

        // The ONLY permissions this desk may hand out or take back.
        private static readonly string[] Grantable =
        {
            "permissionbasics.use",
            "permissionbasics.vip"
        };

        private void Init()
        {
            permission.RegisterPermission(ManagePermission, this);
        }

        [ChatCommand("deskgrant")]
        private void CmdGrant(BasePlayer player, string command, string[] args)
        {
            if (!TryPrepare(player, args, "deskgrant", out string targetId, out string permissionName))
            {
                return;
            }

            permission.GrantUserPermission(targetId, permissionName, this);
            player.ChatMessage($"Granted {permissionName} to {targetId}.");
        }

        [ChatCommand("deskrevoke")]
        private void CmdRevoke(BasePlayer player, string command, string[] args)
        {
            if (!TryPrepare(player, args, "deskrevoke", out string targetId, out string permissionName))
            {
                return;
            }

            permission.RevokeUserPermission(targetId, permissionName);
            player.ChatMessage($"Revoked {permissionName} from {targetId}.");
        }

        // Audit: Oxide documents these hooks as notifications about permission changes.
        private void OnUserPermissionGranted(string playerId, string permissionName)
        {
            Puts($"AUDIT grant: {permissionName} -> {playerId}");
        }

        private void OnUserPermissionRevoked(string playerId, string permissionName)
        {
            Puts($"AUDIT revoke: {permissionName} <- {playerId}");
        }

        // Shared checks for both commands. Returns true only when every check passed.
        private bool TryPrepare(BasePlayer player, string[] args, string commandName, out string targetId, out string permissionName)
        {
            targetId = null;
            permissionName = null;

            if (player == null || !permission.UserHasPermission(player.UserIDString, ManagePermission))
            {
                player?.ChatMessage("You do not have permission to use /" + commandName + ".");
                return false;
            }

            if (args == null || args.Length != 2)
            {
                player.ChatMessage("Usage: /" + commandName + " <steamId> <permission>");
                return false;
            }

            // Digits only: parsing and printing the number again must give back the same 17 characters.
            // (ulong.TryParse alone would also accept a leading plus sign or spaces.)
            ulong parsedId;
            if (args[0].Length != 17 || !ulong.TryParse(args[0], out parsedId) || parsedId.ToString() != args[0])
            {
                player.ChatMessage("The Steam ID must be exactly 17 digits.");
                return false;
            }

            string requested = args[1];
            if (!IsGrantable(requested) || !permission.PermissionExists(requested))
            {
                player.ChatMessage("That permission cannot be changed here.");
                return false;
            }

            targetId = args[0];
            permissionName = requested;
            return true;
        }

        private static bool IsGrantable(string name)
        {
            foreach (string allowed in Grantable)
            {
                if (string.Equals(allowed, name, StringComparison.OrdinalIgnoreCase))
                {
                    return true;
                }
            }

            return false;
        }
    }
}
```

This file is source-reviewed only: it has not been compiled, executed or runtime-qualified.

> **Compatibility:** This example calls `permission.GrantUserPermission(targetId, permissionName, this)` as a statement and `permission.RevokeUserPermission(...)`, which is the Oxide form. It is expected to compile on Carbon too because the same shape is documented there, but this was not verified. The `out string` declarations in the argument list are a C# feature the sources used for this course list as acceptable (`out var`).

## How the code works

**`using System;`** brings in `StringComparison` (the `string` keyword needs no `using`). The permission list `Grantable` is a **static array**: a fixed list of text values shared by the whole class. It is the **allow-list**: only these two permissions can ever be granted or revoked through the desk.

**`Init()`** registers the single permission that protects the desk: `permissiondesk.manage`, following the lower-case prefix convention.

**The two commands** do almost nothing themselves. Each calls `TryPrepare`, which performs every check; if any fails it has already told the player why and returns false, and the command simply returns. Only when everything passed does the command call `permission.GrantUserPermission(targetId, permissionName, this)` (or the revoke call), and then confirm in chat.

**`TryPrepare`** is the heart of the lesson. In order it checks that: (1) the caller holds `permissiondesk.manage`; (2) exactly two arguments were given; (3) the first is exactly 17 characters and parses as a number with `ulong.TryParse`, which returns false instead of crashing when the text is not a number (the extra comparison `parsedId.ToString() != args[0]` rejects text such as a leading plus sign or a space, which `TryParse` alone would accept); (4) the permission is on the allow-list and is registered (`permission.PermissionExists(requested)`). The `out` parameters hand the cleaned values back to the caller. `player?.ChatMessage(...)` uses the **null-conditional operator** `?.`, which skips the call if `player` is null.

**The audit hooks.** `OnUserPermissionGranted(string playerId, string permission)` and its revoked twin are documented as notifications (no return value). The plugin writes an `AUDIT` line in the console log. The hooks are documented as notifications for permission changes, so they are the natural place for an audit line; whether every route (console grants, other plugins, group grants) reaches them was not confirmed in the sources used for this course, so do not treat the trail as complete evidence. The second parameter is named `permissionName` here instead of `permission` so it does not hide the plugin's own `permission` field.

## Expected behavior

If the plugin loads and you hold `permissiondesk.manage`, you should be able to type `/deskgrant 76561198000000000 permissionbasics.use` and see "Granted permissionbasics.use to 76561198000000000." You should also see an `AUDIT grant:` line in the console. `oxide.show user 76561198000000000` should then list the permission. `/deskrevoke` with the same arguments should reverse it and print an `AUDIT revoke:` line. If you try `/deskgrant 123 permissionbasics.use` you should see the Steam ID message, and `/deskgrant 76561198000000000 *` should be refused with "That permission cannot be changed here." A player without `permissiondesk.manage` should see the permission refusal and nothing should change.

## Common mistakes

- **Using the nickname instead of the Steam ID** in the plugin commands. The example demands a 17-digit number.
- **Misspelling the permission** in the console. The grant may appear to succeed but the plugin checks a different name. Use `oxide.show perms` to read the exact spelling.
- **Forgetting that changes need a registered permission.** On Carbon `GrantUserPermission` returns `false` unless the permission exists for that owner; granting an unregistered name may do nothing visible.
- **Revoking from the wrong place.** A right granted to a group stays in force after you revoke it from the player; the player still inherits it from the group (see the next lesson).
- **Granting `*` to a helper.** It hands over every right. Grant narrow rights.
- **Editing `oxide.users` or `oxide.groups` by hand.** They are binary protobuf files saved on shutdown. Back them up and use commands.
- **Mixing `o.` and `c.`.** Carbon does not recognise `oxide.*` or `o.*` commands unless an alias is configured.

## Troubleshooting

- **`/deskgrant` says "That permission cannot be changed here."** Either the permission is not in the allow-list or it is not registered. Check the spelling and that `PermissionBasics` is loaded.
- **The audit line does not appear.** The hook may not be fired for the path you used (this lesson did not confirm which routes reach it), or the plugin did not load. Check the console for compile errors; also confirm the hook name and its two `string` parameters.
- **The console grant says nothing and the player still cannot use the command.** Confirm the id, run `oxide.show user <id>` and compare with `oxide.show perm <permission>`.
- **A grant disappeared after a crash.** On Oxide, permission data is saved on server shutdown (per the sources used for this course). A crash before a save can lose changes; save regularly by stopping the server cleanly, or follow your host's save routine.
- **On Carbon the command is unknown.** Use `c.grant`, not `oxide.grant`, or configure an alias.

## Security considerations

Code that grants permissions is **privilege-escalation machinery**: whoever can reach it can make themselves more powerful.

**Naive version.**

*Fragment, not a complete file:*

```csharp
// NAIVE: trusts both arguments and grants anything to anyone.
[ChatCommand("grant")]
private void CmdGrant(BasePlayer player, string command, string[] args)
{
    permission.GrantUserPermission(args[0], args[1], this);
}
```

This is unsafe in four ways. It has no permission check, so any player can grant themselves any right. It does not check the argument count, so an empty command throws an exception. It accepts any permission name, including those of other plugins' administrative rights and wildcards. And it leaves no record. A single typing mistake or hostile player could make everyone an administrator.

**Safer version.** The complete example checks the caller's permission first, validates argument count and Steam ID, allows only an allow-list of narrow permissions that also must exist, and writes an audit line through the permission hooks. Additional guidance for any code that changes permissions:

- Give the management right to very few people, and never to the `default` group (every player).
- Never grant a permission that lets its holder grant more permissions, unless you intend a chain of trust.
- Treat chat commands as untrusted input; a player controls every character of `args`.
- Do not echo secrets. Permission changes are safe to log; passwords and tokens are not.
- Remember that console and RCON access is full control: protect RCON passwords and do not expose them in screenshots or configs you share.

## Performance considerations

Grants and revokes happen rarely, so their cost is negligible. The audit hooks run once per change. Do not loop over all players to compare permissions on every tick; ask the permission system when a command runs, and if you need a quick check in a hot hook (see [Items and inventory events](Academy-L041-Items-and-inventory-events)) keep a `HashSet<ulong>` that you update inside `OnUserPermissionGranted` and `OnUserPermissionRevoked`. Avoid calling `GetUserPermissions` repeatedly in a timer; each call allocates an array. On Carbon, large player counts are the reason for the SQLite store: the sources used for this course describe a 2 MB in-memory permissions file for about 50,000 users on Oxide.

## Practice exercises

1. **Console round trip.** Grant `permissionbasics.use` to your id, read it back with a `show` command, revoke it and read it again. Write the four commands for Oxide.
2. **Test the validation.** List three inputs that `/deskgrant` must refuse and the message you expect for each.
3. **Add a check command.** Add `/deskcheck <steamId> <permission>` using `permission.UserHasPermission`, protected by the same management permission.
4. **Extend the allow-list safely.** Add `permissionbasics.admin` to the allow-list and explain what new risk that creates.
5. **Cache an exemption.** Describe how a `HashSet<ulong>` of VIP ids would be kept up to date with the audit hooks.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Oxide: `oxide.grant user <id> permissionbasics.use`, then `oxide.show user <id>`, then `oxide.revoke user <id> permissionbasics.use`, then `oxide.show user <id>` again. The permission should be listed after the first show and absent after the second.

</details>


<details>
<summary>Solution 2</summary>

(a) `/deskgrant` with no arguments: the usage message. (b) `/deskgrant abc permissionbasics.use`: "The Steam ID must be exactly 17 digits." (c) `/deskgrant 76561198000000000 *`: "That permission cannot be changed here." A fourth: a caller without the management permission gets the permission refusal first.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("deskcheck")]
private void CmdCheck(BasePlayer player, string command, string[] args)
{
    if (!TryPrepare(player, args, "deskcheck", out string targetId, out string permissionName))
    {
        return;
    }

    bool has = permission.UserHasPermission(targetId, permissionName);
    player.ChatMessage($"{targetId} holds {permissionName}: {has}");
}
```
Reusing `TryPrepare` keeps all the validation in one place.

</details>


<details>
<summary>Solution 4</summary>

`permissionbasics.admin` guards the reset command. Anyone holding `permissiondesk.manage` could now give that right to themselves or an accomplice. The management right becomes equivalent to the right it can hand out, so only trusted staff should hold it. Keep the allow-list to rights you are happy to delegate.

</details>


<details>
<summary>Solution 5</summary>

Fill the set when players connect by testing `permission.UserHasPermission`, add the id in `OnUserPermissionGranted` when `permissionName` equals the VIP permission (parse `playerId` with `ulong.TryParse`), and remove it in `OnUserPermissionRevoked`. Hot hooks then test `vipSet.Contains(player.userID)` instead of calling the permission system. Note that a group grant changes users without a user-level event, so this cache alone is incomplete if you also grant through groups.

</details>


## Knowledge check

**Question:** Which console command grants a permission to one player on Oxide?

- `oxide.give user <id> <permission>`
- `oxide.grant user <id> <permission>`
- `c.grant user <id> <permission>`
- `permission.grant <id>`

<details>
<summary>Show the answer</summary>

**Answer:** `oxide.grant user <id> <permission>`

Oxide uses `oxide.grant`. Carbon's equivalent is `c.grant`; `o.` commands do not exist on Carbon.

</details>


**Question:** What does `oxide.grant user <id> myplugin.*` do?

- Grants every permission on the server.
- Grants every registered permission whose name starts with `myplugin.`.
- Creates a group.
- Nothing, wildcards are not allowed.

<details>
<summary>Show the answer</summary>

**Answer:** Grants every registered permission whose name starts with `myplugin.`.

The owners' guide documents `prefix.*` for one plugin's permissions and `*` for everything.

</details>


**Question:** Why does `PermissionDesk` check an allow-list as well as `PermissionExists`?

- Because `PermissionExists` is slow.
- Because a registered permission may be an administrative right of another plugin that this desk should never hand out.
- Because the allow-list replaces registration.
- Because Oxide requires an array.

<details>
<summary>Show the answer</summary>

**Answer:** Because a registered permission may be an administrative right of another plugin that this desk should never hand out.

Existence only proves the name is registered; the allow-list limits what the staff command may change, which prevents privilege escalation.

</details>


**Question:** What do `OnUserPermissionGranted` and `OnUserPermissionRevoked` return?

- A bool that cancels the change.
- An `int` count.
- Nothing; they are notification hooks used for logging.
- An `Item`.

<details>
<summary>Show the answer</summary>

**Answer:** Nothing; they are notification hooks used for logging.

They are documented as `void` hooks fired after the change, so they can audit but not block.

</details>


## Further reading

- [Oxide: permissions for server owners](https://docs.oxidemod.com/guides/owners/permissions): the official guide to `oxide.grant`, `oxide.revoke`, the show commands and wildcards.
- [Oxide: permissions for developers](https://docs.oxidemod.com/guides/developers/permissions): the API calls used in plugin code.
- [Oxide.Core Permission.cs](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Libraries/Permission.cs): the source of the signatures, wildcard handling and case-insensitivity.
- [Carbon permissions](https://carbonmod.gg/devs/features/permissions): Carbon's permission API page.
- [Carbon SQL permissions news post](https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/news/carbon/sql-permissions.md): the August 2025 announcement of SQLite permissions and the migration commands.


---

← [L045 Permission registration](Academy-L045-Permission-registration) | [L047 Permission groups and roles](Academy-L047-Permission-groups-and-roles) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
