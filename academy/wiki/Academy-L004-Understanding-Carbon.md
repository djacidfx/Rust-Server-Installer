[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L004 Understanding Carbon

| | |
| --- | --- |
| Module | 1 · Introduction to Rust modding |
| Level | Beginner |
| Time | About 25 minutes |
| Framework | Carbon |

**What you will learn**

- Describe what Carbon is and how it relates to Oxide
- State Carbon's licence and what can and cannot be said about its effect on plugins
- Separate Carbon's compatibility claims from what is documented, and list the known areas of difference
- Explain why Oxide and Carbon cannot be installed on the same server
- Recognise a Carbon-native plugin header and the Carbon-only features it can use

**Before you start**

- [L001 What is a Rust server plugin?](Academy-L001-What-is-a-Rust-server-plugin)
- [L002 Vanilla versus modded servers](Academy-L002-Vanilla-versus-modded-servers)
- [L003 Understanding Oxide and uMod terminology](Academy-L003-Understanding-Oxide-and-uMod-terminology)


## In plain English

**Carbon** is the second modding framework for Rust servers, and the other one you will meet in this course. Like Oxide, it is a program installed next to the game server that loads plugins. Its own project description calls it a self-updating, lightweight mod loader for Rust, built on C# and on a library called **Harmony**. It also calls Carbon a "drop-in replacement" for Oxide and "fully compatible with Oxide".

Take those words slowly, because each of them is a claim, and this lesson is about telling the claims apart from what is documented.

- **Harmony** is a code library that can change a program's methods while it runs, without editing its files. Carbon uses that to "patch" the game so that hooks fire. A **patch** is a small change applied on top of existing code.
- **Self-updating** means Carbon can fetch new versions of itself, and new hook definitions, when the server starts. A server owner does not have to do a manual download after every Rust update, in the way an Oxide owner does.
- **Drop-in replacement** means that an owner can swap one framework for the other and keep their plugins. It is Carbon's goal; the documentation also lists exceptions.

Carbon also adds things Oxide does not have: an in-game admin interface, a built-in profiler (a tool that measures how long code takes), permission data kept in a small database file (SQLite) instead of Oxide's single data file, and extra plugin features such as the `[Cooldown]` attribute.

### Where Carbon fits in this course

The course teaches **Oxide-style plugins** first, because Carbon runs those too. [L003](Academy-L003-Understanding-Oxide-and-uMod-terminology) showed the header every Oxide-style plugin uses. In Carbon you can write that header unchanged, or you can use Carbon's own dialect:

| | Oxide-style plugin (runs on Oxide, and on Carbon) | Carbon-native plugin (Carbon only) |
| --- | --- | --- |
| Namespace | `Oxide.Plugins` | `Carbon.Plugins` |
| Base class | `RustPlugin` | `CarbonPlugin` |
| Extra abilities | None beyond Oxide's | `[Permission]`, `[Group]`, `[AuthLevel]`, `[Cooldown]` on commands, `CreateCUI()`, `.cszip` packaging |

In Carbon's source, `CarbonPlugin` is a class that extends `RustPlugin`. What it adds, in the source file that was reviewed, is a handler for Carbon's UI builder, a method named `CreateCUI()` and a helper for the `[Cooldown]` attribute. So a Carbon-native plugin is a Rust plugin with a few extras, not a different kind of program.

### The licence: GPL-3.0

The Carbon code repository is licensed under the **GNU General Public License version 3**, written GPL-3.0. A licence is the legal permission that says what you may do with someone's code. The GPL is a "copyleft" licence: if you distribute a program that is a derivative of GPL code, you must make that program's source available under the GPL too. The licence allows commercial use, and it requires disclosing source, keeping notices, using the same licence and stating changes.

Two further facts:

- Carbon's **documentation** repository is under the MIT licence, which is a different and more permissive licence. Licences apply per repository.
- The question people most want answered is **whether the GPL reaches plugins** that run inside Carbon. No published position from Carbon Community on it has been found. The GNU project's own FAQ says that whether a plugin and its host count as one program depends on how they communicate, and that borderline cases exist. The FAQ does not address plugins that are compiled at run time by the host, which is what Carbon does. So the answer is **unresolved**.

> **Warning:** This is general information, not legal advice. If you intend to sell plugins or run them commercially, get advice from a person qualified to give it. Until you have that, a sensible default for your own plugins is a permissive licence such as MIT or Apache-2.0, and a habit of never copying someone else's plugin code into yours without a licence that allows it.

### Compatibility claims and where they stop

Carbon's materials make a series of claims about Oxide compatibility. Read the exact words:

- The Carbon documentation says that plugins written the Oxide way use "the same syntax, naming and formatting". The project is designed so that "most" Oxide plugins work.
- A documentation page on conditional compilation says Carbon is "for the most part compatible with over 95%" of Oxide plugins. No method for the 95% figure is given. Treat it as the authors' estimate, not a measurement.
- The Facepunch wiki page about Carbon repeats the compatibility and performance claims. That page reads as a marketing summary: cite it as a claim, not as a specification.

The code and documentation do show **how** compatibility is achieved, which helps you judge it:

- Carbon contains its own versions of the Oxide classes: data files, configuration, language files, permissions, timers, web requests, UI helpers and the `Covalence` layer. A plugin that calls `permission.RegisterPermission(...)` or `lang.GetMessage(...)` is calling Carbon's version of those. They have the same names. Whether every signature is identical in every detail is inferred, not verified.
- Carbon's hooks are generated from an Oxide hook definition file, which is why the hook names match.
- A separate component converts **pre-compiled** Oxide extension files and Harmony mods so that they bind to Carbon. Ordinary `.cs` plugins do not need it, because Carbon compiles them against its own Oxide-named classes.

Nobody has published a complete list of what does not work. The table below collects the known differences from the porting page and from the source:

| Area | Oxide | Carbon |
| --- | --- | --- |
| Console command prefix | `o.` / `oxide.` (`oxide.reload`) | `c.` (`c.reload`); `o.` commands are not recognised, though the `Aliases` setting can recreate some |
| Config folder | `oxide/config` | `carbon/configs` |
| Permission storage | `oxide.users` and `oxide.groups` (protobuf files) | Can be a SQLite file; tools that read the Oxide files fail |
| Carbon-only features | Not available | `[Permission]`, `[Group]`, `[AuthLevel]`, `[Cooldown]`, `[ProtectedCommand]`, `EnqueueAsync`, LUI, `[AutoPatch]`, `.cszip` |
| Hook installation | Set of hooks always in place | Hooks installed dynamically when a plugin uses them; some are Carbon variants |
| Game assemblies | Oxide ships patched Facepunch files | Carbon patches in memory and leaves the files untouched |
| Extension files | In the game's `Managed` folder | In `carbon/extensions` |
| Updates | A matching build after each Rust update | Self-updates; hook updates fetched at boot |

### Why Oxide and Carbon cannot coexist

The Carbon porting guide states it in a warning box: **Oxide and Carbon cannot be installed on the same server**. The reason is in the "Game assemblies" row of the table above. Oxide installs by overwriting some of Facepunch's own game files with patched ones. Carbon expects the game files to be the originals, and patches them in memory instead. If both are present, the patched files and Carbon's memory patches conflict.

Moving from one to the other therefore takes a specific order. According to the porting guide: revert the game files to vanilla with SteamCMD's `validate` (the `app_update 258550 ... validate` command, where 258550 is the Rust server's application id on Steam), turn off any Oxide auto-update tooling, install Carbon, and start the server. On the first start Carbon migrates Oxide's configuration, data, language files and user and group data into its own folders, and moves extension files out of the game's `Managed` folder into `carbon/extensions`. The `oxide` folder is unused afterwards.

## Compatibility and framework notes

This lesson targets **Carbon**. Oxide appears only in comparison.

- **Oxide-style plugins** (`namespace Oxide.Plugins`, `RustPlugin`) are the Academy default and are the ones Carbon documents as the compatible case. The Carbon beginner tutorial itself says to use `Oxide.Plugins` if the plugin must run on both frameworks, and `Carbon.Plugins` if it is Carbon-only.
- **Carbon-native plugins** appear in this lesson and in the Carbon-specific lesson L088. Features that exist only in Carbon must be marked as such, and a plugin meant for both frameworks needs a way to hide them. Carbon feeds a `CARBON` symbol to the compiler, so code inside `#if CARBON` ... `#endif` is compiled only on Carbon.
- **Plugin folder:** `carbon/plugins`. Configuration: `carbon/configs`. Data: `carbon/data`. The names of the language and log folders under `carbon/` are inferred from the source, not read as folder names.
- **Release channels:** Production, Edge and Experimental are documented. Production is the stable one that is released on wipe day. The release notes advise the public to use the stable builds.

> **Unverified:** whether Carbon's `[Permission]` and similar attributes can be used in a plugin whose namespace is `Oxide.Plugins`. The source suggests yes, because both base classes derive from `RustPlugin`, but this was not tested.

> **Unverified:** On 3 December 2026 Facepunch announced a new server branch based on .NET 11 and its own engine, and Carbon published a build for it. This is news to check, not something this course teaches. Plugins written for the current Unity-based server may need to be rebuilt for it. Check the framework's own pages for the current state before you plan a server.

## Step by step

This lesson's practical steps are about **deciding and planning**, because switching a live server's framework is a risky action to do for the first time while reading a lesson. Do them on a copy of a server, or on a development server you can discard.

1. **Write down what you run now.** From [L002](Academy-L002-Vanilla-versus-modded-servers): the identity card with the Rust build, the framework and its version, and the plugin list.

2. **List your plugins' dialects.** Using the reading habit from L003, note for each plugin whether it is Oxide-style, Carbon-native or unusable. If one of them is a closed, pre-compiled file you cannot read, mark it as a risk (see Security considerations).

3. **Check the Carbon-specific items.** For each plugin, search for the Oxide console commands your administrators use (`oxide.reload`, `oxide.grant`) in scripts and notes. Each one has to become its `c.` equivalent. If you have no scripts folder, search wherever you keep your server notes.

On Windows (PowerShell), search your administration notes and scripts folder:

```powershell
Select-String -Path .\scripts\*.* -Pattern 'oxide\.|o\.reload|o\.grant'
```

On Ubuntu (bash):

```bash
grep -rnE "oxide\.|o\.reload|o\.grant" scripts/
```

4. **Back up before touching anything.** Stop the server. Copy the `oxide` folder somewhere safe, because permission data is stored there and the Oxide permissions page tells owners to back it up.

On Windows (PowerShell), from the server root:

```powershell
Copy-Item -Recurse .\oxide ..\oxide-backup
```

On Ubuntu (bash), from the server root:

```bash
cp -r oxide ../oxide-backup
```

5. **Read the official porting guide in full.** The page is `https://carbonmod.gg/owners/oxide-porting`. It lists the exact SteamCMD command, the Linux environment step, and the order of operations. Follow it rather than any summary, including this one.

6. **After the switch, check the version.** With the server running, type the Carbon version command in the console.

```text
c.version
```

7. **Re-test every plugin.** Load each plugin, run each command once, and read the console for warnings. Do not trust the "95%" figure for your own plugin set.

8. **Keep a rollback.** Keep your backup and the old framework download until you are satisfied. Remember that rolling back also needs the game files in a state the old framework expects.

## Complete example

First, a **migration worksheet**, which is the planning document for step 1 to 8:

```text
MIGRATION WORKSHEET: Oxide to Carbon
------------------------------------
Server:                    Example Test Server
Date planned:              (write)
Rust build now:            (write)
Oxide version now:         (output of oxide.version)
Backup taken (oxide/):     [ ] yes   location: ______
Game files reverted to vanilla with SteamCMD validate:   [ ] yes
Start script runs SteamCMD automatically:                [ ] no

Plugin            Dialect          Uses o.* commands?   Reads oxide.users?   Verdict
----------------  ---------------  -------------------  -------------------  ---------
ServerRules       Oxide-style      no                   no                   keep
KitGiver          Oxide-style      yes (oxide.grant)    no                   change docs
OldStats.dll      closed binary    unknown              unknown              do not move
```

Second, a short **Carbon-native plugin**, clearly labelled as Carbon-only. It shows which features need Carbon. Every item in it, the namespace, base class, `[Permission]` and `[Cooldown]` attributes, comes from the Carbon documentation. It has not been compiled or run.

**CarbonGreeter.cs** (complete file)

```csharp
namespace Carbon.Plugins
{
    [Info("CarbonGreeter", "Your Name", "0.1.0")]
    [Description("Carbon-only example: a chat command with a permission and a cooldown.")]
    public class CarbonGreeter : CarbonPlugin
    {
        private const string UsePermission = "carbongreeter.use";

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        [ChatCommand("greet"), Permission(UsePermission), Cooldown(10000)]
        private void GreetCommand(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("Greetings, " + player.displayName + ".");
        }
    }
}
```

> **Unverified:** Game members such as `BasePlayer`, `player.displayName` and `player.ChatMessage` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** the Carbon documentation shows the three attributes and the command handler shape, but does not say whether the `[Permission]` attribute registers the permission by itself. Registering it in `Init()` is the documented way to create a permission, so the file does that.

## How the code works

**The worksheet** gives you a column for each question that the porting table raises. "Uses o.* commands?" catches the prefix difference. "Reads oxide.users?" catches the permission-storage difference (a script that reads Oxide's permission file will fail on a Carbon server that stores permissions in SQLite). The closed binary has no dialect you can read, so its verdict is "do not move" until you can inspect it.

**The Carbon plugin**, in order:

- `namespace Carbon.Plugins` is Carbon's namespace. Oxide would reject the file, because it has no `CarbonPlugin` class. It is also why this is a Carbon-only example.
- `[Info("CarbonGreeter", "Your Name", "0.1.0")]` and `[Description(...)]` are the same attributes as in Oxide-style plugins: title, author, version, and a sentence of description.
- `public class CarbonGreeter : CarbonPlugin` is on one line and has no constructor. The file name must be `CarbonGreeter.cs`.
- `private const string UsePermission = "carbongreeter.use";` stores the permission's name once, in a **constant** (a value that cannot change). The name starts with the lower-case plugin name and a dot, which is the convention the Oxide documentation recommends.
- `Init()` runs when the plugin starts. `permission.RegisterPermission(UsePermission, this)` tells the permission system that this plugin owns that permission, so administrators can grant it.
- `[ChatCommand("greet")]` makes the method run when a player types `/greet`. `[Permission(UsePermission)]` is a Carbon attribute that checks the permission before the method runs. `[Cooldown(10000)]` is also Carbon-only and sets a per-player wait of 10,000 milliseconds (ten seconds).
- The method receives the **player** who typed the command, the command name and any extra words as a list of text values. It sends one line to that player with `player.ChatMessage(...)`.

## Expected behavior

If the plugin loads on a Carbon server, you should expect:

- A line in the console reporting the plugin's load (the exact wording is not documented).
- Players without the `carbongreeter.use` permission to be refused when they type `/greet`.
- After an administrator runs `c.grant user <name> carbongreeter.use`, that player to receive a greeting, and a second `/greet` within ten seconds to be refused.
- On an Oxide server, the same file to fail to compile, because `Carbon.Plugins` and `CarbonPlugin` are unknown there.

These are expectations from documentation, not observations.

## Common mistakes

- **Installing Carbon on top of Oxide.** Without reverting the patched game files, the two conflict. Follow the porting order.
- **Using `oxide.*` commands on Carbon.** They are not recognised. Use `c.*`, or add aliases deliberately.
- **Pointing at `config` instead of `configs`.** Carbon's plugin config folder has a different name.
- **Putting Carbon-only attributes into a plugin you want on Oxide.** The file will not compile there. Wrap Carbon-only code in `#if CARBON`, or write two versions.
- **Assuming "95% compatible" covers your plugins.** It is a general claim. Re-test your own set.
- **Forgetting that Carbon updates itself.** A hook that behaved one way last week may behave differently after the next boot. Pin or note the version when you test.
- **Leaving the default RCON password from a starter kit.** One of Carbon's quick-start scripts ships a placeholder RCON password that must be changed or RCON will not work.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| `oxide.reload` does nothing on Carbon | Prefix not recognised | Use `c.reload PluginName` |
| Plugin that used `oxide/config` cannot find its settings | Carbon uses `configs` | Let migration run once, or move the file by hand |
| Permissions look empty after the switch | Permissions are stored differently, or the migration has not run | Check Carbon's permission commands (`c.show`) and the porting page |
| Plugin compiles on Oxide, not on Carbon (or the reverse) | Framework-only API, or Carbon-only attribute | Look for `CarbonPlugin`, `[Permission]`, `[Cooldown]`, `c.` commands |
| Carbon does not start after a Rust update | Carbon build is behind the game | Check Carbon's releases; Carbon patches itself when the server is updated |
| A hook "disappeared" | Hook set changed, or a Carbon variant | Check Carbon's hooks reference page; that page could not be read as plain text when this lesson was written |

## Security considerations

- **Self-updating code is trust in the update source.** Carbon can download new versions and new hook definitions at start-up. That is convenient, and it means you are trusting the release source every boot. Use the official release page, and decide deliberately whether to turn updates off in the configuration (`SelfUpdating`).
- **Analytics is on by default.** Carbon's default configuration has an `Analytics` setting that is enabled; the documentation calls it anonymous. If you run a server for people who care about privacy, read it and decide.
- **Closed binaries are unreviewable.** A pre-compiled extension cannot be read the way a `.cs` file can. A converter that rewrites binary references (Carbon's compatibility loader) changes a file you cannot audit. Do not load one from a source you do not trust.
- **Patching is power.** Carbon lets plugins patch game code with `[AutoPatch]` and Harmony. That is advanced, Carbon-only and capable of breaking or abusing the server. This course teaches it, if at all, only as a labelled advanced topic.
- **A permission attribute is only as good as the permissions you grant.** The naive habit is to add `[Permission]` to a command and then hand the permission to the `default` group "to make it work", which lets everyone use it. The safer habit is to grant it to a specific group, and to keep sensitive checks in the code too.
- **Legal safety:** the licence question above is a risk to take seriously if you distribute plugins. Do not copy a GPL-licensed file into a plugin you intend to release under a different licence.

## Performance considerations

- **Hook set.** Carbon states that it installs only the hooks that loaded plugins use. No matching statement from Oxide was found. Carbon's own comparison says Oxide has "roughly 800+" hooks always in place. These are self-descriptions with no independent measurement is cited here. In practice, the hook you subscribe to is what costs time, on both frameworks.
- **Cooldowns are cheap protection.** A `[Cooldown]` on an expensive command limits how often one player can trigger it.
- **Compilation.** Carbon compiles `.cs` files on a separate compilation thread. Its configuration lists script processing rates; leave them at the defaults until you have a measured reason.
- **Profiler.** Carbon includes a built-in profiler. On a busy server, measure before you remove plugins by guesswork.
- **Hook behaviour can change between boots** because hook definitions update. Re-run your checks after a Carbon update, not only after a Rust update.

## Practice exercises

1. **Explain.** In your own words, explain what "drop-in replacement" claims and why you should check the claim for your own plugins.
2. **Licence.** Write three sentences: what licence Carbon's code has, what licence its documentation has, and what is unresolved about plugins.
3. **Port the notes.** Rewrite these Oxide admin commands for Carbon: `oxide.version`, `oxide.reload ServerRules`, `oxide.grant user Alex serverrules.admin`.
4. **Find the Carbon-only.** In `CarbonGreeter.cs`, list every item that would stop the file compiling on Oxide.
5. **Write a plan.** Fill in the migration worksheet for a server with five plugins you invent, deciding the verdict for each.

## Exercise solutions

<details>
<summary>Solution 1</summary>

"Drop-in replacement" claims that you can swap Oxide for Carbon and keep your plugins unchanged. It is a goal the project states, backed by Carbon's own copies of Oxide's classes and generated hooks, but the project also lists differences (command prefix, config folder, Carbon-only features, permission storage), so you must test your own plugins.

</details>


<details>
<summary>Solution 2</summary>

Carbon's code is GPL-3.0. Carbon's documentation repository is MIT. It is unresolved whether the GPL reaches plugins that are compiled and run by Carbon, because no published position was found and the GNU FAQ does not cover run-time-compiled plugins. This is not legal advice.

</details>


<details>
<summary>Solution 3</summary>

`c.version`, `c.reload ServerRules`, `c.grant user Alex serverrules.admin`. The `c.` prefix replaces `oxide.` (and `o.`). Remember that the permission name, if it came from Oxide, is still the same text.

</details>


<details>
<summary>Solution 4</summary>

`namespace Carbon.Plugins`, the base class `CarbonPlugin`, the `[Permission(...)]` attribute and the `[Cooldown(...)]` attribute. The `[ChatCommand]` and `[Info]` attributes and `permission.RegisterPermission` also exist in Oxide.

</details>


<details>
<summary>Solution 5</summary>

Any worksheet is acceptable if each plugin has a dialect, a note on `o.` commands and permission-file reading, and a verdict, and if the backup and SteamCMD checklist boxes are included. A closed binary you cannot read should be marked "do not move" or "inspect first".

</details>


## Knowledge check

**Question:** Which licence applies to Carbon's code repository?

- MIT
- Apache-2.0
- GPL-3.0
- No licence

<details>
<summary>Show the answer</summary>

**Answer:** GPL-3.0

The repository is GNU GPL v3.0; only the documentation repository is MIT.

</details>


**Question:** Why can Oxide and Carbon not be installed on the same server?

- They use different programming languages
- Rust blocks two frameworks by name
- Oxide ships patched Facepunch game files while Carbon patches in memory and expects the originals
- They use different ports

<details>
<summary>Show the answer</summary>

**Answer:** Oxide ships patched Facepunch game files while Carbon patches in memory and expects the originals

The Carbon porting guide says the game files must be reverted to vanilla before Carbon is installed.

</details>


**Question:** What is the status of the claim that Carbon is "over 95%" compatible with Oxide plugins?

- It is a guarantee
- It was measured by Facepunch
- It is the authors' own estimate with no method given
- It applies only to Carbon-native plugins

<details>
<summary>Show the answer</summary>

**Answer:** It is the authors' own estimate with no method given

The figure is the authors' own claim, with no method given; test your own plugins.

</details>


**Question:** Which console command shows the Carbon version?

- `oxide.version`
- `c.version`
- `carbon.reloadversion`
- `o.show version`

<details>
<summary>Show the answer</summary>

**Answer:** `c.version`

Carbon commands use the `c.` prefix; `c.version` is the target of Carbon's default `carbon` alias.

</details>


## Further reading

- [Carbon repository on GitHub](https://github.com/CarbonCommunity/Carbon): the source, releases and licence file.
- [Carbon licence file](https://github.com/CarbonCommunity/Carbon/blob/main/LICENSE): the GPL-3.0 text.
- [Carbon: porting from Oxide](https://carbonmod.gg/owners/oxide-porting): the migration order, the folder differences and the warning that the two cannot coexist.
- [Carbon: creating your first plugin](https://carbonmod.gg/devs/creating-your-first-plugin): Carbon's own Oxide-compatible and Carbon-native skeletons.
- [Carbon: commands](https://carbonmod.gg/devs/features/commands): the `[Permission]`, `[Group]`, `[AuthLevel]` and `[Cooldown]` attributes.
- [GNU GPL FAQ](https://www.gnu.org/licenses/gpl-faq.html): the Free Software Foundation's answers on plugins and combined programs.


---

← [L003 Understanding Oxide and uMod terminology](Academy-L003-Understanding-Oxide-and-uMod-terminology) | [L005 Plugins versus extensions versus client modifications](Academy-L005-Plugins-versus-extensions-versus-client-modifications) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
