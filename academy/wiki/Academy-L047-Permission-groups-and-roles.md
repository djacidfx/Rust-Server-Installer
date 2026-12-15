[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L047 Permission groups and roles

| | |
| --- | --- |
| Module | 6 · Permissions and commands |
| Level | Intermediate |
| Time | About 35 minutes |
| Framework | Oxide |

**What you will learn**

- Explain what a permission group is and how the default and admin groups behave
- Create groups, set parents and add players to groups with console commands on Oxide and Carbon
- Create and populate groups from plugin code idempotently with the Oxide permission API
- Avoid the common role-design mistakes - granting to default, parent loops and automatic admin membership

**Before you start**

- [L045 Permission registration](Academy-L045-Permission-registration)
- [L046 Granting and revoking permissions](Academy-L046-Granting-and-revoking-permissions)


## In plain English

Granting a permission to one player at a time is fine for ten players. On a server with a thousand players, a shop plugin and three moderators it becomes unmanageable. A **permission group** solves this. A group is a named collection of permissions; you put players *into* the group and they hold every permission the group holds. Change the group once and every member changes with it.

In everyday words a group is a **role**: "VIP", "moderator", "builder". The permission system itself only knows groups; "role" is the word server owners use for what a group means in their community.

Every group has three pieces of information:

- A **name** used by commands, such as `vip`. It has no spaces and is stable.
- A **title**, the friendly label shown to people, such as `VIP Player`.
- A **rank**, a whole number. the sources used for this course list the rank as the third argument of `CreateGroup`; Oxide stores it but, as far as the sources used for this course record, gives it no automatic effect beyond ordering. Use it to describe how senior a group is, for example 0 for members and 100 for administrators.

Groups can also have a **parent**: another group they inherit from. If `moderator` has parent `vip`, a moderator holds everything `moderator` holds plus everything `vip` holds. Children inherit; parents do not inherit from children. You choose the parent deliberately; a careless parent makes one role silently richer than you meant.

Two groups exist before you create anything. From the sources used for this course (the owner's permission guide and `oxide.config.json`): the group **`default`** contains **every player** automatically, and the group **`admin`** is for owners and administrators. The names come from the `DefaultGroups` section of `oxide.config.json` (`Players` is `default`, `Administrators` is `admin`). Their most important consequence is that *anything you grant to `default` is granted to every player on the server*.

This lesson shows the console commands first, then a plugin, `RoleSetup`, that creates two roles on startup, sets a parent, fills them with permissions and lets a trusted staff member add players to the VIP role. It is the group half of [the permission-controlled commands project](Academy-P08-Permission-controlled-commands).

## Compatibility and framework notes

| Task | Oxide | Carbon |
|---|---|---|
| Create a group | `oxide.group add <group> [title] [rank]` | `c.group` (syntax not recorded) |
| Delete a group | `oxide.group remove <group>` | `c.group` |
| Change title or rank | `oxide.group set <group> <title> [rank]` | `c.group` |
| Set a parent | `oxide.group parent <group> <parentgroup>` | `c.group` |
| Add or remove a member | `oxide.usergroup add\|remove <user> <group>` | `c.usergroup` (syntax not recorded) |
| Grant to a group | `oxide.grant group <group> <permission>` | `c.grant group <group> <permission>` |
| List | `oxide.show groups`, `oxide.show group <name>` | `c.show` |

The Oxide commands come from the owners' permission guide. Carbon's core plugin registers `c.group`, `c.usergroup`, `c.grant`, `c.revoke` and `c.show`, and the sources used for this course say that the grant, revoke and show commands print their syntax when run without arguments. The sources used for this course do not record the grammar of `c.group` and `c.usergroup`.

> **Unverified:** The argument forms of `c.group` and `c.usergroup` were not recorded in the sources used for this course. Run each with no arguments on your Carbon server to read its help text before relying on the table's assumption that they mirror Oxide.

The plugin API is the same shape on both frameworks, with differences in detail:

- Oxide: `bool CreateGroup(string groupName, string groupTitle, int groupRank)`, `bool GroupExists(string groupName)`, `void AddUserGroup(string playerId, string groupName)`, `void RemoveUserGroup(string playerId, string groupName)`, `bool UserHasGroup(string playerId, string groupName)`, `bool SetGroupParent(string groupName, string parentGroupName)`, `string GetGroupParent(string groupName)`, `void GrantGroupPermission(string groupName, string permission, Plugin owner)`, `void RevokeGroupPermission(string groupName, string permission)`, `bool GroupHasPermission(string groupName, string permission)`, `string[] GetGroupPermissions(string groupName, bool parents = false)`, `string[] GetGroups()`, `string[] GetUserGroups(string playerId)`.
- Carbon: `CreateGroup(string group, string title, int rank)` and `AddUserGroup(string id, string name, bool addIfNotExisting = false)`, with the others documented as the same shapes.

### Carbon-only section: Carbon's default group settings

This subsection is **Carbon-only**. Carbon's `config.json` has a `Permissions` section whose keys, per the sources used for this course, include default group names `default`, `admin` and `moderator`, auto-grant flags and `BypassAdminCooldowns`, plus `PermissionSerialization`. Carbon therefore ships with a `moderator` group name in its configuration that stock Oxide does not. The sources used for this course do not describe what the auto-grant flags do; read Carbon's configuration page before changing them. Permission data lives in SQLite (`carbon.perms.db`) or protobuf depending on the serialization setting and can be migrated with `c.migrate_perms_sql` and `c.migrate_perms_proto`.

> **Unverified:** Game members such as `BasePlayer.UserIDString` and `ChatMessage` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** The exact result of `SetGroupParent` when a parent would create a loop (for example A is the parent of B and B the parent of A) was not documented in the sources used for this course. The method returns `bool`; check the result and log it, and do not rely on a particular outcome.

## Step by step

#### Step 1: Plan the roles on paper

Write each role, what it should be allowed to do, and who may hand it out.

| Role (group) | Title | Rank | Parent | Permissions | Who adds members |
|---|---|---|---|---|---|
| `default` (built in) | Players | built in | none | none from this plugin | automatic |
| `vip` | VIP Player | 10 | none | `permissionbasics.use` | `rolesetup.manage` holders |
| `moderator` | Moderator | 50 | `vip` | `permissiondesk.manage` | the server owner only, from the console |

A role that can create other powerful roles should never be given out by chat. That is why `moderator` is console-only.

#### Step 2: Try it in the console first (Oxide)

```text
oxide.group add vip VIP 10
oxide.grant group vip permissionbasics.use
oxide.usergroup add 76561198000000000 vip
oxide.show group vip
oxide.group add moderator Moderator 50
oxide.group parent moderator vip
oxide.show groups
```

Carbon: use `c.group`, `c.usergroup`, `c.grant group ...` and `c.show` after reading each command's help text.

#### Step 3: Install the plugin

Create `RoleSetup.cs` (file name equal to class name). On Windows (PowerShell):

```powershell
Copy-Item .\RoleSetup.cs C:\rustserver\oxide\plugins\RoleSetup.cs
```

On Ubuntu (bash):

```bash
cp RoleSetup.cs /home/rust/server/oxide/plugins/RoleSetup.cs
```

On Carbon use `carbon/plugins`. The paths are examples. Load `PermissionBasics` and `PermissionDesk` too, so their permissions exist.

#### Step 4: Read the startup log

After loading, the console should report which groups and grants were created or already existed, and any that were skipped.

#### Step 5: Use it

Grant `rolesetup.manage` to yourself from the console, then in game type `/roleadd <steamId> vip` and `/role <steamId>` to see the player's groups.

## Complete example

**RoleSetup.cs** (complete file)

```csharp
using System;

namespace Oxide.Plugins
{
    [Info("Role Setup", "WildCat Studio", "1.0.0")]
    [Description("Creates vip and moderator groups at startup and lets staff add players to vip.")]
    public class RoleSetup : RustPlugin
    {
        private const string ManagePermission = "rolesetup.manage";
        private const string VipGroup = "vip";
        private const string ModeratorGroup = "moderator";

        private void Init()
        {
            permission.RegisterPermission(ManagePermission, this);
        }

        // Safe to run on every start: each step checks before it changes anything.
        private void OnServerInitialized()
        {
            EnsureGroup(VipGroup, "VIP Player", 10);
            EnsureGroup(ModeratorGroup, "Moderator", 50);

            EnsureGroupPermission(VipGroup, "permissionbasics.use");
            EnsureGroupPermission(ModeratorGroup, "permissiondesk.manage");

            if (permission.GetGroupParent(ModeratorGroup) != VipGroup)
            {
                bool ok = permission.SetGroupParent(ModeratorGroup, VipGroup);
                Puts($"Parent of {ModeratorGroup} set to {VipGroup}: {ok}");
            }
        }

        private void EnsureGroup(string name, string title, int rank)
        {
            if (permission.GroupExists(name))
            {
                return;
            }

            bool created = permission.CreateGroup(name, title, rank);
            Puts($"Group {name} created: {created}");
        }

        private void EnsureGroupPermission(string group, string permissionName)
        {
            if (!permission.PermissionExists(permissionName))
            {
                PrintWarning($"Skipped {permissionName}: it is not registered (is its plugin loaded?).");
                return;
            }

            if (permission.GroupHasPermission(group, permissionName))
            {
                return;
            }

            permission.GrantGroupPermission(group, permissionName, this);
            Puts($"Granted {permissionName} to group {group}.");
        }

        [ChatCommand("roleadd")]
        private void CmdRoleAdd(BasePlayer player, string command, string[] args)
        {
            if (!CanManage(player))
            {
                return;
            }

            if (args == null || args.Length != 2)
            {
                player.ChatMessage("Usage: /roleadd <steamId> vip");
                return;
            }

            // Digits only: parsing and printing the number again must give back the same text.
            ulong parsedId;
            if (args[0].Length != 17 || !ulong.TryParse(args[0], out parsedId) || parsedId.ToString() != args[0])
            {
                player.ChatMessage("The Steam ID must be exactly 17 digits.");
                return;
            }

            // Only the vip group may be handed out in chat. Never admin, never moderator.
            if (!string.Equals(args[1], VipGroup, StringComparison.OrdinalIgnoreCase))
            {
                player.ChatMessage("Only the vip group can be added here.");
                return;
            }

            permission.AddUserGroup(args[0], VipGroup);
            player.ChatMessage($"Added {args[0]} to {VipGroup}.");
        }

        [ChatCommand("role")]
        private void CmdRole(BasePlayer player, string command, string[] args)
        {
            if (!CanManage(player))
            {
                return;
            }

            string targetId = (args != null && args.Length == 1) ? args[0] : player.UserIDString;
            string[] groups = permission.GetUserGroups(targetId);
            player.ChatMessage(groups.Length == 0
                ? $"{targetId} is in no groups."
                : $"{targetId}: {string.Join(", ", groups)}");
        }

        // Audit: Oxide documents this hook as a notification that a user was added to a group.
        private void OnUserGroupAdded(string playerId, string groupName)
        {
            Puts($"AUDIT group add: {playerId} -> {groupName}");
        }

        private bool CanManage(BasePlayer player)
        {
            if (player != null && permission.UserHasPermission(player.UserIDString, ManagePermission))
            {
                return true;
            }

            player?.ChatMessage("You do not have permission to use that command.");
            return false;
        }
    }
}
```

This file is source-reviewed only: it has not been compiled, executed or runtime-qualified.

## How the code works

**`using System;`** supplies `StringComparison`. The class registers its own permission, `rolesetup.manage`, in `Init()`, for the chat commands.

**`OnServerInitialized()`** is where the groups are made. It runs after the server has started and also when you reload the plugin on a running server, so the code has to be **idempotent**, a word meaning "doing it twice has the same result as doing it once". That is why each helper checks first: `EnsureGroup` returns early if `GroupExists` is true, and `EnsureGroupPermission` returns early if `GroupHasPermission` is true. Without those checks a reload would raise duplicate-warning noise or overwrite an administrator's later changes.

**`EnsureGroupPermission`** also checks `permission.PermissionExists(permissionName)` first. The permissions it grants belong to other plugins (`PermissionBasics`, `PermissionDesk`). If those plugins have not loaded yet, the name does not exist, and the code prints a warning and skips it instead of pretending to succeed. Plugin load order is not something to rely on; a later reload of `RoleSetup` once the others are loaded repeats the work safely. In larger systems you would also use the `OnPluginLoaded` hook or the `// Requires:` comment, covered in later lessons.

**The parent.** `GetGroupParent` returns the current parent's name; the code calls `SetGroupParent` only if it differs and prints the `bool` result. The result matters because the sources used for this course list `SetGroupParent` as returning `bool`, and the exact behaviour on an impossible parent is not documented.

**`/roleadd`.** It checks the caller's right through `CanManage`, then the argument count, then the Steam ID format (17 characters that `ulong.TryParse` accepts and that print back identically, which rules out a leading plus sign or spaces), then that the group named is exactly `vip` before calling `permission.AddUserGroup(args[0], VipGroup)`. The constant is passed, not `args[1]`, so a typo or case difference cannot create a new group name.

**`/role`.** `permission.GetUserGroups(targetId)` returns an array of group names. The conditional operator `condition ? a : b` picks one of two messages, and `string.Join(", ", groups)` glues the names together.

**`OnUserGroupAdded(string playerId, string groupName)`** is the Oxide-documented notification (no return value); it is the natural place for an audit line. Whether every route (console commands, other plugins) reaches it was not confirmed in the sources used for this course, so treat the trail as a convenience, not complete evidence.

## Expected behavior

If the plugin loads after `PermissionBasics` and `PermissionDesk`, the console should show "Group vip created: True", "Group moderator created: True", grant lines for the two permissions and a line about the parent. On later reloads you should see no creation messages, because everything already exists. `oxide.show groups` should list `vip` and `moderator` (and the built-in `default` and `admin`). A player added to `vip` should be able to use `/perks`. A player in `moderator` should inherit `/perks` through the parent. If `PermissionBasics` is not loaded the console should show a "Skipped ... not registered" warning.

A staff member holding `rolesetup.manage` typing `/roleadd 76561198000000000 vip` should see "Added 76561198000000000 to vip." and an `AUDIT group add:` line. Trying `/roleadd 76561198000000000 admin` should be refused.

## Common mistakes

- **Granting to `default` by accident.** `oxide.grant group default somepermission` gives that right to every player. It is correct for something like `/help`, and disastrous for anything else.
- **Creating the group in every start-up without checking.** The result is duplicate attempts and overwritten settings. Use `GroupExists`.
- **A group name with capital letters or spaces.** Use lower-case short names in code and let the title carry the pretty text.
- **Thinking the rank enforces anything.** Treat it as information unless the documentation for your framework says otherwise; do not rely on it for security.
- **Parent loops.** Do not make two groups each other's parent. Draw the inheritance as a tree on paper.
- **Granting before the permission exists.** Another plugin's permission may be unregistered at that moment. Check `PermissionExists`.
- **Using `admin` as a catch-all staff role.** The `admin` group is meant for owners and administrators; do not add ordinary staff to it just to give them one command. Give them a narrow role such as `moderator` instead.
- **Passing `args[1]` straight into `AddUserGroup`.** It lets a player pick any group, including `admin`.

## Troubleshooting

- **"Group vip created: False".** `CreateGroup` returned false. The most likely reason is that the group already exists or the name is invalid; check `oxide.show groups`.
- **A VIP cannot use `/perks`.** Check three things: the group holds `permissionbasics.use` (`oxide.show group vip`), the player is in the group (`oxide.show user <id>`), and `PermissionBasics` is loaded.
- **A moderator lacks VIP rights.** The parent may not be set. Run `oxide.show group moderator` and look for the parent, or set it with `oxide.group parent moderator vip`.
- **Changes vanish after a crash.** Oxide saves permission data on a clean shutdown (per the sources used for this course). Back up `oxide.users` and `oxide.groups`.
- **On Carbon, the group commands print a help text instead of acting.** Read the help text; the argument grammar may differ from Oxide.
- **`/role` shows nothing.** The player may be in no groups beyond the built-in default, or the id is wrong.

## Security considerations

Groups multiply the effect of one mistake: a wrong grant to a group applies to every member.

**Naive version.**

*Fragment, not a complete file:*

```csharp
// NAIVE: anyone can put anyone in any group, including admin.
[ChatCommand("setgroup")]
private void CmdSetGroup(BasePlayer player, string command, string[] args)
{
    permission.AddUserGroup(args[0], args[1]);
}
```

This is unsafe because it has no permission check (any player can run it), no argument-count check (an exception on empty input), no validation of the target and, above all, it lets the caller name any group. A player typing `/setgroup <own id> admin` promotes themselves to an administrator. This is a classic **privilege escalation**: gaining rights beyond what you were given.

**Safer version.** The example restricts the command to holders of a dedicated management permission, validates every argument, and ignores the group text from the player in favour of a constant, so only `vip` can ever be given. More rules:

- Never grant a sensitive permission to `default`.
- Never make an automatic path (a purchase, a Discord role, a timer) add players to `admin` or `moderator`.
- Keep the number of groups small and documented; write the table from Step 1 into your server notes.
- Remove a member from every privileged group when staff leave, and log changes through `OnUserGroupAdded`.
- Remember that `oxide.group` and `oxide.usergroup` are console commands: anyone with RCON or console access can run them, so protect that access.
- Treat the permission data files (`oxide.users`, `oxide.groups`, or Carbon's `carbon.perms.db`) as sensitive; they contain who has what.

## Performance considerations

Group operations happen on start-up and on rare staff actions, not per frame. Checking a user's permissions walks their groups and parents, so keep parent chains short (one or two levels is plenty). Do not call `GetUserGroups` or `GetGroupPermissions` in a hot hook; each call returns a new array, so repeating it per hit or per tick produces garbage for the memory cleaner to collect. If a hook needs a role test, cache `HashSet<ulong>` membership and update it from `OnUserGroupAdded` and its removal counterpart `OnUserGroupRemoved`. For very large communities Carbon's SQLite store exists because Oxide keeps the full permission data in memory; the sources used for this course quote about 2 MB for 50,000 users.

## Practice exercises

1. **Console only.** Using the table in Step 1, write the Oxide commands that create the `vip` and `moderator` groups, grant their permissions, set the parent and add one player to `vip`.
2. **Inheritance.** If `moderator` has parent `vip`, and `vip` holds `a.use` while `moderator` holds `b.use`, which permissions does a moderator hold? Which does a VIP hold?
3. **Remove a member.** Add a `/roleremove <steamId> vip` command with the same checks, using `permission.RemoveUserGroup`.
4. **Find the hole.** A colleague writes `permission.GrantGroupPermission("default", "permissiondesk.manage", this)`. Explain what happens and fix it.
5. **Design a role.** Design a `builder` role for a creative server: name, title, rank, parent, two permissions and who may add members. Write it as a table.

## Exercise solutions

<details>
<summary>Solution 1</summary>

```text
oxide.group add vip VIP 10
oxide.group add moderator Moderator 50
oxide.grant group vip permissionbasics.use
oxide.grant group moderator permissiondesk.manage
oxide.group parent moderator vip
oxide.usergroup add 76561198000000000 vip
```
Then `oxide.show groups` and `oxide.show group vip` to confirm.

</details>


<details>
<summary>Solution 2</summary>

A moderator holds `a.use` (inherited from `vip`) and `b.use`. A VIP holds only `a.use`, because parents do not inherit from their children.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("roleremove")]
private void CmdRoleRemove(BasePlayer player, string command, string[] args)
{
    if (!CanManage(player))
    {
        return;
    }

    ulong parsedId;
    if (args == null || args.Length != 2 || args[0].Length != 17 || !ulong.TryParse(args[0], out parsedId)
        || parsedId.ToString() != args[0]
        || !string.Equals(args[1], VipGroup, StringComparison.OrdinalIgnoreCase))
    {
        player.ChatMessage("Usage: /roleremove <17-digit steamId> vip");
        return;
    }

    permission.RemoveUserGroup(args[0], VipGroup);
    player.ChatMessage($"Removed {args[0]} from {VipGroup}.");
}
```
The condition is checked left to right and stops at the first true part, so `args[0]` is only read after the length check has passed.

</details>


<details>
<summary>Solution 4</summary>

Every player is in `default`, so every player now holds `permissiondesk.manage` and can grant and revoke the desk's allow-listed permissions. Fix: remove the grant (`RevokeGroupPermission("default", "permissiondesk.manage")` or `oxide.revoke group default permissiondesk.manage`) and grant it only to a staff group.

</details>


<details>
<summary>Solution 5</summary>

Example: group `builder`, title `Builder`, rank 20, parent none (so builders do not gain VIP rights), permissions `buildcounter.unlimited` and `permissionbasics.use`, members added by the server owner from the console only. The point is that you wrote down who may add members and chose the parent on purpose.

</details>


## Knowledge check

**Question:** Which statement about the `default` group is correct?

- It contains only administrators.
- It contains every player, so a permission granted to it is granted to everyone.
- It must be created with `oxide.group add default`.
- It cannot hold permissions.

<details>
<summary>Show the answer</summary>

**Answer:** It contains every player, so a permission granted to it is granted to everyone.

The owners' guide describes `default` as the group for all players and `admin` for owners and administrators.

</details>


**Question:** `moderator` has the parent `vip`. Which is true?

- VIPs inherit moderator permissions.
- Moderators inherit VIP permissions.
- Neither inherits anything.
- Both inherit each other's permissions.

<details>
<summary>Show the answer</summary>

**Answer:** Moderators inherit VIP permissions.

A child group inherits from its parent; the reverse is not true.

</details>


**Question:** Why does `/roleadd` ignore the group name the player typed and use the constant `VipGroup`?

- To make the command faster.
- So a player cannot choose a privileged group such as admin.
- Because `AddUserGroup` only accepts constants.
- Because group names are case-sensitive.

<details>
<summary>Show the answer</summary>

**Answer:** So a player cannot choose a privileged group such as admin.

Passing player-supplied text to `AddUserGroup` would allow privilege escalation.

</details>


**Question:** Why does `OnServerInitialized` check `GroupExists` and `GroupHasPermission` before changing anything?

- The hook can only run once per server.
- The hook also runs when the plugin is reloaded on a running server, so the setup must be safe to repeat.
- Oxide forbids creating groups twice with an error.
- To avoid using the console.

<details>
<summary>Show the answer</summary>

**Answer:** The hook also runs when the plugin is reloaded on a running server, so the setup must be safe to repeat.

Idempotent set-up avoids duplicate work and avoids overwriting later administrator changes.

</details>


## Further reading

- [Oxide: permissions for server owners](https://docs.oxidemod.com/guides/owners/permissions): the group, usergroup, grant and show commands, wildcards and the default groups.
- [Oxide: permissions for developers](https://docs.oxidemod.com/guides/developers/permissions): `CreateGroup`, `GroupHasPermission`, `GrantGroupPermission` and friends.
- [Oxide.Core Permission.cs](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Libraries/Permission.cs): the source behind the signatures, including parent and rank handling.
- [Carbon permissions](https://carbonmod.gg/devs/features/permissions): Carbon's API page for groups, titles and ranks.
- [Carbon SQL permissions news post](https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/news/carbon/sql-permissions.md): why Carbon moved to SQLite and how to migrate.
- [Carbon permission API source](https://github.com/CarbonCommunity/Carbon/tree/main/src/Carbon.Components/Carbon.Common/src/Oxide/Libraries/Permissions.cs): the code behind Carbon's group and user functions.


---

← [L046 Granting and revoking permissions](Academy-L046-Granting-and-revoking-permissions) | [L048 Administrative commands](Academy-L048-Administrative-commands) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
