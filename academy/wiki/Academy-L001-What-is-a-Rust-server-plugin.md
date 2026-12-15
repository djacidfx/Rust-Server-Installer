[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L001 What is a Rust server plugin?

| | |
| --- | --- |
| Module | 1 · Introduction to Rust modding |
| Level | Beginner |
| Time | About 20 minutes |
| Framework | General |

**What you will learn**

- Explain in your own words what a Rust server plugin is and what it can and cannot change
- Describe the path a plugin file takes from your disk to running inside the server
- Tell a plugin, a hook, a framework and the game itself apart
- Locate the plugin folder of an Oxide server and of a Carbon server

**Before you start**

- No programming experience is needed


## In plain English

Rust is a multiplayer game. When you play it online you connect to a **server**: a program that runs on a computer somewhere, holds the world, and decides what is true. Where is that crate? How much damage did that arrow do? Is this player allowed to build here? The server answers all of these questions, and every connected player's game asks it.

A **plugin** is a small extra program that you add to such a server to change or extend how it behaves. A plugin might greet each player who joins, let administrators teleport, announce the server rules every ten minutes, or double the amount of wood you get from a tree. The game itself is not rewritten. Instead, the server runs your extra code next to the game, and the game tells your code when interesting things happen.

Three words need defining straight away, because the whole course is built on them.

- A **program** is a list of instructions written in a programming language that a computer follows. A plugin is a program.
- **C#** (said "C sharp") is the programming language Rust server plugins are written in. You will learn it from nothing in Module 2. This lesson contains no C# you need to understand yet.
- A **framework** (also called a mod loader) is the program that sits between the game server and your plugins. It knows how to find plugin files, turn them into something the computer can run, and tell them about game events. On Rust, the two frameworks you will meet are **Oxide** and **Carbon**. The game server on its own cannot load plugins; a framework has to be installed first.

A **hook** is the name for an event a plugin can listen for. When a player connects, the framework calls a hook named `OnPlayerConnected`. If your plugin has a method (a named block of instructions) with that name, the framework runs it. If your plugin does not, nothing happens. You will spend all of Module 5 on hooks. For now, picture hooks as doorbells that the game rings, and your plugin as a person who chooses which doorbells to answer.

### What a plugin can do

The following table gives a feel for the range. Every row is an example of a kind of plugin, not a feature of the course.

| Kind of change | Example | Hook or tool involved |
| --- | --- | --- |
| Talk to players | Send a welcome message when someone joins | A connection hook, then a chat message |
| Add a command | Players type `/rules` and read the server rules | A chat command attribute |
| Control who may do something | Only players in the `vip` group may use `/home` | The permission system |
| Change game numbers | Make gathering 2x faster | A gathering hook that changes a value |
| Store information | Remember each player's last-claimed reward | A data file saved by the plugin |
| Show a screen | Draw a menu with buttons over the game | The custom UI system |

### What a plugin cannot do

A plugin runs on the **server**. It does not run on the player's computer. That has several consequences that are worth fixing in your mind now:

- A plugin cannot change how the game looks on a player's screen beyond what the game already lets a server send (messages, a custom user interface, and similar).
- A plugin cannot install anything on a player's computer. Players join a modded server with their normal, unmodified game.
- A plugin is limited to what the framework and the game's own code expose. Where the game does not provide a way in, you cannot reach it by writing a plugin, and the course does not teach ways around that.

> **Note:** Changes that run on a player's own computer are called client modifications. They are a different subject, and [lesson L005](Academy-L005-Plugins-versus-extensions-versus-client-modifications) explains why this course does not cover them and why anything that cheats is prohibited.

### How a server finds and loads a plugin

In this course, a plugin is one text file ending in `.cs` that contains C# source code (the human-readable form of the program). The framework turns that text into a runnable program, which is called **compiling**. Both Oxide and Carbon compile plugins for you, on the server, while it runs. You never have to run a compiler yourself to deploy a plugin: you save the file in the right folder and the framework does the rest.

The path from your disk to the running game looks like this. It follows the Oxide and Carbon documentation, which say that dropping a `.cs` file into the plugins folder compiles and loads it automatically, and that replacing the file triggers a reload.

```text
 You save HelloPlan.cs into the server's plugins folder
        |
        |   Oxide server: oxide/plugins
        |   Carbon server: carbon/plugins
        v
 The framework notices the new or changed file (a "file watcher")
        |
        v
 The framework compiles the C# text into a runnable library
        |   - Oxide uses a separate compiler program (Oxide.Compiler)
        |   - Carbon compiles inside itself using the same Roslyn compiler family
        |   - compile errors are written to the console and logs; nothing loads
        v
 The framework checks the file against its rules
        |   - the file name must match the main class name
        |   - the [Info(...)] line must be present
        v
 The plugin starts: Init() -> Loaded() -> OnServerInitialized()
        v
 The framework connects hooks: each game event now also calls your methods
        v
 The console prints a line such as: Loading plugin "HelloPlan" v0.1.0
```

Two things in that picture matter to a beginner. First, **a mistake in your file does not crash the game**. A file that does not compile is not loaded, and the framework tells you why. Second, the file is **reloaded when you save it** (Oxide and Carbon both watch the plugin folder by default), so the edit-save-look cycle is quick.

## Compatibility and framework notes

This lesson is general. It applies equally to Oxide, Carbon and the "uMod" name you will see on websites; [L003](Academy-L003-Understanding-Oxide-and-uMod-terminology) and [L004](Academy-L004-Understanding-Carbon) separate those carefully.

| Topic | Oxide | Carbon |
| --- | --- | --- |
| Plugins folder | `oxide/plugins` (the Oxide docs say `umod/plugins` on some installations) | `carbon/plugins` |
| Plugin file | One `.cs` file, name equal to the main class name | Same for Oxide-style plugins |
| Who compiles it | A separate program, Oxide.Compiler, using Roslyn | Carbon itself, using Roslyn |
| Reloaded on save | Yes, by a file watcher (option `PluginWatchers`, default true) | Yes, when `ScriptWatchers` is on (default true) |

> **Compatibility:** Carbon describes itself as able to run most Oxide-style plugins unchanged, and the course teaches the Oxide-style form first for that reason. The "most" is the authors' own claim; lesson L004 covers its limits.

> **Unverified:** this lesson describes the compiler, the file watcher and the load order from documentation and source code. Nothing here was observed on a running server, and the exact console wording differs between versions. Treat the message `Loading plugin "..."` as an example of what to look for, not a promise.

## Step by step

You do not need to write code in this lesson. These steps let you look at a real server and match the picture above to what is on your disk. If you do not have a server yet, read the steps now and come back after [lesson L019](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer), where the course builds a development server.

1. **Find your server folder.** This is the folder that contains the `RustDedicated` program (on Windows it is `RustDedicated.exe`). Write down its path. In these steps it is called the **server root**.

2. **Look for the framework's folder.** Open a terminal in the server root and list what is there. A **terminal** is a window where you type commands. On Windows, open the server folder in File Explorer, click the address bar, type `powershell` and press Enter. On Ubuntu, open a terminal and use `cd` followed by the folder path to go there.

   On Windows (PowerShell):

```powershell
Get-ChildItem -Directory
```

   On Ubuntu (bash):

```bash
ls -d */
```

   Look for a folder named `oxide` or a folder named `carbon`. A server with an `oxide` folder has been run with Oxide; a server with a `carbon` folder has been run with Carbon. If you see neither, the server is probably not modded yet. [Lesson L002](Academy-L002-Vanilla-versus-modded-servers) explains that case.

3. **List the plugins folder.** Replace `oxide` with `carbon` if that is what you found.

   On Windows (PowerShell):

```powershell
Get-ChildItem .\oxide\plugins
```

   On Ubuntu (bash):

```bash
ls oxide/plugins
```

   Each file ending in `.cs` is one plugin. An empty folder is normal on a fresh server.

4. **Open one plugin file in a plain text editor if you have any.** On Windows you can use `notepad .\oxide\plugins\SomePlugin.cs`. On Ubuntu you can use `nano oxide/plugins/SomePlugin.cs`. Do not change anything yet. Only look.

5. **Find the four parts every plugin has.** You will recognise them again in every lesson:

   - A line starting with `namespace` near the top. A **namespace** is a named box that keeps names from clashing with other code. For Oxide-style plugins it reads `namespace Oxide.Plugins`.
   - A line in square brackets starting `[Info(`. This is the plugin's title, author and version. Square-bracket lines like this one are called **attributes**: labels attached to the code that follows.
   - A line starting `public class` followed by the plugin's name, a colon, and a word ending in `Plugin` (for Rust, usually `RustPlugin`). A **class** is a named bundle of code and data; the main class is the plugin itself.
   - Methods inside the class. Some have names like `OnPlayerConnected` (hooks), and some have an attribute such as `[ChatCommand("rules")]` above them (commands).

6. **Check the file name.** The file name, without `.cs`, must be the same as the class name. If the class is `ServerRules`, the file must be `ServerRules.cs`. This is a rule that the Oxide loader enforces, and you will break it by accident at least once.

7. **Look at the console log (optional).** If your server is running, the console prints a line about each plugin it loaded. Matching the file you saw to that line closes the loop.

## Complete example

This lesson is conceptual, so instead of a C# file the worked example is a **plugin anatomy sheet**. It is the same sheet you will fill in for your own plugin in [L006](Academy-L006-Planning-your-first-plugin). The left column is a part of a plugin; the right column describes what it is for, in a plugin you might one day write called ServerRules.

| Part | What it is | In a ServerRules plugin |
| --- | --- | --- |
| File name | The name of the `.cs` file. Must equal the class name. | `ServerRules.cs` |
| Namespace | The named box around everything. | `Oxide.Plugins` |
| Info attribute | Title, author, version. | Title `ServerRules`, author your name, version `1.0.0` |
| Class | The plugin itself, one line, ending in `RustPlugin`. | `public class ServerRules : RustPlugin` |
| Hook | A method the game calls when something happens. | `OnPlayerConnected`: tell new players where to read the rules |
| Command | A method a player triggers by typing in chat. | `/rules`: show the rules |
| Permission | A named right an administrator can grant. | `serverrules.admin`: may edit the rules |
| Configuration | A settings file administrators edit. | The rules text, in `oxide/config` |
| Data | Information the plugin remembers. | Which players have already seen the rules |
| Messages | Text shown to players. | A welcome line and the rules list |

None of this is code you can run yet. It is a map. Every later lesson fills in one row of it with real C#.

## How the code works

There is no code to read here, so this section walks through the map above row by row, the way you will walk through code in later lessons.

- **File name and class name** are linked. The framework finds the plugin by its file, then looks inside for a class with the same name. If they differ, it logs an error and does not load the plugin.
- **Namespace** is the same for every Oxide-style plugin, so you copy it unchanged. In L003 you will see why one similar-looking namespace, `uMod.Plugins`, is rejected by Oxide.
- **The Info attribute** is how the framework prints "Loading plugin ServerRules v1.0.0". It is also what administrators see in plugin lists. The version has three numbers separated by dots: major, minor, patch. Oxide's source warns if the version is not in that shape.
- **The class line** must be on one line. The loader reads the file line by line, and a class declaration split across two lines is not recognised. The class also must not define a constructor (a special method that runs when a class is created); the framework creates your plugin for you and refuses a plugin that has one.
- **Hooks** are optional. A plugin with no hooks and no commands loads and does nothing.
- **Commands** are how players talk to your plugin. A chat command is typed with a leading slash, such as `/rules`.
- **Permissions** are how administrators decide who may use a command. They are names, such as `serverrules.admin`, that the permission system stores for each player or group.
- **Configuration and data** live in files outside the plugin so that an administrator can change settings without touching code, and so that remembered information survives a server restart.

## Expected behavior

For this lesson, the expectation is about what you can see, not what a plugin does.

- After step 2 you should see an `oxide` folder or a `carbon` folder in the server root if the server has ever run with that framework.
- After step 3 you should see zero or more `.cs` files in the plugins folder.
- After step 5 you should be able to point at the namespace line, the Info line, the class line and at least one method in any plugin file you open.
- If a plugin file is saved into the folder while the server is running, you should see a console message about it being loaded, or an error message explaining why it was not.

## Common mistakes

- **Treating the plugin as part of the game download.** A plugin is not inside the Rust files that players download. It lives on the server only. A player cannot "install" your plugin.
- **Expecting a plugin to load on an unmodded server.** Without Oxide or Carbon installed, a `.cs` file in a folder does nothing, because nothing is watching the folder.
- **Putting the file in the wrong folder.** An Oxide server reads `oxide/plugins`. A Carbon server reads `carbon/plugins`. A file placed in the wrong one is ignored without an error, because the other framework is not running.
- **Mixing the two framework folders.** Oxide and Carbon cannot be installed on the same server (L004 explains why). If you see both folders, one is a left-over from an earlier install or from Carbon's automatic migration of Oxide data.
- **Renaming a plugin file without renaming its class.** The loader rejects a file whose name does not match the main class.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| No `oxide` or `carbon` folder exists | The framework is not installed, or the server has not been started since installing it | Start the server once after installing; see L002 and the framework install guides |
| Plugin is in the folder but nothing prints | Wrong framework folder, or the file watcher is off | Check which framework is running, then reload manually (`oxide.reload PluginName` on Oxide, `c.reload PluginName` on Carbon) |
| Console shows a compile error | The file has a typo, or a rule was broken | Read the error text from the first line; it names the file and usually a line number |
| Console says the file name must match the main class | File and class names differ | Rename one so they are identical, including capital letters |
| The server was updated and plugins stopped loading | The framework is out of date for the new game version | Update the framework to the matching build; the Rust server updates monthly |

## Security considerations

A plugin runs inside the server's own process. That means a plugin is **trusted code**: it can usually read the server's files, send messages to every player, and change the world. Three consequences for a beginner:

- **Only install plugins whose source you can read.** The files in `oxide/plugins` and `carbon/plugins` are plain text. Before you load someone else's plugin, open it. A plugin that you cannot read, or that makes web requests you did not expect, is a risk. The Oxide plugin guidelines list backdoors, spyware, data miners and intentional memory leaks as unacceptable; the Facepunch server guidelines say servers must be free of malware.
- **Never put secrets in a plugin file.** Passwords, API keys and webhook addresses written in source code are readable by anyone who can read the folder, and are easily pasted into a bug report by mistake.
- **Everything a player types is untrusted.** A chat command receives text chosen by the player. Later lessons show how a naive command that trusts that text can be abused (for example, an unchecked item amount); for now remember the rule: a plugin must decide what a player may do, not the player.

This course never teaches cheating, anti-cheat evasion, malware or unauthorised access, and lesson L005 explains where the line sits.

## Performance considerations

The framework calls your hook methods on the server's **main thread**, the single line of work that also runs the game. If a hook takes a long time, the whole server waits, and every player feels it as lag. The Oxide core logs a warning when a hook takes noticeable time. Practical habits that begin in this lesson:

- A plugin that answers many hooks costs more than a plugin that answers few. Subscribe only to the events you need.
- Work that happens on every game tick or for every player on every event adds up quickly on a busy server.
- Saving a file after every small change is fine while developing, because only the one plugin recompiles, but it is not free: compiling uses processor time.

## Practice exercises

1. **Vocabulary.** In one sentence each, write what a plugin, a framework, a hook and a class are, using your own words and without looking back.
2. **Map your server.** Do steps 1 to 3 on a server you have or on a friend's. Write down: which framework folder exists, how many `.cs` files are in its plugins folder, and the names of those files.
3. **Anatomy.** Open any plugin file from your server. Copy its namespace line, its Info line and its class line into a note. Check whether the file name matches the class name.
4. **Plan, not code.** Think of one plugin you would like. Fill in the anatomy sheet from "Complete example" for it: file name, hook, command, permission, configuration, data and messages.
5. **Spot the rule.** The file `Rules.cs` contains `public class ServerRules : RustPlugin`. Without running anything, say what will happen when the framework loads it, and what two different fixes would solve it.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Example answers. A plugin is a small program, written in C#, added to a server to change or extend its behaviour. A framework is the program (Oxide or Carbon) that loads plugins and tells them about game events. A hook is an event name the framework calls when something happens, such as a player connecting. A class is a named bundle of code and data; the main class of a file is the plugin itself.

</details>


<details>
<summary>Solution 2</summary>

Your answer depends on your server. A correct answer names one framework folder (`oxide` or `carbon`), gives a count (zero is acceptable), and lists file names. If both folders exist, note it: it suggests an earlier framework was replaced, and L004 explains the migration.

</details>


<details>
<summary>Solution 3</summary>

A correct note contains a line like `namespace Oxide.Plugins`, a line like `[Info("Title", "Author", "1.0.0")]` and a line like `public class Name : RustPlugin`. The file name without `.cs` should equal `Name`. If it does not, the plugin will not load on Oxide.

</details>


<details>
<summary>Solution 4</summary>

Example: a plugin called WelcomeMessage. Hook: `OnPlayerConnected`. Command: `/welcome`. Permission: `welcomemessage.admin` for editing text. Configuration: the message text. Data: none needed. Messages: a greeting and a help line. Any plan that names each row with a believable entry is correct; the quality of the idea does not matter yet.

</details>


<details>
<summary>Solution 5</summary>

The framework reads the file name `Rules.cs` and expects a class named `Rules`. It finds `ServerRules`, logs an error that the file name must match the main class, and does not load the plugin. Fix one: rename the file to `ServerRules.cs`. Fix two: rename the class to `Rules`. Either way the two names must be identical, including capital letters.

</details>


## Knowledge check

**Question:** Where does a Rust server plugin run?

- On each player's computer, inside their game
- On the server, inside the framework that loaded it
- On the Facepunch website
- Inside the Steam client

<details>
<summary>Show the answer</summary>

**Answer:** On the server, inside the framework that loaded it

A plugin is server-side code. Players join with their normal game and cannot install your plugin.

</details>


**Question:** What is a hook?

- A file that holds a plugin's settings
- A way to download a plugin
- An event the framework calls so that a plugin method with a matching name can react
- A type of Rust item

<details>
<summary>Show the answer</summary>

**Answer:** An event the framework calls so that a plugin method with a matching name can react

The framework calls hooks such as `OnPlayerConnected`; a plugin chooses which ones to answer.

</details>


**Question:** You save `Greeter.cs` containing `public class Welcome : RustPlugin` into `oxide/plugins`. What should you expect?

- It loads as Welcome
- It loads as Greeter
- The loader reports that the file name must match the main class, and does not load it
- The server restarts

<details>
<summary>Show the answer</summary>

**Answer:** The loader reports that the file name must match the main class, and does not load it

The Oxide loader requires the file name to equal the main class name.

</details>


**Question:** Which statement about frameworks is correct?

- Any Rust server loads `.cs` plugins by default
- A framework such as Oxide or Carbon must be installed before plugins load
- Oxide and Carbon are normally installed together
- Plugins are compiled by the player's computer

<details>
<summary>Show the answer</summary>

**Answer:** A framework such as Oxide or Carbon must be installed before plugins load

The unmodified game server has no plugin loader; the framework provides it, and Oxide and Carbon cannot share one server.

</details>


## Further reading

- [Oxide glossary](https://docs.oxidemod.com/glossary): official definitions of plugin, hook, extension and the two base classes.
- [Installing plugins on an Oxide server](https://docs.oxidemod.com/guides/owners/install-plugins): shows the drop-a-file-into-the-folder workflow and the load message.
- [Carbon: creating your first plugin](https://carbonmod.gg/devs/creating-your-first-plugin): the Carbon documentation's own minimal plugin.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): a short, game-maker explanation of what a hook is.
- [Facepunch wiki: Creating a server](https://wiki.facepunch.com/rust/Creating-a-server): how a Rust dedicated server is set up in the first place.


---

 | [L002 Vanilla versus modded servers](Academy-L002-Vanilla-versus-modded-servers) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
