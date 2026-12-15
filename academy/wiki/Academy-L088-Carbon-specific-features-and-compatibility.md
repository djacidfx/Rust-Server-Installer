[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L088 Carbon-specific features and compatibility

| | |
| --- | --- |
| Module | 10 · Advanced development |
| Level | Advanced |
| Time | About 50 minutes |
| Framework | Carbon |

**What you will learn**

- Write the Carbon-native skeleton with CarbonPlugin and the Carbon.Plugins namespace
- Use the Carbon command attributes Permission, Cooldown, Group and AuthLevel
- List the main differences between Oxide and Carbon for administrators and developers
- Use #if CARBON so one file can serve both frameworks, and say what cannot be ported
- State what is unresolved about Carbon's GPL-3.0 licence and plugins

**Before you start**

- [L004 Understanding Carbon](Academy-L004-Understanding-Carbon)
- [L028 First chat command](Academy-L028-First-chat-command)
- [L045 Permission registration](Academy-L045-Permission-registration)
- [L051 Cooldowns and rate limiting](Academy-L051-Cooldowns-and-rate-limiting)


## In plain English

Carbon is a **mod loader** for Rust: a program that patches the game server while it starts so that plugins written in C# can react to game events. Oxide does the same job. Carbon describes itself as a "drop-in replacement" for Oxide and as compatible with Oxide, and it adds extras: permissions that can be kept in an SQLite database, an in-game admin interface, a built-in profiler and self-updating. If you read [Understanding Carbon](Academy-L004-Understanding-Carbon) you met the idea; this lesson goes deeper for people who write plugins.

The most important facts are these:

1. **Oxide and Carbon cannot coexist on one server.** Oxide ships pre-patched copies of the game's own program files. Carbon patches them in memory instead. If you install Carbon over Oxide, the game files must first be restored to the unmodified originals (the Carbon docs use a SteamCMD `app_update 258550 ... validate` for this) and Oxide's update tooling turned off. This choice is made by the server owner, not by a plugin.
2. **Most Oxide-style plugins are expected to run on Carbon.** Carbon contains its own copies of the Oxide programming interfaces (`permission`, `lang`, `timer`, `webrequest`, `Interface.Oxide.DataFileSystem`, the `Cui*` interface classes) under the Oxide names, so the same source file can usually be used. Carbon's authors say "most" plugins work, and one of their pages puts it as "over 95%"; no method for that figure is given, so treat it as a marketing claim, not a measurement.
3. **Carbon adds things that Oxide does not have.** A Carbon-native plugin can use extra command attributes, a UI builder, plugin packages in `.cszip` form, extensions, a secrets vault and more. Those plugins only work on Carbon.

An **attribute** is a label in square brackets above a class or method that tells the loader something about it, such as `[ChatCommand("hello")]`. Carbon adds attributes that check permissions or cooldowns for you before your command method runs.

This lesson shows the Carbon-native skeleton, a table of differences, what is known and not known about compatibility, and the licence question you should be aware of.

## Compatibility and framework notes

This lesson targets **Carbon**, with notes on what differs from Oxide. The complete example is Carbon-only and **does not load on Oxide**.

What is the same: plugins are C# source files compiled by the server at runtime; hooks are methods named after game events; both derive their plugin base class from the Oxide-style `RustPlugin` (Carbon's `CarbonPlugin` is declared as `public class CarbonPlugin : RustPlugin`); `[Info]` and `[Description]` attributes work the same; the `permission`, `lang`, `timer` and `webrequest` objects exist with the same shapes.

What differs, collected from the Carbon docs and source (the Carbon documentation has no single "differences" page, so this table is the Academy's synthesis):

| Topic | Oxide | Carbon |
| --- | --- | --- |
| Admin command prefix | `o.` / `oxide.` (for example `oxide.reload`) | `c.` (for example `c.reload`); `o.` commands are not recognised, but the `Aliases` setting can map names |
| Config folder | `oxide/config` | `carbon/configs` (note the `s`) |
| Other folders | `oxide/plugins`, `oxide/data`, `oxide/lang` | `carbon/plugins`, `carbon/data`, `carbon/lang` (the `lang` and `logs` folder names are inferred from the source) |
| Namespace in examples | `Oxide.Plugins` | `Oxide.Plugins` (portable) or `Carbon.Plugins` (Carbon-only) |
| Base class | `RustPlugin` | `RustPlugin` or `CarbonPlugin` |
| Permission checking on commands | Manual: `permission.UserHasPermission` in the method | Also the attributes `[Permission]`, `[Group]`, `[AuthLevel]` |
| Cooldowns | Manual | `[Cooldown(milliseconds)]` attribute |
| Permission storage | Protobuf data files (`oxide.users`, `oxide.groups`) | Protobuf or SQLite (`carbon.perms.db`); tools reading `oxide.users.data` will not work on SQLite |
| Permission-name prefix | Warning logged when the plugin-name prefix is missing | Names lowercased, no prefix warning |
| Hook application | All hooks injected into the game files | Hooks applied dynamically, only when a plugin uses them; some are Carbon-only "community" variants |
| Updates | Manual releases | Can self-update and fetch hook updates at boot |
| UI | `Oxide.Game.Rust.Cui` | Same classes plus `Carbon.Components.CUI` builder and `LUI` |
| Packaging | Single `.cs` file | Single `.cs`, or `.cszip` with several files |
| Extra loaded code | Extensions in the game's `Managed` folder | Extensions in `carbon/extensions`, plus built-in modules |

> **Compatibility:** Carbon's docs list the web request helper `EnqueueAsync` as available only to `CarbonPlugin`, and the command attributes above as Carbon features. Code using them does not compile on Oxide. Code meant for both frameworks can wrap those parts in `#if CARBON`.

> **Unverified:** Whether `[Permission]`, `[Group]`, `[AuthLevel]` and `[Cooldown]` work in a plugin that uses the `Oxide.Plugins` namespace on Carbon was not confirmed. Both base classes derive from `RustPlugin`, which suggests yes, but the docs examples all use `CarbonPlugin`.

> **Unverified:** Carbon's docs show first-plugin examples without `using` lines, which suggests Carbon adds some usings automatically; the exact list was not read. The example below follows the docs and uses none. If your IDE or compiler complains, add the usings your project needs.

> **Unverified:** Game members such as `BasePlayer` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** The generated Carbon hook list (`carbonmod.gg/references/hooks/`) and command reference cannot be read as plain text, so no Carbon-only hook signature is taught here. Check the live pages before using any hook that is not an ordinary Oxide hook. Whether a hook behaves identically on both frameworks is not documented in one place.

## Step by step

This is a Carbon-only exercise, so you need a Carbon server (see [Understanding Carbon](Academy-L004-Understanding-Carbon) and the Carbon documentation).

#### Step 1: Confirm the framework

Type `c.version` in the server console. On a Carbon server it should print a Carbon version. If the command is unknown you are probably on Oxide: stop; this example will not work there.

#### Step 2: Create the file

The class name is `CarbonDemo`, so the file must be `CarbonDemo.cs` in `carbon/plugins`.

Windows (PowerShell):

```powershell
Set-Location "C:\rustserver\carbon\plugins"
notepad CarbonDemo.cs
```

Ubuntu (bash):

```bash
cd ~/rustserver/carbon/plugins
nano CarbonDemo.cs
```

Paste the complete example and save. With `ScriptWatchers` enabled (the default) Carbon notices the change and compiles the file. If you turned watchers off, run `c.reload CarbonDemo`.

#### Step 3: Grant the permission

Run `c.grant` with no arguments to see its syntax (the Carbon source prints help for it). The command is expected to follow the same shape as Oxide's: `c.grant user <name or id> carbondemo.use`.

#### Step 4: Try the command

In game type `/carbonhello`. Type it again at once to see the cooldown.

#### Step 5: Make it portable (optional)

Read the fragment after the example. It shows how `#if CARBON` lets one file keep the Carbon-only attribute and still compile on Oxide.

## Complete example

Framework: **Carbon only** (`namespace Carbon.Plugins`, `CarbonPlugin`). Source-reviewed only: not compiled, not executed, not runtime-qualified.

**CarbonDemo.cs** (complete file)

```csharp
namespace Carbon.Plugins
{
    [Info("CarbonDemo", "WildCat Studio", "1.0.0")]
    [Description("Shows the Carbon command attributes: permission and cooldown.")]
    public class CarbonDemo : CarbonPlugin
    {
        private const string UsePermission = "carbondemo.use";

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        private void OnServerInitialized()
        {
            Puts("CarbonDemo loaded.");
        }

        [ChatCommand("carbonhello"), Permission(UsePermission), Cooldown(10_000)]
        private void CmdCarbonHello(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("Hello " + player.displayName + ". This command is only available on Carbon.");
        }
    }
}
```

The same file, with the Carbon-only pieces fenced for a plugin that must also compile on Oxide:

*Fragment, not a complete file:*

```csharp
namespace Oxide.Plugins
{
    [Info("PortableDemo", "WildCat Studio", "1.0.0")]
    public class PortableDemo : RustPlugin
    {
        private const string UsePermission = "portabledemo.use";

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

#if CARBON
        [ChatCommand("hello"), Permission(UsePermission), Cooldown(10_000)]
        private void CmdHello(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("Hello from Carbon.");
        }
#else
        [ChatCommand("hello")]
        private void CmdHello(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }
            player.ChatMessage("Hello from Oxide.");
        }
#endif
    }
}
```

Compile-time symbols such as `CARBON` and `RUST` are supplied by Carbon to its compiler. Carbon documents `CARBON`, `RUST`, `OXIDE_PUBLICIZED`, `WIN` or `UNIX`, and branch and protocol symbols that change with Rust versions.

Two other Carbon features appear only as short fragments because their details are only partly verified. A `.cszip` is a zip file of several `.cs` files that share a namespace and one `partial class`. The main file has the `[Info]` attribute and the base type; the other files declare `public partial class MyPlugin` in the same namespace. A fragment of the second file:

*Fragment, not a complete file:*

```csharp
namespace Carbon.Plugins
{
    public partial class MyPlugin
    {
        private void HelperFromAnotherFile()
        {
        }
    }
}
```

For secrets in configuration, Carbon's Vault resolves configuration values written as `{factory:id}` (for example `{global:pwd}`) when the property is marked with `[JsonConverter(typeof(Vault.Protected))]`. The docs say to wrap this in `#if CARBON` for Oxide compatibility.

*Fragment, not a complete file:*

```csharp
#if CARBON
[JsonProperty("ApiKey")]
[JsonConverter(typeof(Vault.Protected))]
public string ApiKey = "{global:apikey}";
#else
[JsonProperty("ApiKey")]
public string ApiKey = "";
#endif
```

> **Unverified:** The namespace of `Vault.Protected` and the way entries are stored (commands `c.vault`, `c.vault_add`, `c.vault_remove` appear in the docs) were not read in source. Read Carbon's Vault page before using it. The fragment above only mirrors the docs' description.

## How the code works

**Namespace and base class.** `namespace Carbon.Plugins` plus `public class CarbonDemo : CarbonPlugin` is the Carbon-native form. The docs call `CarbonPlugin` an extension of the normal plugin: in the source it derives from `RustPlugin` and adds a `CuiHandler`, a `CreateCUI()` method returning a UI builder and a helper that powers the `[Cooldown]` attribute. If your plugin has to run on Oxide, use `namespace Oxide.Plugins` and `RustPlugin` instead, as Carbon's beginner tutorial also says.

**Info and Description.** They work exactly as on Oxide: title, author, version, optional description. The file name must still equal the class name.

**Init and permission.** `permission.RegisterPermission` is registered in `Init`, as the Carbon permission docs advise (`Init()` or `OnServerInitialized()`). Carbon lowercases names and does not warn about a missing prefix, but the Academy still names permissions `pluginname.action` so that the plugin works the same on Oxide.

**The attribute stack.** `[ChatCommand("carbonhello"), Permission(UsePermission), Cooldown(10_000)]` places three attributes in one pair of brackets. `ChatCommand` registers the command. `Permission` makes Carbon refuse players without the permission before your method runs. `Cooldown(10_000)` gives each player ten seconds (the value is in **milliseconds**; `10_000` is C# for 10000) between uses. Two further attributes exist: `[Group("admin")]` and `[AuthLevel(2)]`; the docs table lists auth levels 0 player, 1 moderator, 2 owner, 3 developer.

**The command body.** It only sends a chat message. Because attributes already did the permission check, the body has no `if`. That is shorter, but remember it is only true on Carbon; the portable fragment shows the manual check Oxide needs.

**Portable fragment.** `#if CARBON ... #else ... #endif` makes the compiler keep one version of the method. On Carbon the attributes do the work; on Oxide the manual check does.

## Expected behavior

If the file compiles on a Carbon server, the console should print `CarbonDemo loaded.` after the server finishes starting. A player who has the permission `carbondemo.use` should receive the hello message when typing `/carbonhello`; a second use within ten seconds should be refused by the cooldown. A player without the permission should be refused by Carbon before the method runs, and the exact refusal text is chosen by Carbon (the source review did not record it). On an Oxide server the file should fail to compile because `CarbonPlugin` and the `Carbon.Plugins` namespace do not exist there.

## Common mistakes

- **Installing Carbon on top of Oxide.** They cannot coexist. Restore the game files first, remove Oxide, then install Carbon.
- **Using `oxide.reload` on Carbon.** `o.` and `oxide.` commands are not recognised. Use `c.reload`.
- **Looking in `carbon/config`.** Carbon's folder is `carbon/configs`.
- **Expecting Carbon-only attributes on Oxide.** `[Permission]`, `[Cooldown]` and the rest do not compile on Oxide.
- **Reading cooldowns as seconds.** `Cooldown(10)` is ten milliseconds, which is no cooldown.
- **Relying on the 95% figure.** A plugin that patches the game with unusual methods, reads Oxide's permission data files directly or depends on a precompiled Oxide-only extension may fail.
- **Assuming a hook behaves identically.** Carbon applies hooks dynamically and has its own variants of some. Test each hook you rely on on both frameworks.
- **Treating the Facepunch wiki page as a specification.** It is a marketing summary, and it writes `carbon.reload` where the docs say `c.reload`.
- **Class on two lines or wrong file name.** The same loader rules apply.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| "unknown command" for `c.reload` | You are on Oxide, or the server is not fully started | Run `c.version`; on Oxide use `oxide.reload` and a different example |
| Compile error: type `CarbonPlugin` not found | Running on Oxide, or wrong namespace | Use Carbon, or switch the file to `Oxide.Plugins` and `RustPlugin` |
| Compile error about missing `BasePlayer` or `Info` | Implicit usings differ from your assumption | Add the usings your IDE suggests; the exact Carbon list is unverified |
| Plugin does not recompile after saving | `ScriptWatchers` disabled in `carbon/config.json` | Run `c.reload CarbonDemo` |
| Oxide plugin from a site fails on Carbon | Uses `o.` commands, reads `oxide.users.data`, needs an Oxide extension | Read its code; check `carbon/extensions` and Carbon's compatibility conversion for extension files |
| Permission data tool cannot read users | Permissions stored in SQLite | Use `c.migrate_perms_proto` only if you need protobuf; see the Carbon news post |
| Hook never fires on Carbon | Hook missing or different in Carbon | Check the live Carbon hooks reference |
| Behaviour changed after a restart | Carbon self-updated or fetched hook updates | Look at the `SelfUpdating` settings and read [Maintaining compatibility after Rust updates](Academy-L100-Maintaining-compatibility-after-Rust-updates) |

## Security considerations

#### Attributes are not the whole story

The naive version trusts the convenience:

*Fragment, not a complete file:*

```csharp
// RISKY: a UI button command with no checks, relying on the button being hidden.
[ConsoleCommand("carbondemo.givebonus")]
private void CmdGiveBonus(ConsoleSystem.Arg arg)
{
    // gives a reward to whoever sends the command
}
```

Hiding a button is not access control. A button's command is an ordinary console command, so a client can send the same text without clicking anything. Every callback, however it was reached, must find out who sent it, check the permission again, validate the arguments and check the state (has the reward already been claimed?). On Carbon you can stack `[Permission("carbondemo.use")]` on the method, which is the safer shape, and Carbon's `[ProtectedCommand]` (a randomised client-callable name meant for UI buttons) adds obscurity. Obscurity is not a substitute for checks. This "re-check inside the callback" rule is the Academy's own rule, inferred from how the commands work.

Cooldowns also protect your server from spam but are not security by themselves: a cooldown stops a player repeating a command quickly, not claiming a one-time reward twice across reconnects.

#### Secrets

Use the Vault, or at least a configuration file kept off public sites, for keys and passwords, and never publish a configuration with real values. Carbon's own Bridge feature (a connection between servers) stays off unless a password is supplied with `-bridge.password`; choose a long unique value and do not share it. Carbon's `DeveloperMode` writes publicised game assemblies to disk; keep it off on production servers (the default is false).

#### Privacy and auto-updates

Carbon's configuration has `Analytics.Enabled`, on by default; the docs describe it as anonymous. Server owners who care about data flows should read the setting and decide. Self-updating and remote hook updates mean Carbon can change behaviour between boots, so keep backups and test after updates.

#### Licence caution

Carbon's repository is under the GNU General Public License v3.0 (GPL-3.0). Whether that licence reaches plugins that compile against Carbon's own libraries is **unresolved** in the sources used for this course: no lawyer has been asked and Carbon Community has not been found to say. Oxide.Rust, Oxide.Core and Oxide.CSharp are MIT licensed; Oxide.Compiler is MPL-2.0. For your own plugins choose a permissive licence such as MIT or Apache 2.0 and get legal advice before selling anything. Carbon's documentation repository is MIT. This lesson is not legal advice; read the licences yourself and see [Licensing and intellectual property](Academy-L097-Licensing-and-intellectual-property).

## Performance considerations

- Carbon applies hooks dynamically, so a hook you do not implement costs nothing. Implement only the hooks you need; per-tick and per-hit hooks are still expensive when you do implement them.
- The `Processors` setting controls how fast Carbon processes scripts (defaults 0.2 and 0.5 are in the docs); a huge plugin folder lengthens loading, not gameplay.
- Carbon's built-in profiler exists to find slow plugins; no equivalent was found for Oxide in the sources reviewed. Use it before guessing.
- `[Cooldown]` stores a time per player and command; it is cheap, but do not combine it with per-tick work.
- `.cszip` packages compile several files together; large packages lengthen reload time.
- Timers: Carbon tracks timers per plugin, but whether it destroys them on unload was not confirmed. Destroy the timers you create in `Unload`, as on Oxide.
- Pooled builders such as `CUI` implement `IDisposable`; release them (a `using` block) instead of keeping them in fields.

## Practice exercises

1. **Identify the framework.** For each of these, say whether it is Oxide-only, Carbon-only or both: `[Cooldown(5000)]`, `permission.RegisterPermission`, `oxide.grant`, `namespace Carbon.Plugins`, `c.reload`, `EnqueueAsync`.
2. **Convert the folder paths.** Rewrite `oxide/config/MyPlugin.json` and `oxide/data/MyPlugin.json` for Carbon.
3. **Add an authority check.** Take `CarbonDemo` and add a second command `/carbonadmin` that requires `[AuthLevel(2)]` and the permission `carbondemo.admin`. State which attribute stops which kind of caller.
4. **Make it portable.** Rewrite `CarbonDemo` so that it compiles on both frameworks using `#if CARBON` and a manual permission check on Oxide. Which parts stay unverified?
5. **Write a compatibility note.** For a plugin you intend to publish, write a short note (five lines) for its page covering supported frameworks, the Carbon-only features it uses, the permissions, the licence and what you did not test.

## Exercise solutions

<details>
<summary>Solution 1</summary>

`[Cooldown(5000)]`: Carbon-only. `permission.RegisterPermission`: both. `oxide.grant`: Oxide only (Carbon uses `c.grant`). `namespace Carbon.Plugins`: Carbon only. `c.reload`: Carbon only. `EnqueueAsync`: Carbon only (for `CarbonPlugin`).

</details>


<details>
<summary>Solution 2</summary>

`carbon/configs/MyPlugin.json` and `carbon/data/MyPlugin.json`. The config folder gains an `s`; the data folder keeps its name.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("carbonadmin"), Permission("carbondemo.admin"), AuthLevel(2)]
private void CmdCarbonAdmin(BasePlayer player, string command, string[] args)
{
    player.ChatMessage("Admin command accepted.");
}
```

Register `carbondemo.admin` in `Init`. `[Permission]` rejects players who lack the permission; `[AuthLevel(2)]` rejects callers whose server authority level is below 2 (owner on the docs table). The two checks are different, so stacking them means both must pass. Whether stacked attributes combine with "and" semantics is how the docs describe them; confirm on your server.

</details>


<details>
<summary>Solution 4</summary>

Use the portable fragment in this lesson: `namespace Oxide.Plugins`, `RustPlugin`, `#if CARBON` with the attributes, `#else` with `permission.UserHasPermission` and an early return. Unverified: that the attributes work with `Oxide.Plugins` plugins on Carbon, and that Carbon supplies all needed usings.

</details>


<details>
<summary>Solution 5</summary>

A good note says: runs on Oxide and Carbon (or only one); lists the exact framework versions you read source for; names the Carbon-only attributes; lists permissions and default grants; states the licence; says the plugin is source-reviewed only and which hooks were not checked on both frameworks.

</details>


## Knowledge check

**Question:** Can Oxide and Carbon be installed on the same server at the same time?

- Yes, if they use different plugin folders
- Yes, as long as Carbon loads first
- No; Oxide ships pre-patched game files and Carbon patches them in memory, so one must be removed before installing the other
- Only on Windows

<details>
<summary>Show the answer</summary>

**Answer:** No; Oxide ships pre-patched game files and Carbon patches them in memory, so one must be removed before installing the other

The Carbon documentation states that they cannot coexist and that the game files must be restored to vanilla before installing Carbon.

</details>


**Question:** What does `[Cooldown(10_000)]` mean in a Carbon command?

- Ten seconds for the whole server
- Ten seconds per player (the value is in milliseconds)
- Ten minutes
- Ten uses per day

<details>
<summary>Show the answer</summary>

**Answer:** Ten seconds per player (the value is in milliseconds)

The Carbon docs give the cooldown in milliseconds, per player.

</details>


**Question:** What is the config folder name on Carbon?

- `carbon/config`
- `carbon/configs`
- `oxide/config`
- `carbon/settings`

<details>
<summary>Show the answer</summary>

**Answer:** `carbon/configs`

Carbon calls it `configs`; Oxide's name is `config`. This is one of the commonest porting slips.

</details>


**Question:** What do the Carbon docs say about the claim that Carbon runs "over 95%" of Oxide plugins?

- It has been proven by tests
- It is the authors' own claim and no method is given, so it is unverified
- It is guaranteed for all plugins
- It applies only to Carbon-native plugins

<details>
<summary>Show the answer</summary>

**Answer:** It is the authors' own claim and no method is given, so it is unverified

The figure comes from the Carbon documentation. No official incompatibility list was found.

</details>


**Question:** Is it settled whether GPL-3.0 applies to plugins loaded by Carbon?

- Yes, all plugins must be GPL
- Yes, plugins are never affected
- No, it is an open question that needs legal advice
- Only commercial plugins are affected

<details>
<summary>Show the answer</summary>

**Answer:** No, it is an open question that needs legal advice

Carbon's code is GPL-3.0; the effect on plugins that reference its libraries has not been decided by any source reviewed.

</details>


## Further reading

- [Carbon: creating your first plugin](https://carbonmod.gg/devs/creating-your-first-plugin): the Oxide-compatible and Carbon-native skeletons.
- [Carbon commands](https://carbonmod.gg/devs/features/commands): chat, console, RCON and universal commands, plus the Permission, Group, AuthLevel and Cooldown attributes.
- [Carbon porting from Oxide](https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/owners/oxide-porting.md): why they cannot coexist, folder migration and `o.` versus `c.`.
- [Carbon conditional compilation](https://carbonmod.gg/devs/features/conditionals): the `CARBON` symbol and friends.
- [Carbon configuration](https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/owners/configuring-carbon.md): `config.json` keys such as `DeveloperMode`, `Watchers` and analytics.
- [Carbon repository licence](https://github.com/CarbonCommunity/Carbon/blob/main/LICENSE): the GPL-3.0 text.


---

← [L087 Database integration](Academy-L087-Database-integration) | [L089 Compiler errors](Academy-L089-Compiler-errors) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
