[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L005 Plugins versus extensions versus client modifications

| | |
| --- | --- |
| Module | 1 · Introduction to Rust modding |
| Level | Beginner |
| Time | About 20 minutes |
| Framework | General |

**What you will learn**

- Distinguish a plugin, an Oxide extension, a Carbon extension, a Carbon module and a client modification
- Choose the right kind of addition for a stated goal
- Explain why client modifications and anything that cheats are outside this course and prohibited by Facepunch's guidelines
- Name the extra risks of loading a compiled extension compared with reading a plugin's source

**Before you start**

- [L001 What is a Rust server plugin?](Academy-L001-What-is-a-Rust-server-plugin)
- [L003 Understanding Oxide and uMod terminology](Academy-L003-Understanding-Oxide-and-uMod-terminology)
- [L004 Understanding Carbon](Academy-L004-Understanding-Carbon)


## In plain English

People say "mod" for almost everything that changes Rust. The word covers several very different things, and it matters which one you are working with, because they run in different places, are written in different ways and carry different risks. This lesson separates four of them and then draws a firm line around what this course teaches.

| Kind | Where it runs | What it is | In this course? |
| --- | --- | --- | --- |
| **Plugin** | On the server | A `.cs` text file that the framework compiles and loads | Yes: the whole course |
| **Extension** | On the server, at framework level | A compiled library file (`.dll`) that adds capabilities | Explained here; not written in this course |
| **Module** (Carbon only) | On the server, inside Carbon | A feature built into Carbon itself, not a file you add | Explained here |
| **Client modification** | On a player's own computer | Anything that changes the game a player runs | No, and see the rules below |

### Plugins

A plugin is what you have met since [L001](Academy-L001-What-is-a-Rust-server-plugin): one text file with one main class, put in the plugins folder, compiled by the framework on the server and reloaded when saved. Because it is text, you can read it before you load it. Because it is compiled by the framework against the framework's own classes, it works at the level of hooks, commands, permissions, configuration files and data files.

### Extensions

The Oxide glossary describes an **extension** as a larger framework-level addition, with the Discord extension and the RustEdit extension as examples. The word "larger" matters. A plugin is a program that uses the framework. An extension is a program that **extends the framework itself**, so that plugins can then use new abilities (talking to Discord, say).

A few facts:

- **Oxide extensions** are compiled library files. Oxide extension files are recognisable by names of the form `Oxide.Ext.*.dll`. Carbon's migration documentation says they sit in the game's `RustDedicated_Data/Managed` folder on an Oxide server. The Oxide source also refers to an extension directory and a separate directory for user-placed DLLs, but the on-disk folder names were not confirmed on a server.
- **Carbon extensions** are compiled DLLs placed in `carbon/extensions`. The class inside must implement an interface (a list of methods a class promises to have) called `ICarbonExtension`, which offers `OnLoaded`, `Awake` and `OnUnloaded`. The documentation's template wraps its code in `#if CARBON` and subscribes to Carbon events through `Community.Runtime.Events.Subscribe(...)`. When a server is migrated from Oxide to Carbon, the first start moves Oxide extension files into `carbon/extensions`, and a Carbon component called Carbon.Compat rewrites the Oxide references in such compiled files so that they bind to Carbon. Whether any given extension survives that rewrite is not promised by the documentation.
- Carbon has configuration switches called watchers for scripts, zipped scripts, modules and extensions, all on by default. This tells you that Carbon can watch the extensions folder. This lesson cannot say what Oxide does when an extension file changes, so assume you need a restart on Oxide until you have checked.

### Modules (Carbon)

A **module** is a plugin-like feature that is compiled into Carbon. You do not write a module as a `.cs` file; you turn it on or off. The documentation lists core modules (Admin, Color Picker, Date Picker, File Picker, Image Database, Modal) and optional ones (AutoWipe, Gather Manager, Selective EAC, Stack Manager, Vanish, Whitelist). Developers can integrate with some of them, but the integration page was a stub when this lesson was written, so the course does not teach it.

### Client modifications and cheating: the line

A **client modification** changes the game on a player's own computer. It might replace textures, change the interface, add an overlay, or alter how the game's code behaves. Everything on the other side of a server plugin is "the client".

This course does **not** teach client modifications, and it will never teach anything that cheats. There are four separate reasons.

1. **They are a different technical subject.** The Facepunch wiki lists its own modding pages for Unity-side tools, such as Modding Tools and Item Mods. This lesson names the titles only and does not rely on their content. Nothing in this course depends on them.
2. **A server plugin cannot and should not reach into a player's computer.** A plugin sends the player's game ordinary messages the game already understands (chat text, a custom user interface description, and so on). It does not install anything on the player's machine, and a lesson that taught otherwise would be teaching intrusion.
3. **Facepunch's rules prohibit it.** The Modding Guidelines (last updated 28 August 2019) say that mods must not be illegal, must not harm players or the game, and must not infringe others' rights, and that cheating, griefing and hacking are prohibited. They also say Facepunch may withdraw permission at its discretion. The Community Server and Hosting Guidelines say servers must be free of malware, and breaches can lead to delisting from the server browser and, if serious or repeated, to a game ban.
4. **The harm falls on other players.** A plugin that quietly gives its author an advantage on a public server is cheating even though it is "only a plugin".

The following are therefore **out of scope and prohibited**. They are listed so that you recognise a request for them:

| Do not build or ask for | Why |
| --- | --- |
| Software that gives a player an unfair advantage (automatic aiming, seeing through walls, removing weapon recoil, speed or movement changes on a player's own computer) | Cheating, prohibited by the guidelines |
| Anything that hides or evades anti-cheat detection | Prohibited; the course does not discuss how anti-cheat works or how to avoid it |
| A plugin that gives hidden powers to its author or friends on a public server, or that rigs rewards unfairly | Cheating by server code; unfair to players |
| Anything that restricts, grants or bypasses ownership of Facepunch paid content | Forbidden by the server guidelines |
| Backdoors, spyware, data miners, remote-access features or deliberate memory leaks | Forbidden by the Oxide plugin guidelines and the server malware rule |
| Ways into servers or accounts you have no permission to use | Unauthorised access |

> **Warning:** If a tutorial, forum post or "free tool" offers any item from that list, do not run it. Files that promise an advantage are a common way to deliver malware. If you meet one, do not share it.

### What you may do

The line is not "never touch gameplay". Gameplay changes made by a server, announced to players and applied equally, are the point of plugins: gather rates, kits, teleport commands, new rules. The difference is **consent and fairness**: everyone on the server knows the rules and is subject to the same ones, and the changes run on the server.

## Compatibility and framework notes

This lesson applies to both frameworks. The ideas are the same; the file names and folders differ.

| Topic | Oxide | Carbon |
| --- | --- | --- |
| Plugins folder | `oxide/plugins` | `carbon/plugins` |
| Extension file names | `Oxide.Ext.*.dll` | any DLL placed in `carbon/extensions` that implements `ICarbonExtension` |
| Extension location | Game's `Managed` folder per Carbon's migration notes (also an Oxide extension directory in source; on-disk name unconfirmed) | `carbon/extensions` |
| Built-in features | Not modules; features are plugins and extensions | Modules, switched on or off in configuration |
| Compiled Oxide extensions on the other framework | Not applicable | Converted by Carbon.Compat if possible |

> **Unverified:** the folder in which Oxide itself looks for extension files was inferred from the source and from Carbon's migration description, not confirmed on a live Oxide server. Check your own server's folders rather than trusting this table.

> **Compatibility:** The framework a plugin needs may depend on an extension. A plugin written to use the Discord extension will not work on a server that does not have it. The plugin's documentation should say so, and a `// Requires: PluginName` comment, which the loader reads, applies to **plugins** only, not to extension files.

## Step by step

These steps help you sort real things on a real server into the categories. Use a server you own.

1. **List your plugins.** Open the plugins folder and list each file. Every `.cs` file is a plugin.

On Windows (PowerShell), from the server root (use `carbon` instead of `oxide` on Carbon):

```powershell
Get-ChildItem .\oxide\plugins -Filter *.cs | Select-Object Name
```

On Ubuntu (bash):

```bash
ls oxide/plugins/*.cs
```

2. **Look for extension files.** On an Oxide server, look in the game's `Managed` folder for names starting `Oxide.Ext.`.

On Windows (PowerShell):

```powershell
Get-ChildItem .\RustDedicated_Data\Managed -Filter "Oxide.Ext.*.dll"
```

On Ubuntu (bash):

```bash
ls RustDedicated_Data/Managed/Oxide.Ext.*.dll
```

On a Carbon server, list the extensions folder instead:

```powershell
Get-ChildItem .\carbon\extensions
```

```bash
ls carbon/extensions
```

An empty result or a "not found" message is normal: many servers have none.

3. **Check Carbon's modules (Carbon only).** The Carbon documentation lists the modules. Read which ones are on in your configuration, in `carbon/config.json`, and note them.

4. **Classify each addition.** Write each item on a three-column sheet: **Plugin**, **Extension or module**, **Client-side**. A client-side item has no place in a server folder. If one appears on your list, ask where it came from.

5. **Record the source of every extension.** For each extension file, write its name, who published it, where you downloaded it, the version and whether source code is available. If you cannot fill in the source, treat the file as untrusted.

6. **Decide for each new idea.** Use the decision questions in the next section before you write code.

## Complete example

This is a conceptual lesson. The worked example is a **scope test**: five questions to ask about any idea before you plan it, followed by six ideas run through the test.

```text
SCOPE TEST
----------
1. Does it run only on the server?                     (no  -> out of scope)
2. Can every player on the server know the rule?       (no  -> unfair, out of scope)
3. Is it allowed by Facepunch's guidelines?            (no  -> prohibited)
4. Can a plugin do it with hooks/commands/permissions? (yes -> write a plugin)
5. If not, does it need a new framework-level ability? (yes -> an extension, written by someone else)
```

| Idea | Q1 | Q2 | Q3 | Q4 | Decision |
| --- | --- | --- | --- | --- | --- |
| Send each new player a welcome message | yes | yes | yes | yes | Plugin (the course's first projects) |
| Announce the server rules every 10 minutes | yes | yes | yes | yes | Plugin |
| Let moderators teleport to a player | yes | yes | yes | yes | Plugin, with a permission |
| Post kills to a Discord channel | yes | yes | yes | maybe | Plugin, possibly using an extension or a web request |
| Make a player's shots always hit | no | no | no | - | Prohibited: cheating |
| Hide a plugin's admin powers from players | yes | no | no | - | Prohibited: unfair and deceptive |

The same table works as a filter for ideas other people bring you.

## How the code works

There is no code, so this section explains the reasoning of the scope test.

- **Question 1** (does it run only on the server) removes every client modification at once. If an idea needs something on the player's computer, it is not a plugin.
- **Question 2** (can every player know the rule) is about fairness. A rule applied equally and openly, like a faster gather rate, is a game setting. A rule that benefits one person and is hidden is cheating.
- **Question 3** (is it allowed) brings in the outside rules: Facepunch's guidelines, the framework's guidelines and the law.
- **Question 4** is where most ideas stop. Most server features can be written with commands, hooks, permissions, configuration files, data files and timers.
- **Question 5** is rare for a beginner. A new framework-level ability usually means someone else's extension, and then the questions in the Security section apply to it.

The Discord row is "maybe" because there are two routes. One is an extension that gives plugins a Discord ability. The other is a plugin that sends a web request to a Discord webhook, which a later lesson covers. A plugin with web requests needs no extension.

## Expected behavior

- If you complete the steps on your own server you should end with three lists: plugins (`.cs` files), extension and module items (possibly empty), and an empty list of client-side items.
- If you run an idea through the scope test, you should get one clear decision, and any "no" in questions 1 to 3 should end the work.
- When you run the file listing commands on a server with no extensions, expect an empty result or a message that no matching file was found.

## Common mistakes

- **Calling everything a plugin.** An extension is a compiled library, not a `.cs` file. If a "plugin" ships as a DLL, treat it as an extension and apply the extra caution below.
- **Putting an extension in the plugins folder.** The plugins folder is for `.cs` source. A DLL left there is not an extension, and it will not be loaded as one.
- **Using the Oxide extension location on Carbon.** Carbon's extensions go in `carbon/extensions`.
- **Assuming a Carbon module is a file you can edit.** Modules are part of Carbon. You change their settings, not their code.
- **Treating "only a plugin" as an excuse.** Server code that gives one person an unfair advantage is cheating.
- **Accepting a client mod "for admins".** A tool a player installs on their own computer to help administer a server is still a client modification. The course does not cover it.
- **Believing a request that sounds routine.** "Add a command that makes me invulnerable on the public server and hide it from the log" is not a routine gameplay request.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| A plugin says an extension is missing | The extension is not installed or is on the wrong path | Read the plugin's instructions, check the framework's extension folder |
| A DLL in the plugins folder is ignored | The plugins folder loads `.cs` source | Remove it; if it is an extension, install it where the framework expects extensions |
| An Oxide extension does not load after switching to Carbon | Conversion did not succeed or the extension targets Oxide-only internals | Check Carbon's console output, look for a Carbon-native version, or drop the feature |
| A tool offers "extra" abilities on the client | It is a client modification | Do not run it; if it promises an advantage, treat it as prohibited |
| Framework logs about an extension after a Rust update | The extension was built for an older game version | Update the extension, or remove it until an update exists |

## Security considerations

A compiled extension is the most trusted thing you can put on a server, and you cannot read it the way you can read a plugin.

- **Naive version:** "A friend sent a DLL that adds a feature. Drop it in the extensions folder." The problem is that the file runs inside the server's process the moment the framework loads it. It can do anything the server can do, and nothing about a binary shows what it does.
- **Safer version:** Only install an extension that comes from an official or well-known project page, that has public source code you or someone you trust has read, and that you have first run on a development server with nothing valuable on it. Record where it came from (step 5 above). Prefer a plugin with source whenever one will do the job.
- **Why plugins are safer to adopt:** you can read a plugin before loading it, and Oxide's guidelines ban backdoors, spyware, data miners and intentional memory leaks.
- **Conversion tools change binaries you cannot read.** Carbon.Compat rewrites compiled files. That is a convenience, not a security check.
- **Do not trust Oxide's or Carbon's names on a file.** A DLL called `Oxide.Ext.Something.dll` is only named that. Anyone can name a file anything.
- **Never run client-side "tools" from servers or channels you do not trust.** Many malicious files are disguised as helpful utilities or cheats.

## Performance considerations

- **Extension code and plugin code run in the same process and on the same main thread.** An extension that does heavy work slows the whole server in the same way a slow plugin hook does.
- **Framework-level code runs for every plugin.** A flaw in an extension affects all plugins, while a flaw in one plugin affects that plugin and its hooks.
- **Harmony patches** (Carbon's `[AutoPatch]`, and the Harmony mods that Carbon.Compat can convert) change game methods that may be called very often. A slow patch on a busy method costs every call.
- **Reloading cost differs.** Saving a plugin recompiles only that plugin. Changing an extension is a larger action; on Oxide assume a server restart is needed until you have confirmed otherwise.
- **Measure before you add.** Adding an extension to implement something a small plugin could do costs start-up time and memory for no gain.

## Practice exercises

1. **Sort.** Sort these into plugin, extension, module, client modification or prohibited: a `.cs` file that greets players; `Oxide.Ext.Something.dll`; Carbon's Vanish; a program that runs on a player's PC and shows enemy positions through walls; a plugin that quietly gives its author free items.
2. **Write the difference.** In two sentences, explain why a plugin and an extension are not the same kind of thing.
3. **Scope test.** Run these ideas through the scope test and write the decision for each: daily reward command; teleport command for moderators; automatic aiming helper; announce wipe date.
4. **Audit.** Do steps 1 and 2 on a server you own. Write down what you found, and for any extension note its source.
5. **Say no.** A server owner on a forum asks you for a plugin that grants their account hidden bonuses. Write a short polite reply that declines and offers a fair alternative.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Greeting `.cs` file: plugin. `Oxide.Ext.Something.dll`: extension (an Oxide extension file name). Carbon's Vanish: module (an optional built-in Carbon module). Wall-hack program on a PC: client modification and prohibited (cheating). Plugin giving its author free items: prohibited, because it is server code that cheats.

</details>


<details>
<summary>Solution 2</summary>

A plugin is a source file that uses the framework to react to game events. An extension is a compiled library that extends the framework itself so that plugins gain new abilities. A plugin can be read and reloaded easily; an extension is a binary with wider effects.

</details>


<details>
<summary>Solution 3</summary>

Daily reward command: plugin (with safeguards, covered in later lessons). Teleport command for moderators: plugin with a permission. Automatic aiming helper: prohibited, cheating and client-side. Announce wipe date: plugin, using a timer or a hook.

</details>


<details>
<summary>Solution 4</summary>

Any answer is acceptable if every `.cs` file is listed as a plugin, any extension DLL is listed with a source, and no client-side item appears. If you find a file you cannot account for, find out where it came from before the next restart.

</details>


<details>
<summary>Solution 5</summary>

Example: "Thanks for asking. I cannot write code that gives one account hidden advantages, because it is unfair to the other players and goes against Facepunch's guidelines. I can write a clearly announced reward system with a permission that anyone on the server can earn." Keep it short and offer a fair alternative.

</details>


## Knowledge check

**Question:** What is the main difference between a plugin and an Oxide extension?

- Plugins run on the client
- A plugin is a source file that uses the framework; an extension is a compiled library that extends the framework
- Extensions are always written in Lua
- There is no difference

<details>
<summary>Show the answer</summary>

**Answer:** A plugin is a source file that uses the framework; an extension is a compiled library that extends the framework

The Oxide glossary describes extensions as larger framework-level additions; plugins are `.cs` files compiled by the framework.

</details>


**Question:** Where do Carbon extensions go?

- `oxide/plugins`
- `RustDedicated_Data/Managed`
- `carbon/extensions`
- The client's game folder

<details>
<summary>Show the answer</summary>

**Answer:** `carbon/extensions`

Carbon's documentation places extension DLLs in `carbon/extensions`.

</details>


**Question:** Why does this course not cover client modifications?

- They are always illegal in every country
- They are a different subject, a plugin cannot install anything on a player's computer, and Facepunch's guidelines prohibit cheating, griefing and hacking
- They are too easy
- Carbon forbids them

<details>
<summary>Show the answer</summary>

**Answer:** They are a different subject, a plugin cannot install anything on a player's computer, and Facepunch's guidelines prohibit cheating, griefing and hacking

Scope, technical reality and Facepunch's rules all point the same way.

</details>


**Question:** A forum post offers a "free tool" that shows enemies through walls. What should you do?

- Try it on a test server
- Share it with friends
- Do not run it; it is cheating and such files are a common way to spread malware
- Convert it into a plugin

<details>
<summary>Show the answer</summary>

**Answer:** Do not run it; it is cheating and such files are a common way to spread malware

Anything that gives an unfair advantage is prohibited here, and unknown binaries are a security risk.

</details>


## Further reading

- [Oxide glossary](https://docs.oxidemod.com/glossary): the official definitions of plugin, hook and extension.
- [Carbon: extensions](https://carbonmod.gg/devs/features/extensions): the `ICarbonExtension` interface, the extensions folder and the template.
- [Carbon: porting from Oxide](https://carbonmod.gg/owners/oxide-porting): what happens to Oxide extension files when a server moves to Carbon.
- [Facepunch Modding Guidelines](https://facepunch.com/legal/modding): what mods may and may not do, including the ban on cheating, griefing and hacking.
- [Facepunch Community Server and Hosting Guidelines](https://facepunch.com/legal/servers): the malware and unofficial-labelling rules for servers.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): what Oxide expects from plugin code, including the ban on backdoors and spyware.


---

← [L004 Understanding Carbon](Academy-L004-Understanding-Carbon) | [L006 Planning your first plugin](Academy-L006-Planning-your-first-plugin) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
