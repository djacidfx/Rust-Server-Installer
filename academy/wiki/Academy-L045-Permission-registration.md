[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L045 Permission registration

| | |
| --- | --- |
| Module | 6 · Permissions and commands |
| Level | Intermediate |
| Time | About 35 minutes |
| Framework | Oxide |

**What you will learn**

- Explain what a permission is and why a plugin registers it before checking it
- Name a permission with the lower-case plugin prefix convention
- Register permissions in Init() and check them with UserHasPermission
- Describe the differences between Oxide and Carbon registration

**Before you start**

- [L028 First chat command](Academy-L028-First-chat-command)
- [L037 Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle)
- [L044 Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts)


## In plain English

A **permission** is a named right that the server can give to a player or a group of players: for example `permissionbasics.use`. A plugin decides what the right means; it might mean "may use the `/perks` command" or "may skip the build limit". Whether a particular player holds the right is stored by the server's **permission system**, a built-in service that keeps a list of who has been granted what. The permission system is the same for every plugin, so an administrator can manage all rights in one place with one set of commands.

Using a permission has two halves:

1. **Registration.** The plugin tells the permission system "this permission exists and I own it." In Oxide you do this with `permission.RegisterPermission("name", this)`. Registering has two jobs: it lets administrators see and grant the right (the console command `oxide.show perms` lists them), and it ties the name to the plugin that declared it. `this` means "the plugin that is running this line".
2. **Checking.** When a player uses a command, the plugin asks `permission.UserHasPermission(playerId, "name")`. The answer is `true` or `false`. The plugin then either carries on or refuses.

The `permission` word in your code is a **field** (a named piece of data) that every Oxide plugin receives from its base class. You never create it; you only use it. the sources used for this course record that every C# plugin gets protected fields named `covalence`, `lang`, `plugins`, `permission`, `webrequest` and `timer`.

Why bother? Because **a command that anyone can run is a command anyone can abuse**. A command that gives items, teleports a player or changes the server must be restricted. Permissions let an administrator decide who may run it without editing code. This lesson teaches registration and checking; [Granting and revoking permissions](Academy-L046-Granting-and-revoking-permissions) and [Permission groups and roles](Academy-L047-Permission-groups-and-roles) teach how the rights are handed out. The hands-on version of everything is [the permission-controlled commands project](Academy-P08-Permission-controlled-commands).

## Compatibility and framework notes

This lesson targets **Oxide-style plugins** and is also expected to run on **Carbon**, because Carbon re-implements the same `permission` API. Settled facts from the sources used for this course:

| Topic | Oxide | Carbon |
|---|---|---|
| Register | `void RegisterPermission(string permission, Plugin owner)` | `RegisterPermission(string name, BaseHookable owner)` |
| Name rule | Should start with the plugin's lower-case name and a dot; otherwise a warning "Missing plugin name prefix" is logged, but the permission is still registered | The name is lower-cased; no prefix warning |
| Repeat registration | Logged as a warning and ignored | Ignored if from the same plugin; warns if another plugin owns it |
| Check | `bool UserHasPermission(string playerId, string permission)` | same shape |
| Case | Permission names are case-insensitive | The name is lower-cased on registration |
| `server_console` | `UserHasPermission` always returns true for the id `server_console` | not recorded in the sources used for this course |
| Where to register | `Init()` (Oxide docs example) | `Init()` or `OnServerInitialized()` (Carbon docs) |

Teach the prefix convention on both frameworks: the lower-case plugin name, a dot, then the action (the docs example is `epicstuff.use`). Following it keeps names unique and avoids the Oxide warning.

> **Compatibility:** The `[Permission("name")]` **attribute** that guards a command method is a Carbon feature (and a Covalence-plugin feature on Oxide with a different handler signature). It does not exist for ordinary Oxide `RustPlugin` chat commands. This lesson shows it only in a labelled Carbon section.

> **Unverified:** Game members such as `BasePlayer.UserIDString` and `BasePlayer.ChatMessage` are standard and widely documented but come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** the sources used for this course did not record whether `[Permission]` can be used in an `Oxide.Plugins` namespace plugin loaded by Carbon; the Carbon docs examples do not say.

## Step by step

#### Step 1: Decide the permission names

List the actions you want to restrict, then give each one a name made of three parts: the **lower-case plugin name**, a dot, and a short action word. For a plugin called `PermissionBasics`: `permissionbasics.use` (may use the `/perks` command) and `permissionbasics.admin` (may use `/perksreset`).

#### Step 2: Register them in `Init()`

`Init()` is the first method Oxide calls when a plugin loads. Register every permission there, once.

#### Step 3: Check before acting

In every restricted command, call `permission.UserHasPermission(player.UserIDString, name)` first. `UserIDString` is the player's Steam ID written as text, which is the form the permission system expects. If the answer is false, tell the player and stop with `return`.

#### Step 4: Create the file and load it

Create `PermissionBasics.cs` (file name equal to the class name). On Windows (PowerShell):

```powershell
Copy-Item .\PermissionBasics.cs C:\rustserver\oxide\plugins\PermissionBasics.cs
```

On Ubuntu (bash):

```bash
cp PermissionBasics.cs /home/rust/server/oxide/plugins/PermissionBasics.cs
```

On Carbon use `carbon/plugins`. The paths are examples. Oxide compiles the file automatically; reload manually with `oxide.reload PermissionBasics` (Carbon: `c.reload PermissionBasics`).

#### Step 5: See the registered permissions

In the server console type `oxide.show perms` (Carbon has `c.show`; the exact sub-command forms were not recorded, so run `c.show` without arguments to print its syntax). You should see your two permissions listed. Then try the commands in game with and without the right.

## Complete example

**PermissionBasics.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("Permission Basics", "WildCat Studio", "1.0.0")]
    [Description("Registers two permissions and gates two chat commands behind them.")]
    public class PermissionBasics : RustPlugin
    {
        // Convention: lower-case plugin name, a dot, then the action.
        private const string UsePermission = "permissionbasics.use";
        private const string AdminPermission = "permissionbasics.admin";

        private int usesSinceLoad;

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
            permission.RegisterPermission(AdminPermission, this);
        }

        private void OnServerInitialized()
        {
            // PermissionExists(name, owner) reports whether the registration took effect.
            Puts($"{UsePermission} registered: {permission.PermissionExists(UsePermission, this)}");
            Puts($"{AdminPermission} registered: {permission.PermissionExists(AdminPermission, this)}");
        }

        [ChatCommand("perks")]
        private void CmdPerks(BasePlayer player, string command, string[] args)
        {
            if (!HasPermission(player, UsePermission))
            {
                player.ChatMessage("You do not have permission to use /perks.");
                return;
            }

            usesSinceLoad++;
            player.ChatMessage($"Perks unlocked. /perks has been used {usesSinceLoad} times since the plugin loaded.");
        }

        [ChatCommand("perksreset")]
        private void CmdPerksReset(BasePlayer player, string command, string[] args)
        {
            if (!HasPermission(player, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use /perksreset.");
                return;
            }

            usesSinceLoad = 0;
            player.ChatMessage("The counter was reset.");
            Puts($"{player.displayName} reset the perks counter.");
        }

        // One place to ask the permission system, so every command checks the same way.
        private bool HasPermission(BasePlayer player, string permissionName)
        {
            return player != null && permission.UserHasPermission(player.UserIDString, permissionName);
        }
    }
}
```

This file is source-reviewed only: it has not been compiled, executed or runtime-qualified.

### Carbon-only section: the `[Permission]` attribute

This fragment is **Carbon-only**. An **attribute** is a label in square brackets above a method. the sources used for this course record that Carbon adds `[Permission("plugin.use")]` (repeatable), `[Group("admin")]`, `[AuthLevel(2)]` and `[Cooldown(5_000)]` (milliseconds) as stackable attributes on command methods; these do not exist on Oxide. Use a Carbon-style plugin like this only on Carbon:

*Fragment, not a complete file:*

```csharp
// CARBON ONLY. Carbon-native dialect: namespace Carbon.Plugins, base type CarbonPlugin.
[ChatCommand("perks"), Permission("permissionbasics.use")]
private void CmdPerks(BasePlayer player, string command, string[] args)
{
    player.ChatMessage("Perks unlocked.");
}
```

With the attribute Carbon performs the permission check before it calls your method, so the body needs no manual test. The permission still has to be registered (with `permission.RegisterPermission` in `Init()`, as in the complete example) and granted to someone; the attribute only does the checking. For a plugin meant to run on both frameworks use the manual `UserHasPermission` check shown in the complete example, which is the form that is the same on both.

## How the code works

**Constants.** The two permission names are declared once as `const string` values. Using a constant everywhere avoids the commonest bug: registering `permissionbasics.use` but checking `permissionsbasics.use` (an extra `s`), which always fails.

**`Init()`** registers the permissions. The second argument, `this`, is the owning plugin. the sources used for this course state that Oxide ignores an empty name, logs a warning on a duplicate registration and logs "Missing plugin name prefix" when the name does not begin with the plugin's name and a dot. The names here begin with `permissionbasics.`, matching the class name in lower case.

**`OnServerInitialized()`** runs after the server has finished starting (and also runs when you reload a plugin on a running server). `permission.PermissionExists(UsePermission, this)` is listed in the sources used for this course as `bool PermissionExists(string permission, Plugin owner = null)`. The two `Puts` lines print `True` if registration succeeded, which is a handy first diagnostic.

**The chat commands.** `[ChatCommand("perks")]` registers a chat command called `/perks`, handled by a method with the exact parameter list `(BasePlayer player, string command, string[] args)`. The method begins with the permission check and ends with `return` when it fails: this pattern is called a **guard clause**, a check at the top that leaves early so the rest of the method can assume the check passed.

**`HasPermission`.** A small helper that returns true only if the player is not null and the permission system says yes. Putting the question in one method means a later change (say, adding an administrator override) happens in one place.

**The counter** `usesSinceLoad` lives in the plugin's memory and resets whenever the plugin reloads. It exists only to make the commands visibly do something.

## Expected behavior

If the plugin loads, the console should print two lines saying each permission is registered (`True`). Typing `oxide.show perms` should list `permissionbasics.use` and `permissionbasics.admin`. A player who has not been granted either right who types `/perks` should see "You do not have permission to use /perks." After you grant `permissionbasics.use` (next lesson) the same player should see "Perks unlocked..." and the number should increase on each use. `/perksreset` should answer with the permission message until `permissionbasics.admin` is granted.

If the permission names are mistyped, you should expect a console warning "Missing plugin name prefix" on Oxide; the permission is still registered, but the warning tells you the name breaks the convention.

## Common mistakes

- **Checking without registering.** If you never call `RegisterPermission`, the right does not appear in the listings and administrators cannot easily grant it. Register every permission you check.
- **Registering in the wrong place.** Register in `Init()`. Config and language data load later; permissions do not need them.
- **Wrong or missing prefix.** `use` alone or `Perks.Use` produces a warning on Oxide. Use `permissionbasics.use`.
- **Typos between registration and check.** Use constants.
- **Using the display name instead of the Steam ID.** `UserHasPermission` takes the player id as text (`player.UserIDString`), not the nickname.
- **Forgetting to return after refusing.** If the guard clause does not `return`, the rest of the command still runs.
- **Assuming the attribute form works on Oxide.** `[Permission]` on a `[ChatCommand]` method is Carbon-only; on Oxide the attribute either fails to compile or is ignored (the sources used for this course infer this and did not test it), so the command would be unprotected. Always keep the manual check if the plugin might run on Oxide.
- **Splitting the class declaration over lines or naming the file differently.** The loader needs `PermissionBasics.cs` and the one-line declaration.

## Troubleshooting

- **Console says "Missing plugin name prefix".** The permission name does not start with the lower-case plugin name and a dot. Rename it.
- **Console warns about a duplicate registration.** You registered the same name twice, or another plugin uses it. Register each name once.
- **`oxide.show perms` does not list the permission.** The plugin failed to load or `Init()` threw an error. Read the earlier console lines for a compile or runtime error.
- **Everyone is refused, even the administrator.** Nobody has been granted the permission yet. Do not assume that being a server owner or administrator automatically holds a plugin's permissions (the sources used for this course do not say so); grant them explicitly. (The exception recorded in the sources used for this course is the special id `server_console`, which always passes, so commands typed in the server console are never blocked by a check.)
- **On Carbon, a check with capital letters fails.** Carbon lower-cases names; write permissions in lower case.
- **Edited file is ignored.** Make sure you saved it in the correct plugin folder (`oxide/plugins` or `carbon/plugins`), not a copy elsewhere.

## Security considerations

**Naive version.** Hiding a command is not protecting it. This version has no permission check and relies on players not knowing the command:

*Fragment, not a complete file:*

```csharp
// NAIVE: anyone who types /perksreset can reset the counter.
[ChatCommand("perksreset")]
private void CmdPerksReset(BasePlayer player, string command, string[] args)
{
    usesSinceLoad = 0;
}
```

It is unsafe because chat commands are not secret: a player can type any command name, and commands appear in guides, other servers and guesses. A restricted action with no check is open to every player. The same mistake appears in interface buttons: a button you hide is still a console command the client can send, so the handler must check the permission again (the Academy's rule; see the later interface lessons).

**Safer version.** The complete example checks `UserHasPermission` at the top of each restricted command and returns. Also: never make "is the player an administrator?" the only check if a finer permission is possible; give each dangerous capability its own permission so an administrator can grant a narrow right. Never use a player-supplied name as a permission to check: if a command takes a permission name from `args` and registers or grants it, a player could probe or escalate. Log administrator actions with `Puts`, as the reset command does, so there is a record.

## Performance considerations

`UserHasPermission` is called per command use, which is rare compared with game ticks, so the cost is negligible. Do not call it inside hot hooks such as `OnPlayerInput`, `OnEntityTakeDamage` or `OnItemAddedToContainer` per event: if you need a permission-based exemption there, cache the answer, for example in a `HashSet<ulong>` of exempt players built when the player connects and updated when permissions change (the permission hooks `OnUserPermissionGranted` and `OnUserPermissionRevoked` exist for that). Register permissions once in `Init()` rather than on every command. Avoid string building in the check path; use constants.

## Practice exercises

1. **Read the diagnostics.** Load the plugin and write down the two lines printed by `OnServerInitialized`. What would a `False` mean?
2. **Add a permission.** Add `permissionbasics.vip` and a command `/vip` that replies "Welcome, VIP." to holders and the refusal message otherwise.
3. **Provoke the warning.** Change one permission to `perks.use`, reload, and note the console message. Then fix it.
4. **Guard against null.** Explain why `HasPermission` tests `player != null` first.
5. **Carbon variant.** Write the Carbon-only fragment for `/perksreset` that requires `permissionbasics.admin`. State clearly that it is Carbon-only.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Two lines like "permissionbasics.use registered: True". `False` means the permission system does not have that name registered for this plugin: registration did not run (an error in `Init()`), the name was empty or the owner differs.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
private const string VipPermission = "permissionbasics.vip";

// In Init():
permission.RegisterPermission(VipPermission, this);

[ChatCommand("vip")]
private void CmdVip(BasePlayer player, string command, string[] args)
{
    if (!HasPermission(player, VipPermission))
    {
        player.ChatMessage("You do not have permission to use /vip.");
        return;
    }

    player.ChatMessage("Welcome, VIP.");
}
```

</details>


<details>
<summary>Solution 3</summary>

On Oxide the console should print a warning "Missing plugin name prefix" for `perks.use`, because the plugin's lower-case name is `permissionbasics`. The permission is still registered. Fix it by renaming to `permissionbasics.use` everywhere.

</details>


<details>
<summary>Solution 4</summary>

Most calls pass a real player, but a method that is also called from timers or other plugins may receive `null`. Reading `player.UserIDString` on null throws an exception. Testing `player != null` first (with `&&`, which stops evaluating when the left side is false) makes the helper safe.

</details>


<details>
<summary>Solution 5</summary>

*Fragment, not a complete file:*

```csharp
// CARBON ONLY. Not valid on an Oxide RustPlugin.
[ChatCommand("perksreset"), Permission("permissionbasics.admin")]
private void CmdPerksReset(BasePlayer player, string command, string[] args)
{
    usesSinceLoad = 0;
}
```
Carbon checks the right before calling the method.

</details>


## Knowledge check

**Question:** Where should a plugin register its permissions?

- Inside each chat command, every time it runs.
- Once, in `Init()`.
- Only in the server console.
- In the configuration file.

<details>
<summary>Show the answer</summary>

**Answer:** Once, in `Init()`.

The Oxide docs example registers in `Init()`. Registering once keeps names consistent and avoids duplicate warnings.

</details>


**Question:** Which permission name follows the convention for a plugin class `PermissionBasics`?

- `use`
- `PermissionBasics.Use`
- `permissionbasics.use`
- `permissionbasics_use`

<details>
<summary>Show the answer</summary>

**Answer:** `permissionbasics.use`

The convention is the lower-case plugin name, a dot, then the action. Oxide warns when the prefix is missing.

</details>


**Question:** What does `permission.UserHasPermission(player.UserIDString, "x.y")` return?

- The player's name.
- `true` if the player holds the right (directly or through a group), otherwise `false`.
- A list of the player's rights.
- `null` when the permission is unregistered.

<details>
<summary>Show the answer</summary>

**Answer:** `true` if the player holds the right (directly or through a group), otherwise `false`.

It is declared as returning `bool`. Rights can come from groups too, which the next lessons cover.

</details>


**Question:** Which statement about `[Permission("x.y")]` on a chat command is correct?

- It is available on every Oxide plugin.
- It replaces the need to register the permission.
- It is a Carbon feature, so a plugin that must also run on Oxide should check manually.
- It grants the permission to everyone.

<details>
<summary>Show the answer</summary>

**Answer:** It is a Carbon feature, so a plugin that must also run on Oxide should check manually.

The attribute is documented for Carbon (and for Covalence plugins with another handler signature). Oxide `RustPlugin` chat commands need the manual check.

</details>


## Further reading

- [Oxide: permissions for developers](https://docs.oxidemod.com/guides/developers/permissions): the official page on registering and checking permissions, including the `epicstuff.use` example.
- [Oxide: permissions for server owners](https://docs.oxidemod.com/guides/owners/permissions): the console commands that grant and show permissions.
- [Oxide.Core Permission.cs](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Libraries/Permission.cs): the source that logs the "Missing plugin name prefix" warning.
- [Carbon permissions](https://carbonmod.gg/devs/features/permissions): Carbon's own page on its permission API and registration advice.
- [Carbon commands](https://carbonmod.gg/devs/features/commands): the Carbon-only `[Permission]`, `[Group]`, `[AuthLevel]` and `[Cooldown]` attributes.


---

← [L044 Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts) | [L046 Granting and revoking permissions](Academy-L046-Granting-and-revoking-permissions) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
