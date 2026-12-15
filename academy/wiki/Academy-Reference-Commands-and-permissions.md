[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Commands and permissions


**Applies to:** Oxide (verified from source and docs) and Carbon (verified for the shared attributes and permission API; Carbon-only items are marked). Confidence per row is in the tables. Source-reviewed only; nothing here was run on a server.

Lessons: [First chat command](Academy-L028-First-chat-command), [Permission registration](Academy-L045-Permission-registration), [Granting and revoking](Academy-L046-Granting-and-revoking-permissions), [Groups and roles](Academy-L047-Permission-groups-and-roles), [Administrative commands](Academy-L048-Administrative-commands), [Console commands](Academy-L049-Console-commands-and-command-contexts), [Arguments and validation](Academy-L050-Arguments-and-input-validation), [Command design](Academy-L105-Designing-commands-names-help-text-and-conflicts), [Cooldowns](Academy-L051-Cooldowns-and-rate-limiting), [Secure commands](Academy-L092-Secure-commands-and-permissions).

## Command attributes

| Attribute | Handler signature | Runs from | Framework | Confidence |
| --- | --- | --- | --- | --- |
| `[ChatCommand("name")]` | `void Cmd(BasePlayer player, string command, string[] args)` | Player chat, typed with a leading `/` | Oxide `RustPlugin`, Carbon | verified |
| `[ConsoleCommand("name")]` | `void Cmd(ConsoleSystem.Arg arg)` | F1 console, server console, RCON | Oxide `RustPlugin`, Carbon | verified |
| `[Command("name")]` | `void Cmd(IPlayer player, string command, string[] args)` | Chat and console (Covalence form) | Oxide `CovalencePlugin` | verified |
| `[Command("name")]` | `void Cmd(BasePlayer player, string command, string[] args)`; `player` is null from the server console | Chat, F1 console, server console | Carbon docs form | verified (Carbon docs) |
| `[RConCommand("name")]` | not documented here; confirm in Carbon's docs | Server console and RCON only | Carbon | verified (existence); signature unverified |
| `[Permission("perm.name")]` | stacks on a `[Command]` method | Checked before the handler runs | Oxide Covalence; Carbon | verified |
| `[ProtectedCommand]` | meant for CUI buttons; the callable name is randomised through `Community.Protect("...")` | Client console via a CUI button | Carbon only | verified (docs) |

Rules that apply to all of them:

- Command names are lowercase with underscores (Oxide plugin guidelines). The file name must equal the class name; the class declaration must be on one line.
- Chat commands are typed with the chat prefix. Oxide's default `ChatPrefix` is `/` (`oxide.config.json`); Carbon's is `Prefixes` in `carbon/config.json`, default `/`.
- Do not mix the `Command` forms: the `IPlayer` handler is the Oxide Covalence form; the `BasePlayer` handler under `[Command]` is what Carbon's docs show.

## Registering commands without attributes

| Call | Meaning | Framework | Confidence |
| --- | --- | --- | --- |
| `covalence.RegisterCommand(string command, Plugin plugin, CommandCallback callback)` | Command usable from chat and console | Oxide | verified |
| `covalence.UnregisterCommand(string command, Plugin plugin)` | Remove it | Oxide | verified |
| `AddCovalenceCommand(string command, string callback, string perm = null)` | Protected helper on `Plugin`; string[] overloads exist | Oxide | verified |
| `AddUniversalCommand(...)` | Protected helper on `Plugin` | Oxide | verified (name only) |

## Command checklist

*Fragment, not a complete file:*

```csharp
// Oxide RustPlugin. Check the permission first, then validate every argument.
[ChatCommand("reward")]
private void CmdReward(BasePlayer player, string command, string[] args)
{
    if (!permission.UserHasPermission(player.UserIDString, "mypluginname.use"))
    {
        player.ChatMessage("You do not have permission to use this command.");
        return;
    }
    if (args.Length < 1)
    {
        player.ChatMessage("Usage: /reward <amount>");
        return;
    }
}
```

> **Unverified:** Game members such as `BasePlayer.UserIDString` and `ChatMessage` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Carbon-only command attributes

| Attribute | Meaning | Confidence |
| --- | --- | --- |
| `[Permission("plugin.use")]` | Caller must hold the permission; repeatable | verified (docs) |
| `[Group("admin")]` | Caller must be in the group; repeatable | verified (docs) |
| `[AuthLevel(2)]` | Minimum auth level: 0 player, 1 moderator, 2 owner, 3 developer (docs table) | verified (docs) |
| `[Cooldown(5_000)]` | Per-player cooldown in milliseconds | verified (docs) |

These do not exist on Oxide. Whether they work on a plugin in the `Oxide.Plugins` namespace on Carbon is unverified. For code that must run on both, check permissions manually or wrap Carbon code in `#if CARBON` (Carbon defines `CARBON`; Oxide defines `OXIDE` and `OXIDEMOD`).

## Permission API (`permission` field)

Every C# plugin has a protected `permission` field. Signatures as recorded from Oxide source and docs:

| Member | Notes |
| --- | --- |
| `void RegisterPermission(string permission, Plugin owner)` | Call in `Init()`. Warns on duplicate; warns "Missing plugin name prefix" if the name does not start with the plugin name and a dot. Still registers. |
| `bool PermissionExists(string permission, Plugin owner = null)` | |
| `bool UserHasPermission(string playerId, string permission)` | Pass `player.UserIDString`. Always true for `server_console`. Case-insensitive. |
| `void GrantUserPermission(string playerId, string permission, Plugin owner)` | |
| `void RevokeUserPermission(string playerId, string permission)` | |
| `bool GroupHasPermission(string groupName, string permission)` | |
| `void GrantGroupPermission(string groupName, string permission, Plugin owner)` | |
| `void RevokeGroupPermission(string groupName, string permission)` | |
| `bool CreateGroup(string groupName, string groupTitle, int groupRank)` | |
| `bool RemoveGroup(string groupName)` | |
| `bool GroupExists(string groupName)` | |
| `void AddUserGroup(string playerId, string groupName)` | Carbon adds `bool addIfNotExisting = false` |
| `void RemoveUserGroup(string playerId, string groupName)` | |
| `bool UserHasGroup(string playerId, string groupName)` | |
| `string[] GetUserPermissions(string playerId)` | |
| `string[] GetGroupPermissions(string groupName, bool parents = false)` | |
| `string[] GetUserGroups(string playerId)` | |
| `string[] GetPermissionUsers(string permission)` | |
| `string[] GetGroups()` / `string[] GetPermissions()` | |
| `bool SetGroupParent(string groupName, string parentGroupName)` / `string GetGroupParent(string groupName)` | |
| `GetGroupTitle`, `GetGroupRank`, `GetUsersInGroup` | Names recorded; return types not confirmed. |

Confidence: verified for all rows (Oxide.Core `Permission.cs` and docs). Carbon documents `RegisterPermission`, `UserHasPermission`, `GetGroups`, `CreateGroup`, `RemoveGroup`, `GrantGroupPermission`, `RevokeGroupPermission`, `GetGroupPermissions`, `GetGroupRank`, `GetGroupTitle` and `GetGroupParent` with the same shapes.

### Naming and matching

| Rule | Detail | Confidence |
| --- | --- | --- |
| Format | `pluginname.action`, plugin name in lower case (guidelines and docs example `epicstuff.use`) | verified |
| Prefix check | Oxide logs a warning only; Carbon lowercases and does not warn. Teach the prefix as the convention. | verified |
| Case | Oxide permission sets ignore case. Carbon lowercases on registration. | verified |
| Wildcards | `*` for everything; `prefix.*` for one plugin (owner commands). Grant and revoke accept a trailing `*` and match registered permissions by prefix. | verified |
| Default groups | `default` (all players) and `admin`; Carbon adds `moderator` in its config | verified |

## Owner console commands

| Task | Oxide | Carbon |
| --- | --- | --- |
| Version | `oxide.version` | `c.version` (alias `carbon`) |
| Load / unload / reload | `oxide.load`, `oxide.unload`, `oxide.reload <Plugin>` | `c.load`, `c.unload`, `c.reload <plugin>` |
| Grant | `oxide.grant user\|group <name> <perm>` | `c.grant user\|group <name> <perm>` |
| Revoke | `oxide.revoke user\|group <name> <perm>` | `c.revoke ...` |
| Groups | `oxide.group add <group> [title] [rank]`, `remove`, `set <group> <title> [rank]`, `parent <group> <parent>` | `c.group` |
| Membership | `oxide.usergroup add\|remove <user> <group>` | `c.usergroup` |
| Inspect | `oxide.show groups`, `group <name>`, `user <name>`, `perm <permission>`, `perms` | `c.show` |
| Export | `oxide.export` | not confirmed |
| Other Carbon | none | `c.plugins`, `c.plugininfo`, `c.plugincmds`, `c.reloadconfig`, `c.migrate_perms_sql`, `c.migrate_perms_proto`, `c.cleanup` |

`o.` is a prefix shortcut on Oxide. Carbon does not recognise `o.` commands; its `Aliases` config can map them. Whether `carbon.reload` (Facepunch wiki spelling) is valid is unverified; docs and source use `c.reload`. Confidence: verified except as noted.

## Where permissions are stored

| Framework | Storage | Confidence |
| --- | --- | --- |
| Oxide | Protobuf files `oxide.users` and `oxide.groups`, saved on shutdown; back up before editing | verified |
| Carbon | Protobuf or SQLite (`<root>/servers/<identity>/carbon.perms.db`); `c.migrate_perms_sql` and `c.migrate_perms_proto` switch. Which `PermissionSerialization` value means SQL is unverified. | verified (paths, commands); unverified (value) |

## Security rules (Academy guidance)

- Check the permission in the handler of every privileged command, and again in every CUI button callback. A hidden button is not access control (inferred, see [CUI reference](Academy-Reference-CUI-elements)).
- Validate argument count, type, range and target before acting; never trust `args`.
- A permission check for `server_console` is always true. Never map an unidentified caller to that id: it would bypass every check. Refuse callers you cannot identify.

Sources: https://docs.oxidemod.com/guides/developers/attributes, https://docs.oxidemod.com/guides/developers/permissions, https://docs.oxidemod.com/guides/owners/permissions, https://docs.oxidemod.com/guides/owners/commands, https://docs.oxidemod.com/guides/developers/plugin-guidelines, https://carbonmod.gg/devs/features/commands, https://carbonmod.gg/devs/features/permissions, https://carbonmod.gg/owners/oxide-porting.


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
