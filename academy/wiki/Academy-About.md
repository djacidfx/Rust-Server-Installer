[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

## About the Academy

The Plugin Development Academy is a free course by WildCat Studio. It teaches complete beginners to write Rust server plugins in C# and then goes on to security, performance, publishing and maintenance.

### Independent and unofficial

WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed, sponsored or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios. Names of frameworks and sites are used only to say what the lessons are about. Read the primary sources linked from each lesson, because they are the authority.

### What "source-reviewed only" means

Every plugin, template and generated file in this course was written and read carefully, then checked for balanced syntax by a script. None of it has been compiled, loaded on a Rust server or runtime-qualified. Lessons describe what you should expect to see; they do not report results from a real server. Section "Unverified runtime assumptions" lists what remains to be confirmed. You can confirm your own plugins by following lessons 019 to 025, 089, 090 and 106 on a disposable development server.

### Privacy and tracking

The website edition has no advertising, no account, no cookies set by the Academy and no analytics of its own. Lesson progress and the optional dark-mode choice are stored only in your browser's local storage on your device. The template generator runs entirely in your browser and sends nothing anywhere.

### Editions and versions

The same canonical source produces the offline handbook edition, the GitHub Wiki edition and the website edition. They always carry the same content version, shown in the page footer.

### Reporting a mistake

Open an issue in the Rust Server Installer repository on GitHub and name the lesson id (for example L038) and the sentence you think is wrong. Corrections to hook signatures, paths and commands are the most valuable.


## Copyright and licensing register

This register is information for readers. It is not legal advice.

| Material | Author | Status |
| --- | --- | --- |
| Lesson text, project READMEs, reference pages | WildCat Studio | Original. Part of the Rust Server Installer repository, so it is distributed under the repository's GNU GPL version 3 licence (GPL-3.0-only). No change has been made. |
| Example plugins, templates and the generator's output template | WildCat Studio | Original. Licensed under the MIT licence, copyright WildCat Studio, except the Carbon-native examples (see below). |
| Build tool, CSS, JavaScript, syntax highlighter | WildCat Studio | Original code. No third-party libraries, fonts, icons or images are bundled. |
| Website pages | WildCat Studio | Use the website's own existing theme, header and footer. |
| Facepunch assemblies, game binaries and assets | Facepunch Studios | **Not included and never redistributed.** Lessons tell readers to reference the DLLs from their own server installation only. |
| Oxide libraries | Oxide Team and contributors | Not included. Oxide.Rust, Oxide.Core and Oxide.CSharp are reported MIT; Oxide.Compiler is MPL-2.0. Only names, behaviour and short identifiers are described, with links. |
| Carbon | Carbon Community | Not included. The Carbon code is GPL-3.0; its documentation repository is MIT. The Academy paraphrases and links; it copies no documentation text. |
| Third-party plugins (Economics, ServerRewards, ImageLibrary, Friends, Clans) | Their authors | No source reproduced. Lessons use invented sample plugins instead and mention these only as existing plugins where their uMod pages confirm that. |
| Screenshots, fonts, illustrations | None | None are used. |
| Microsoft, Discord, Unity, Git and other documentation | Their owners | Linked only; no text reproduced beyond short identifiers. |

### Licensing boundaries

Copyright in all original Academy material is held by WildCat Studio. The installer's licence does not change.

| Area | Paths | Licence |
| --- | --- | --- |
| The Rust Server Installer and every file outside the Academy example code | Installer scripts, `docs/`, `tests/`, `tools/`, the handbook, README | GPL-3.0-only, unmodified `LICENSE` |
| Academy example plugins | `academy/projects/*/*.cs` and the example `.json` files beside them, and the same files in project ZIPs and bundles | **MIT**, copyright WildCat Studio |
| Starter templates | `academy/templates/*.cs`, `templates.zip` | **MIT**, copyright WildCat Studio |
| Lesson example code | The complete `file=` examples in lessons and the `downloads/lessons/` files made from them | **MIT**, copyright WildCat Studio, except the two Carbon-native examples below |
| Template generator output | The C# text the generator produces for Oxide | **MIT**, copyright WildCat Studio |
| Carbon-native examples | Lesson files `CarbonGreeter.cs` (L004) and `CarbonDemo.cs` (L088), and the generator's Carbon output | **GPL-3.0-only** until the Carbon question below is answered |
| Academy prose | Lessons, project READMEs, reference pages, glossary, registers | GPL-3.0-only (unchanged) |
| Academy software | `academy/build/`, `academy/assets/` (the generator program, page scripts, styles) | GPL-3.0-only (unchanged) |
| Generated editions | `Plugin_Academy/`, `academy/wiki/`, the website edition | Each file follows the row of the source it was made from |
| Third-party material | None bundled | Not applicable |

How it is marked. Every example `.cs` file starts with a managed notice block that names the copyright holder and carries `SPDX-License-Identifier: MIT` (or the GPL-3.0-only line for Carbon-native files). `academy/licence.json` controls the block, `build.py headers` writes it and `build.py check` fails if a file is out of date. Every download folder, every ZIP and every bundle contains `LICENSING.txt` with these boundaries and the full MIT text. Every page of every edition carries a short licensing note, and this register is part of the About page of each edition. Text of the licence: `LICENSING.txt`, generated from the build tool.

### Approval and verification

WildCat Studio adopted the separate MIT licence for the examples, lesson example code, downloadable C# files and starter templates on 2026-12-15, subject to the safeguards below. The copyright holder named in every notice is WildCat Studio.

| Safeguard | Result |
| --- | --- |
| Ownership | All Academy commits carry the single WildCat Studio identity; the repository records no outside contributor to `academy/`. No copyright notice other than WildCat Studio's appears in any example or template. |
| Provenance | The examples are written from scratch against public behaviour described in the source register. No Facepunch assembly, Oxide or Carbon source, or third-party plugin source is included (see the attribution register). Only short identifiers (hook and attribute names) appear, which are facts about an interface. |
| Oxide | Oxide.Rust, Oxide.Core and Oxide.CSharp are reported as MIT, so permissive examples written against their public API raise no conflict. Oxide.Compiler is MPL-2.0 and is not included. |
| Carbon | Carbon's own code is GPL-3.0. Whether that licence reaches a plugin loaded by Carbon is unresolved and has not been reviewed by a lawyer. The examples include no Carbon source. To avoid overriding the open question, Carbon-native examples stay GPL-3.0-only. The Oxide-style examples are also loaded by Carbon; the registers state that this has not been confirmed to be free of licensing consequences. |
| Facepunch | Examples refer to game types by name only; no game assets or assemblies are shipped. The lessons tell readers to reference their own server's assemblies. |
| Reuse by readers | Anyone may copy, change and publish the MIT-licensed examples, keeping the copyright and licence notice. Lesson text may not be copied under MIT. |

### Carbon research (December 2026)

I read Carbon's published sources on 15 December 2026 (repository at commit `e54e3589183737ed8d4569444eb02f1ea7eac13c`) and the GNU General Public License FAQ. What I found:

- Carbon's core, SDK, common and Oxide-compatibility repositories are licensed GPL-3.0 with the standard text and no added exception. Its documentation repository is MIT. I found no plugin licensing exception and no maintainer statement about plugins.
- The GNU FAQ treats a plugin and its host as one combined program or as separate programs depending on how they communicate, and calls the boundary a legal question. A plugin that inherits a Carbon base class and runs in the same process is in the uncertain area. Source text alone is the weakest case for copyleft, and a compiled plugin shipped with Carbon is the strongest.
- Loading an Oxide-style MIT example through Carbon does not change that example's licence. What matters is the licence of any combination that is distributed.
- The two Carbon-native examples use only Carbon's public names and copy none of its source or documentation text, so no upstream attribution is owed.

Decision: the Carbon-native examples stay GPL-3.0-only, and the Oxide-style examples stay MIT. I will change this only after a written statement from Carbon's maintainers or a published exception. This is my reading of public sources, not legal advice, and it has not been reviewed by a lawyer.


## Acknowledgments and Support

[WildCat Studio](https://wildcatstudio.us/) develops and maintains this project. If you find it useful or build upon our work, I would appreciate acknowledgment of WildCat Studio as the original project creator.

If you would like to support continued development, [voluntary donations](https://wildcatstudio.us/support/) are always appreciated but never required.

These requests are voluntary and do not impose additional conditions on the applicable software licenses. All existing copyright notices and third-party licensing obligations remain applicable.


## Source and asset attribution register

| Item | Where used | Origin | Licence or terms | Notes |
| --- | --- | --- | --- | --- |
| Research sources (about 390 entries) | Every lesson's facts | See the research source register | Each source's own terms; paraphrased only | Access date 2026-12-15 for all entries |
| Syntax highlighting | All code blocks | `academy/build/mdlite.py`, written for this project | Repository licence | No highlighter library |
| Page styles and scripts | All editions | `academy/assets/*`, written for this project | Repository licence | The website edition maps onto the existing website theme variables |
| Fonts | None | System font stacks only | Not applicable | No font files are bundled |
| Images | None | No images or screenshots in the Academy | Not applicable | |
| Hook names and signatures | Hook reference | Facts recorded from the Oxide documentation and the Oxide.Rust source (see research file B) | Oxide repositories are MIT | Names and signatures are facts, not copied prose |
| Carbon facts | Carbon notes | Carbon documentation and repository (research file C) | Carbon code GPL-3.0, docs MIT | Paraphrased; no code copied |
| Example code | Lessons, projects, templates | Original to WildCat Studio | MIT, copyright WildCat Studio (Carbon-native examples: GPL-3.0-only); see the licence register | Not derived from third-party plugins |

If you believe any material in the Academy is yours and is used without permission, open an issue in the repository and it will be removed or corrected promptly.


# Unverified runtime assumptions

Nothing in the Academy has been compiled or run on a Rust server. This page lists, per lesson and project, every statement marked **Unverified** in the source text, so a maintainer can qualify them one by one. The standard note about game members (confirm names in your IDE) is shown once, not repeated.

Generated by `build.py assumptions`. Do not edit by hand; fix the source lesson and regenerate.

## Standard note on game members

Names such as `BasePlayer`, `player.displayName`, `player.ChatMessage(...)`, `ItemManager`, `HitInfo` and `ConVar.*` come from the game's own assemblies, which the Academy does not redistribute and could not inspect. Lessons use them in the standard patterns, isolate them where practical, and tell readers to confirm each one in their IDE.

## Lessons

### L001 What is a Rust server plugin?

- this lesson describes the compiler, the file watcher and the load order from documentation and source code. Nothing here was observed on a running server, and the exact console wording differs between versions. Treat the message `Loading plugin "..."` as an example of what to look for, not a promise.

### L002 Vanilla versus modded servers

- the wiki table lists a short code beside each tag name. Whether you type the code or the full name into `server.tags` is not confirmed here. Read the live wiki page, `https://wiki.facepunch.com/rust/Server-Browser-Tags`, before you set it.
- the config options named `Modded` and `IsModded` exist, but this lesson cannot confirm what the game or the server list does with them. Do not assume they set the browser tag. Test on your own server and read the framework's documentation.
- the Oxide commands come from the Oxide owner documentation, and the Carbon command `c.version` appears there only as the target of Carbon's default alias named `carbon`. Both are source-reviewed, not run on a live server.

### L003 Understanding Oxide and uMod terminology

- The facts about the loader come from reading Oxide.CSharp's source on its `develop` branch, not from running a server. The error text below is quoted from that source and may differ in your version.

### L004 Understanding Carbon

- whether Carbon's `[Permission]` and similar attributes can be used in a plugin whose namespace is `Oxide.Plugins`. The source suggests yes, because both base classes derive from `RustPlugin`, but this was not tested.
- On 3 December 2026 Facepunch announced a new server branch based on .NET 11 and its own engine, and Carbon published a build for it. This is news to check, not something this course teaches. Plugins written for the current Unity-based server may need to be rebuilt for it. Check the framework's own pages for the current state before you plan a server.
- the Carbon documentation shows the three attributes and the command handler shape, but does not say whether the `[Permission]` attribute registers the permission by itself. Registering it in `Init()` is the documented way to create a permission, so the file does that.

### L005 Plugins versus extensions versus client modifications

- the folder in which Oxide itself looks for extension files was inferred from the source and from Carbon's migration description, not confirmed on a live Oxide server. Check your own server's folders rather than trusting this table.

### L006 Planning your first plugin

- that the example runs unchanged on Carbon. Carbon says Oxide-style plugins work in the common case. Its beginner tutorial also says to use the Oxide namespace for a plugin that must run on both frameworks. Carbon's first-plugin examples show no `using` directives, which this lesson's file also omits; whether Carbon adds default usings itself is inferred, not confirmed.

### L007 C# syntax

- Which C# language version the Oxide and Carbon plugin compilers apply to your `.cs` file is not stated in their documentation. Treat the conservative list above as the safe ceiling.

### L009 Strings and interpolation

- Which rich text tags (for example `<color=...>`) the Rust client renders in chat messages sent by a plugin is not documented in the sources this course relies on. The example removes angle brackets from player text as a precaution; check the behaviour on your own server.

### L016 Classes, objects and inheritance

- Whether Carbon enforces the same file name, one-line class and no-constructor rules as the Oxide loader is not confirmed here. Test a small plugin on your own Carbon server.
- Oxide's source confirms the no-constructor rule for the main plugin class only. Whether a constructor in a nested helper class is accepted is ordinary C#, but it was not tested on a server; the complete example above avoids it for that reason.

### L017 Null values and exception handling

- Oxide's and Carbon's documentation does not say how they handle an unhandled exception thrown from an ordinary hook, chat command or timer callback. Do not rely on Oxide to contain it. Treat an escaped exception as a bug in your plugin and handle the exceptions you can predict.

### L018 Attributes, namespaces and access modifiers

- The Oxide attributes guide and source list the attributes above, but this lesson did not test how each one behaves when misspelt or mis-parameterised on a live server. Check your console after every change.

### L102 Lambdas, delegates and LINQ basics

- The documentation reviewed for this course does not confirm whether pending timers are automatically destroyed when a plugin is unloaded (for Carbon this is unknown). The example therefore keeps the timer and destroys it in `Unload()`.
- The documentation reviewed confirms that `timer.Once` returns a `Timer` with a `Destroy()` method, but it does not state which namespace the `Timer` type itself lives in. The example names it as `Timer` with no extra `using` line; if your compiler reports it as unknown or ambiguous, check the type in your IDE.

### L019 Creating a development server using Rust Server Installer

- Everything about the installer in this lesson comes from its repository documentation (README.md, docs/QUICK_START.md, docs/EXTENSIONS.md, docs/OPERATIONS.md and the Windows and Ubuntu guides) as read for the Academy. The Academy did not run the installer, so screens, wording and menu numbers on your computer may differ.
- Rust is changing. Facepunch announced a server branch built on a new engine on 3 December 2026. The installer documents the stable build, and frameworks are supported on the stable build only. Do not use the new-engine branch for this course unless the framework's own site says it supports it.

### L020 Windows development setup

- The winget package ids for Visual Studio Code and Git were not confirmed for this lesson. The id for the .NET SDK (`Microsoft.DotNet.SDK.10`) comes from Microsoft's installation page. For the others, use `winget search` to confirm the id before installing, as shown in the steps.
- Whether a `net48` class library builds on a given machine with only the reference-assemblies package has not been run by the Academy.

### L021 Ubuntu development setup

- The Academy did not install Visual Studio Code or any other editor on Ubuntu while researching this lesson. Use each editor's official download page, and read its Ubuntu instructions yourself. The commands below for .NET come from Microsoft's Ubuntu page; the command for Git is the ordinary Ubuntu package and is not taken from an official Rust or plugin-framework page.
- Whether a `net48` library builds on Ubuntu with only the reference-assemblies package, and whether Visual Studio Code's C# Dev Kit supports your Ubuntu architecture, have not been run by the Academy.

### L022 Code editor configuration

- The setting names shown for VS Code (such as `editor.formatOnSave`) are VS Code's own and were not checked against VS Code's documentation for this lesson. Confirm each in the Settings search box if your version differs.

### L023 Assemblies and project references

- The exact folder that holds `Oxide.Core.dll` and `Oxide.Rust.dll` on an installer-managed server was not confirmed. Search for them (the steps show how) rather than trusting a path. Likewise whether the installer leaves `Carbon.targets` in the server folder is unconfirmed: it is shipped in the Carbon release archive.
- Oxide's page lists `Oxide.Core.dll` and `Oxide.Rust.dll`, but `RustPlugin` is built on a base class (`CSharpPlugin`) that may live in another Oxide file, probably `Oxide.CSharp.dll`. If the editor reports that a base type is defined in an assembly that is not referenced, add that file from the list printed in step 2 in the same way. Which Oxide file holds which type was not confirmed.
- Community advice also lists `Assembly-CSharp-firstpass`, `Facepunch.*`, `Rust.*`, `UnityEngine.CoreModule` and `Newtonsoft.Json` as references that fix missing-namespace errors. That advice is not official documentation and was not checked against a current server.
- One community report claims Rust's server assemblies changed form so that some DLLs are not readable by an editor. No Facepunch source confirms it, so it is not taught here. If your editor refuses to read a server assembly, ask the framework's community and check the framework's current documentation.
- Carbon's guide describes a .NET Framework class library created in Visual Studio 2022, with the import on the second line. Whether an SDK-style project like the one above works the same way, and whether it needs the reference-assemblies package, has not been run by the Academy. `Carbon.targets` disables the standard library references and supplies Unity's own copies from `RustDedicated_Data/Managed`, so start without the package, and add it only if the editor reports missing .NET Framework 4.8 references.

### L024 Git and version control

- The Git pages for branching, `git init` and remotes were not read for this lesson. The commands for those, shown below, are standard Git commands. Run `git help <command>` on your own computer for the official text for your version.
- Licence questions for any code you publish (which licence, what a platform requires) are covered later in lesson [Licensing and intellectual property](Academy-L097-Licensing-and-intellectual-property). Do not choose a licence from this lesson.

### L025 Plugin directories and deployment

- This lesson could not confirm the on-disk name of Oxide's extension folder, or that every log line is written to `oxide/logs` (the documentation names it for errors). Carbon's folder names come from its source code, not from a documentation page. Look at your own server's folders to see what exists.
- Whether a file watcher reacts safely to a file that is only partly copied has not been confirmed. The deploy scripts below copy in one step and the lesson advises that you save only complete files.

### L103 Reading logs and the console while developing

- Whether your plugin's `Puts` lines appear in the installer's `logs` view was not confirmed by the Academy. If they do not, read the server console window (Windows), the Rust client's <kbd>F1</kbd> console as an owner, or the framework's own log files.
- Exact wording and the format of prefixes (for instance whether `Puts` prints the plugin name in brackets) differ by version. Examples below say "something like". Trust what your own console prints.

### L026 Creating an empty plugin

- Everything on this page is source-reviewed only: not compiled, not executed, not runtime-qualified. The loader details come from the Oxide and Carbon documentation and source as recorded in the sources used for this course. Whether Carbon prints exactly the same log lines as Oxide is not confirmed.

### L029 Console logging

- The exact format of console lines (time stamps, brackets, the plugin name prefix) depends on the framework version and is not specified in the sources used for this course. Describe what you see, do not rely on a fixed format.

### L030 Individual player messages

- Chat accepts rich text tags such as `<color=#ff8800>text</color>`. The sources confirm only that language files may use Rust text tags like `<color>`. How chat renders other tags is the game's behaviour and is not covered by the sources.

### L031 Server broadcasts

- The exact name and behaviour of any server-wide broadcast method in the `Server` library (Oxide) or its Carbon equivalent are not confirmed by the sources used for this course. Use the loop shown here until you have confirmed a helper in your own IDE. For the same reason the helper in this lesson is called `BroadcastToAll`, not `Broadcast`: the sources do not list the base class's member names, so a short generic name could clash with one.

### L032 Configurable welcome messages

- Carbon's handling of `LoadDefaultConfig`, `Config` and the `Newtonsoft.Json` attributes in plugin configuration was inferred from the shared Oxide class names, not read in a Carbon page.

### L033 Timed announcements

- Whether Carbon destroys a plugin's timers when the plugin unloads is not confirmed by the sources used for this course. The explicit `Destroy` in this lesson makes the plugin safe either way.

### L034 Complete beginner utility plugin

- Carbon's configuration pattern (`LoadDefaultConfig`, `Config.ReadObject`) and whether it destroys timers on unload are not confirmed by the sources used for this course. Test on Carbon before relying on them.

### L037 Plugin and server lifecycle

- The lifecycle guide mentions an `OnConfigChanged` hook and a `Shutdown` hook, but neither is in the Oxide hook index, so this lesson does not use them. Treat the guide as unreliable on those two points.

### L038 Player connections and disconnections

- The sources used for this course do not record whether a player is fully loaded when `OnPlayerConnected` fires (the sources say the player "may still be loading" and that sleeper and respawn state varies). Do not hand out items or teleport a player in that hook without checking on your own server.

### L039 Death and respawning

- `PrintToChat(text)` comes from the plugin base class and is used in the official Oxide tutorial, but its overloads and exact behaviour were not read for this course. Confirm the signature in your IDE; the safe alternative is the loop with `ChatMessage` from [lesson L031](Academy-L031-Server-broadcasts).
- The sources used for this course do not say whether `OnPlayerDeath` also fires for non-human players such as scientists or bots, and do not record what happens to a wounded player who later dies. This lesson filters with `player.IsConnected`, an Academy choice, and you should observe your own server before relying on it.

### L040 Damage and combat events

- Whether a plugin method declared with a `BaseCombatEntity` first parameter is also called when the target is a player is inferred from the wiki's example and from the way the framework matches arguments by type; the sources list the player variant separately. If your log shows no player hits, test the `BasePlayer` variant instead (declare only one of them).

### L041 Items and inventory events

- Whether every hook in this lesson exists with an identical signature in Carbon was not checked. Treat Carbon support as "expected, confirm before shipping".

### L042 Building and entity events

- Whether each hook below exists on Carbon with the same signature was not checked in the sources used for this course. Use Carbon's hook reference before depending on one.

### L043 Gathering and crafting events

- Whether each hook in this lesson exists on Carbon with the same signature was not verified in the sources used for this course.
- the sources used for this course could not confirm the exact effect of returning `true` versus `false` from `OnItemCraft` for a player craft: the injected code checks whether the return is a bool, but which value allows is not recorded. This lesson therefore does not use a return from `OnItemCraft`.

### L044 Hook return values and plugin conflicts

- Whether Carbon logs a conflict message, and in what wording, was not checked in the sources used for this course.

### L045 Permission registration

- the sources used for this course did not record whether `[Permission]` can be used in an `Oxide.Plugins` namespace plugin loaded by Carbon; the Carbon docs examples do not say.

### L046 Granting and revoking permissions

- The exact Carbon argument forms for `c.grant`, `c.revoke` and `c.show`, and whether Carbon accepts a player name in place of an id, were not recorded in the sources used for this course. Run each command without arguments on your Carbon server to see its help text.
- Carbon introduced SQLite permission storage in August 2025 and a command `c.migrate_perms_sql` (back: `c.migrate_perms_proto`). The config key `Permissions.PermissionSerialization` defaults to `0`, but which number means SQL is not stated in the sources used for this course. Do not edit permission files by hand; use the commands.

### L047 Permission groups and roles

- The argument forms of `c.group` and `c.usergroup` were not recorded in the sources used for this course. Run each with no arguments on your Carbon server to read its help text before relying on the table's assumption that they mirror Oxide.
- The exact result of `SetGroupParent` when a parent would create a loop (for example A is the parent of B and B the parent of A) was not documented in the sources used for this course. The method returns `bool`; check the result and log it, and do not rely on a particular outcome.

### L048 Administrative commands

- The console commands `ownerid`, `moderatorid` and `users`, and the Oxide command `oxide.plugins`, are not recorded in the sources used for this course (Carbon's `c.plugins` is). They are widely used, but check each one on your own server (type the command without arguments, or consult Facepunch's and Oxide's documentation) before relying on its exact syntax or output.
- Some tutorials check a property such as `player.IsAdmin` to decide who is staff. the sources used for this course behind this course did not confirm that member, so the lessons do not use it. If you want to read it, look it up in your IDE after referencing your server's assemblies, and treat it as a convenience, not a replacement for a named plugin permission.
- Whether `[Permission]`, `[Group]` or `[AuthLevel]` may be used on a plugin declared in `namespace Oxide.Plugins` on Carbon is not confirmed. The source suggests it is possible because both base classes derive from `RustPlugin`, but no one has tested it.

### L049 Console commands and command contexts

- the sources used for this course behind this course confirms that `[ConsoleCommand("name")]` handlers take a `ConsoleSystem.Arg`, and that Carbon documents `arg.ReplyWith(...)`. It does not confirm `arg.Args` (the typed words), `arg.Player()` (the calling player, or null when there is none) or the exact behaviour of `arg.IsAdmin`. The example below uses `arg.Args` and `arg.Player()` because plugins commonly do, but you must confirm both in your IDE against your server's assemblies before relying on them.
- The Carbon documentation table marks `[ProtectedCommand]` with a warning symbol for the F1 console and does not explain the symbol. What `CreateProtectedButton` protects is also unconfirmed. Do not rely on a protected name as a security control; keep the permission check.

### L050 Arguments and input validation

- Whether the chat system keeps a quoted name such as `"Big Bob"` together as one argument is not confirmed. The example therefore asks staff to use a SteamID for names that contain spaces.

### L105 Designing commands: names, help text and conflicts

- What Oxide and Carbon do when two plugins register the same chat or console command name (both run, only one runs, an error is logged) is not documented in the sources reviewed for this course. Test it on a private server before you depend on any behaviour, and design names so the question does not arise.

### L051 Cooldowns and rate limiting

- Whether Carbon destroys a plugin's timers on unload, and what exactly `BypassAdminCooldowns` bypasses, is not confirmed in the sources used for this course. Do not rely on either; clean up your own timer and keep your own bypass permission.

### L052 Complete permission-controlled administration plugin

- `ConsoleSystem.Arg.Args`, `arg.Player()` and `arg.ReplyWith(...)` are not confirmed for Oxide in the sources used for this course (Carbon documents `ReplyWith`). The example treats a null `arg.Player()` as the server console. Confirm that rule for your build before using the plugin on a live server, as described in [Console commands and command contexts](Academy-L049-Console-commands-and-command-contexts).

### L053 JSON fundamentals

- The Newtonsoft documentation listed under Further reading confirms `JsonConvert.SerializeObject(obj, Formatting.Indented)`. `DeserializeObject<T>` is its documented reverse, but its documentation page is not among the sources used for this course. None of those sources say which Newtonsoft.Json version Oxide or Carbon bundle, so very new or very old Newtonsoft features may be missing. The example uses only long-established calls.

### L054 Configuration classes

- Carbon's documentation pages for plugin configuration were not found among the sources used for this course, so that an Oxide-style config class behaves identically on Carbon is an expectation based on the matching class names, not a confirmed statement. Test on a Carbon development server before relying on it.
- Config loading in the source happens during plugin load before `Init()`, while Oxide's lifecycle page recommends reading config in `Loaded()`. This ordering is an open question. The example avoids the problem by reading `config` only inside a hook that runs after the server is up.

### L055 Default configuration generation

- Carbon's own plugin-configuration documentation was not found among the sources used for this course. That Carbon calls `LoadDefaultConfig()` and `SaveConfig()` in the order described for Oxide is an expectation, not a confirmed fact. Test on a Carbon development server.
- Whether Oxide's file watcher reloads a plugin when the plugin itself writes its own config file is not covered by the sources used for this course. If you see a plugin reload itself right after saving, that is the likely reason.

### L056 Reading and saving settings

- Whether editing a plugin's *config file* (as opposed to the plugin source file) reloads the plugin on Carbon was not confirmed. Carbon's documentation describes script watchers for plugin source files. After editing a config file on Carbon, run `c.reload PluginName` rather than relying on automatic reload.
- The signature and behaviour of `OnConfigChanged` appear only in one sentence of Oxide's lifecycle guide, and the hook is missing from Oxide's hook index. This lesson does not use it.
- What the `sync` argument of `WriteObject` changes (blocking versus background writing) is not described in the sources used for this course. The example uses the default.

### L057 Configuration validation

- Carbon's Vault behaviour comes from a single documentation page and was not exercised; read it before relying on it. No Oxide equivalent is confirmed in the sources used for this course, so on Oxide treat a secret in a config file as plain text in that file.
- Whether writing the corrected file from inside `LoadConfig` makes Oxide's file watcher reload the plugin a second time is not covered by the sources used for this course. If you see a double load after a correction, that is the likely cause; the second load finds nothing to fix, so it does not loop.

### L058 Malformed configuration recovery

- What Oxide does with the plugin after it reports a failed config load from `base.LoadConfig()` (continue loading, or mark the plugin failed) is not confirmed by the sources used for this course. The example is written so it works either way, but test it by corrupting a file on a development server.
- Whether Oxide or Carbon restrict plugins from using `System.IO` is an open question. If your server blocks it, the compile step will tell you, and the plugin will have to leave the broken file untouched.
- The example builds the backup path from the relative folder `oxide/config` (or `carbon/configs`), which assumes the server's working directory is the server root. Confirm on your install, or the backup will report that it could not be made, and the file will be left alone.
- `JsonReaderException.LineNumber` and `LinePosition` are standard Newtonsoft.Json members but are not covered by the sources used for this course. Check them in your IDE.

### L059 Persistent player data

- Carbon's source shows that its `DataFileSystem` exposes the same methods as Oxide's, but it is not confirmed that the `OnServerSave` hook fires on Carbon in the same way. Treat saving on `OnServerSave` as an Oxide convention and also save after important changes and in `Unload`, which keeps your data safe either way.
- Saving plugin data on `OnServerSave` and `Unload` is a community convention. Oxide's documentation does not state it as a rule. The hook `OnServerSave` itself is a documented Oxide hook that fires at the start of the server's automatic save.

### L060 Data across server restarts

- Whether Carbon destroys a plugin's timers on unload, and whether `OnServerSave` fires on Carbon, are not confirmed. The example destroys its timer in `Unload` and also saves from several other places so that it does not depend on either.
- Whether `WriteObject` replaces the file atomically (all or nothing) is not stated in the sources read. Assume that a crash in the middle of a write can leave a damaged file. That is why [Persistent player data](Academy-L059-Persistent-player-data) keeps a backup.

### L104 Wipes and data lifetime

- The exact moment `OnNewSave` fires relative to your plugin's load is not documented in the sources read. On a normal boot plugins are loaded before the server finishes starting, so a plugin that is installed should see the hook, but you must not depend on it. That is why the example has a manual command as a fallback.
- How an administrator performs a wipe (which files in the server's identity folder are deleted) is Rust server administration and is not covered by this course. Follow Facepunch's server documentation and your host's instructions. The plugin only reacts to the result.
- The documentation reviewed for this course does not list which game updates change items, prefabs or entity names, so it cannot say what will break after a particular update. The advice below is defensive and general.

### L061 Configuration and data migrations

- Oxide's source shows that `ReadObject<T>` throws on malformed JSON and creates a default file when the file is missing. It does not show whether unknown fields in a JSON file are ignored when reading into a class. This lesson relies on the commonly documented behaviour of the Newtonsoft JSON library, which the data system uses, that unknown properties are skipped by default. Test this with your own files before relying on it.
- Whether `WriteObject` replaces a file atomically is not documented in the sources read. A crash during a write can in principle leave a damaged file, which is a further reason to back up before migrating.

### L062 Localization

- Oxide's Lang source confirms the method names and signatures, but not what `GetMessage` returns when a key is missing in the player's language file. The source shows only that the key itself is returned for an empty key or a missing plugin. Do not rely on an automatic fallback to English for individual missing keys. Keep every key in every language file you ship and test by deleting one.
- It is not confirmed how a newly added language folder becomes known to a running server. This lesson tells you to reload the plugin after adding a file, which is the safe assumption.
- The exact modifiers on the `LoadDefaultMessages` method (`protected override` here, the form used by the official examples) are not confirmed from the base class source. If the compiler complains, compare with the Oxide documentation page on data storage.
- The return type of `lang.GetLanguages(...)` is not confirmed here. The example loops over it with `foreach` and compares each item with text, which works if it is a list of language codes. Confirm the type in your IDE.

### L064 Health, hunger and hydration

- The names of the hunger, hydration, temperature and bleeding values inside `PlayerMetabolism` are not confirmed by the sources used for this course. This lesson therefore shows them only in clearly labelled fragments, never in the complete example.

### L065 Item creation and distribution

- What `CreateByName` returns for an unknown shortname (the lesson assumes `null`), what `GiveItem` returns, and what it does when the inventory is full, are not confirmed by the sources used for this course. The lesson therefore checks for `null`, and shows a full-inventory fallback only as a labelled fragment.

### L066 Inventory management

- A published plugin uses these expressions: `player.inventory.containerMain`, `containerBelt`, `containerWear`, `item.MoveToContainer(container, position, allowStack)`, `player.inventory.Strip()`, `inventory.GetAmount(id)`, `inventory.Take(null, id, amount)`, `ItemManager.FindItemDefinition(...)`, and `item.Drop(player.GetDropPosition(), player.GetDropVelocity())`. The sources used for this course do not confirm: the return types of `MoveToContainer`, `Take` and `Strip`; the parameter types of `FindItemDefinition` (this lesson passes a shortname string); the meaning of the position `-1`; and members such as an item's `amount`, its definition's `shortname`, or a container's item list and capacity. The complete example keeps its unconfirmed assumptions to the ones named here: `FindItemDefinition` taking a shortname, and `itemid` on the result.

### L067 Resource multipliers

- The `amount` member of `Item` is used here as the commonly known number of items in a stack. No source used for this course lists it. Confirm its name, type (this lesson assumes a whole number, `int`) and that it can be set, in your editor. Likewise, the definition of the item (the member that holds its shortname) is not used in the complete example because it was not confirmed; a labelled fragment shows how you would filter by resource once you confirm it.

### L068 Crafting adjustments

- The crafting hooks listed here were read from Oxide's hook data. For `OnItemCraft`, the player-craft patch checks whether the returned value is a `bool`, but the exact difference between returning `true` and `false` was not read. Do not use `OnItemCraft` to cancel crafts; use `CanCraft`, whose bool behaviour is documented.
- How to change the time an order takes is not confirmed. To investigate, reference your server's assemblies in your IDE, put the cursor on `ItemCraftTask`, press F12 to read its fields, and look for time-related members. Test on a copy of your server and expect the progress bar shown to the player may disagree with the real time. Do not publish a speed plugin until you have confirmed the members yourself.

### L069 Spawn and respawn behavior

- When exactly `OnPlayerRespawned` fires relative to a player joining the server for the first time, or relative to waking at a sleeping bag, was not confirmed. Oxide's hook data says only that it is injected in the game's respawn routine. Test on a private server before you rely on it for anything other than a notification.

### L070 Entity ownership and building restrictions

- The commonly used `OwnerID` field of an entity (the id of the player who placed it) is not confirmed by the sources used for this course. The example does not need it. If you use it in exercises, confirm it in your IDE first.
- When `OnNewSave` fires relative to plugin loading at server start was not confirmed. The example therefore also provides an administrator reset command.

### L071 PvE protection

- Whether non-player characters (scientists, for example) are instances of `BasePlayer` in the current game build was not confirmed. The Oxide hook data says the player form of the hook skips non-player characters as *targets*, but says nothing about them as *attackers*. The example treats an attacker without a network connection as not a real player, which is the course's inference; confirm it on a private server before relying on it.

### L072 Configurable reward systems

- The Economics plugin on uMod lists the method names `Balance`, `Deposit`, `SetBalance`, `Transfer` and `Withdraw`. Their parameter types were not read. The fragment in this lesson that calls `Deposit` is a sketch; confirm the arguments on the plugin's own page before using it.

### L073 Rust CUI fundamentals

- The CUI source files and the Oxide basic-CUI guide were read for this course; no server was run. All code here is source-reviewed only: not compiled, not executed, not runtime-qualified. Facepunch changes the client and the game between monthly updates, so a layout that looks right today can need adjusting later.
- The exact spelling and ordering of the JSON keys was not checked for this course. Compare your own output with what you read here instead of expecting a particular layout.

### L074 First interface panel

- What the client does when two elements with the same name are added was not checked for this course. The example destroys any old copy before adding a new one so it never has to find out. The exact effect of `CursorEnabled` was also not fully checked; the guide describes the cursor component as the thing that lets players click buttons.
- Whether destroying a parent element also removes its children is client behaviour that was not checked in source for this course. The examples in this module rely on the common behaviour that children go with their parent. If a child remains on your client, destroy it by name as well.
- None of this has been run. If something looks different on your server (position, sizes, colours), the code is the reference; adjust the numbers.

### L075 Labels, colors and typography

- The source shows that `Font` is a string but does not list valid font names, so the example leaves the font at its default. It is also not known from the sources used here whether text in the interface understands markup tags such as bold or color tags, so the example never relies on markup and the cleaning helper removes angle brackets from player text to be safe.

### L076 Buttons and callbacks

- `arg.Args` (the words after the command name, expected to be `null` or a string array) and `arg.Player()` (the calling player) are expected to exist but were not confirmed against the game's `ConsoleSystem.Arg`. The example null-checks both. Confirm them in your IDE before using them in production.

### L077 Anchors, offsets and screen scaling

- The CUI source shows that the four fields are strings of space-separated numbers, but the sources used here do not describe pixel units. The explanation of offsets in this lesson follows Unity's rectangle behaviour, on which the game's interface is built. They also do not say whether a parent layer other than `Overlay` or `OverlayNonScaled` behaves as you would expect, so test other layers yourself. Test on at least two resolutions and two interface-scale settings.
- Whether destroying a parent element also removes its children is client behaviour that was not checked in source for this course. The examples rely on the common behaviour (children go with their parent). If a child remains on your client, destroy it by name as well.
- The sizes assume pixel units as described above. If the box looks larger or smaller than 600 by 400, the cause is the layer's scaling, not an error in your code.

### L078 Interface updates and cleanup

- What happens to a player's open interface when the player dies, respawns or changes server was not checked for this course. The hook `OnPlayerRespawned` exists (see the Oxide hooks index), so a plugin can react, but test what you see on a real client.
- `CuiElementContainer.Add` accepts a `destroyUi` argument, and `CuiElement` has `DestroyUi` and `Update` members. They appear in the CUI source, but their behaviour was not checked. A likely use is `container.Add(label, FrameName, ValueName, ValueName)` to replace an element in one message instead of destroying it first. Do not rely on it without testing; the destroy-then-add approach used here is certain to use only confirmed calls.

### L079 Complete interactive player menu

- It was not checked what the client does when a player presses the Escape key while a cursor-enabled panel is open, or what happens to the interface after death. Test on a real client. The plugin's callbacks are written so that a stale record cannot cause harm.
- Whether destroying the root also removes the children is client behaviour that was not checked in source for this course. The example relies on the common behaviour; if children remain on your client, destroy them by name.
- The layout numbers are untested. If text is cut off or tabs overlap on your client, adjust the pixel values; the structure is what the lesson teaches.

### L080 Plugin dependencies

- Whether Carbon reads the `// Requires:` comment was not found in the Carbon source. Carbon's `Plugin` class has a `Requires` member, but no parser for the comment was located. On Carbon, do not rely on the comment alone; keep your own null checks.
- Oxide's own code subscribes to plugin-loaded and plugin-unloaded events to set and clear references, and the hook documentation lists `OnPluginLoaded(Plugin)` and `OnPluginUnloaded(Plugin)`. The source review did not confirm in what order a plugin's own handler runs relative to the reference update. This lesson therefore never assumes the field is already set inside those handlers.

### L081 Inter-plugin communication

- What `Plugin.Call` returns when the named method does not exist on the target plugin was not read in the source. Treat the answer as possibly null every time. Also, `Call<T>` is documented to convert the answer with `Convert.ChangeType`; this lesson avoids it because converting a null answer to a number is likely to throw. Confirm both in your IDE or by reading `Plugin.cs` before relying on them.
- Whether Carbon delivers a custom hook fired through `Interface.CallHook` to every plugin exactly as Oxide does was not confirmed in the Carbon source read. Test custom hooks on both frameworks if you ship to both.
- The source review noted a spelling question (`Interface.CallHook` versus `Interface.Oxide.CallHook`). Use `Interface.CallHook` as Oxide's own source does, and let your IDE confirm the overload you use.

### L082 Reusable plugin APIs

- The source review did not read how `Plugin.Call` finds its target method. The documentation describes calling a plugin's public methods, so this lesson makes API methods `public`. Whether non-public methods are also reachable, and whether Carbon dispatches in the same way, is not established. Do not rely on either.
- Whether Carbon fires `OnServerSave`, and whether Carbon destroys a plugin's timers when the plugin unloads, was not confirmed in the Carbon source read. The example therefore saves from three places (a timer, `OnServerSave` and `Unload()`), so the data is still written if one of them is missing on Carbon.

### L083 Timers and scheduled tasks

- Whether Carbon destroys a plugin's timers when the plugin unloads was not located in the Carbon source, and `Once` may return null when the plugin is not valid. Always destroy timers yourself in `Unload()` if the plugin must also run on Carbon, and never assume a handle is non-null.
- The example declares its handles with the Oxide type name `Timer`. Whether `Timer` as a field type compiles unchanged on Carbon (where the library type is `TimerInstance`) was not confirmed. If you target both, test it on Carbon or confirm the type name in your IDE.
- The Oxide documentation says `Repeat` with 0 repetitions behaves like a continuous timer, but the core library code was not read. Prefer `Every` for a repeating job and a positive number for `Repeat`.

### L084 Coroutines and asynchronous operations

- `ServerMgr.Instance.StartCoroutine(...)` and `InvokeRepeating` are used by some plugin authors, but the Oxide documentation read does not mention either, so this lesson does not teach them. To confirm that a way to start a coroutine exists in your build, follow the check list in the section on coroutines below.
- Whether a `NextFrame` callback that was queued before a plugin unloaded still runs afterwards was not read in the source. The example therefore uses an `unloading` flag and ignores any late callback.
- The rule "do not touch game objects from another thread" is general Unity guidance and the Academy's safe assumption. It is not stated in the Oxide or Carbon pages read. The example never leaves the main thread.

### L085 HTTP requests and external APIs

- The source review covers the Oxide `develop` branch. Whether released builds behave exactly the same (in particular the certificate behaviour described under Security considerations) was not checked. The Carbon `EnqueueAsync` signature was not read, and neither was Carbon's certificate handling, nor on which thread Carbon runs `Enqueue` callbacks. Treat the main-thread and certificate statements below as Oxide facts and check them on Carbon before relying on them.

### L086 Discord webhook integrations

- The source review did not confirm whether Discord requires a `Content-Type: application/json` header on the call or what status the `wait` mode returns. The example sends the header, which is normal for JSON, and does not use `wait`. Check the Discord page before relying on either detail.
- Whether Carbon cancels a plugin's timers when it unloads was not confirmed, and neither was whether the Oxide handle type `Timer` compiles as a field type on Carbon (where the library type is called `TimerInstance`). The example destroys its own timer in `Unload` so it does not depend on either framework doing it; confirm the type name in your IDE if you target Carbon.
- Discord's mention-suppression options for messages were not reviewed, so the example removes the `@` character from player names itself.

### L087 Database integration

- Whether the SQLite and MySQL extensions are part of the default Oxide or Carbon bundle was not confirmed. The Oxide docs call them "extensions" but do not say they are installed by default. Before relying on them, search your server folder for the extension files (see Step 2) and read the extension repositories. If the extension is missing, the plugin will not compile or load.
- The exact type of the `Query` callback parameter, the thread on which database callbacks run, and the .NET types of returned values (whole numbers may arrive as `long` or `int`) were not read. The example is written so that none of these details matter: it converts values with `Convert`, catches errors and never keeps game objects across a callback longer than needed.
- The "never concatenate player input into SQL" rule is an inference. The Oxide documentation always passes values as separate placeholder arguments but does not warn about injection in so many words. It is nevertheless standard, essential practice.

### L088 Carbon-specific features and compatibility

- Whether `[Permission]`, `[Group]`, `[AuthLevel]` and `[Cooldown]` work in a plugin that uses the `Oxide.Plugins` namespace on Carbon was not confirmed. Both base classes derive from `RustPlugin`, which suggests yes, but the docs examples all use `CarbonPlugin`.
- Carbon's docs show first-plugin examples without `using` lines, which suggests Carbon adds some usings automatically; the exact list was not read. The example below follows the docs and uses none. If your IDE or compiler complains, add the usings your project needs.
- The generated Carbon hook list (`carbonmod.gg/references/hooks/`) and command reference cannot be read as plain text, so no Carbon-only hook signature is taught here. Check the live pages before using any hook that is not an ordinary Oxide hook. Whether a hook behaves identically on both frameworks is not documented in one place.
- The namespace of `Vault.Protected` and the way entries are stored (commands `c.vault`, `c.vault_add`, `c.vault_remove` appear in the docs) were not read in source. Read Carbon's Vault page before using it. The fragment above only mirrors the docs' description.

### L089 Compiler errors

- the exact layout of the lines Oxide and Carbon print for a failed compile was not confirmed in the sources the Academy reviewed. The examples below labelled "illustrative" show the general shape of a Roslyn message only. Your console will show the real text for your version.
- whether a given newer C# feature compiles and runs on your server depends on the compiler version your Oxide or Carbon build ships and on the Mono runtime, which is the .NET Framework 4.x (`net48`) profile. The Academy teaches conservative C# for that reason. That advice is the Academy's own inference, not a published rule of Oxide or Carbon.

### L090 Runtime exceptions

- the exact layout of an exception entry in the Oxide console and log, and whether line numbers appear in stack traces, were not confirmed in the sources the Academy reviewed. Oxide's compiler builds in Debug or Release mode depending on whether a debugger is attached, which may affect line information. The examples below show the shape of a .NET exception only and are labelled illustrative.

### L106 Manual test plans and bug reports

- whether `c.show user <name>` accepts exactly the same arguments as Oxide's `oxide.show user <name>` is not recorded in the documentation reviewed; check the printed help on your Carbon build.
- the documentation reviewed names no Rust-specific automated test framework for plugins, so this lesson does not teach one. Also, nothing in this lesson has been executed on a server; it describes a method.

### L091 Hook debugging and plugin conflicts

- whether Carbon logs a hook-conflict message like Oxide's, or a hook timing warning, was not confirmed. Do not assume Carbon prints either. Verify on your build.
- the hook names in the examples (`OnPlayerConnected`, `OnPlayerDisconnected`, `CanWearItem`) are taken from the Academy's hook reference. Game members such as `BasePlayer`, `Item` and `PlayerInventory` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.
- the profiler's commands, its output, how to start or stop it, or its performance overhead were not confirmed. Read Carbon's Profiler documentation page before relying on it, and do not assume it can measure a single plugin's hook cost until you have confirmed that on your build.

### L095 Backups, rollback and safe updates

- The sources the Academy read do not give the folder layout of an Ubuntu installation made by the installer. The Windows documentation names `game\oxide` and `game\carbon`. For Ubuntu, use the paths in your own platform guide, and substitute them for `<server folder>` below. Which files Carbon stores where was read from its source and documentation and was not checked on a running server.

### L096 Semantic versioning and changelogs

- The exact uMod and Oxide behaviour for a version with a hyphen suffix (for example `1.0.0-beta.1`) was not tested. The uMod style-guide statement about beta labels and the Oxide source warning for non-`major.minor.patch` versions are what those sources record.

### L097 Licensing and intellectual property

- uMod's terms of service, as the Academy read them, state no licence grant from authors to uMod and say nothing about ownership of submissions. The page text may be incomplete. A search snippet of older uMod documentation says authors must submit their own work or have the original authors' express permission, but that line was not on the page we could read. Read the current uMod terms and approval guide before you submit.

### L098 Packaging and documentation

- Carbon's handling of `// Requires:` comments was not confirmed by the sources the Academy read, and Carbon's implicit `using` list for plugins was not read directly. For a plugin meant for both frameworks, write explicit `using` lines and test the dependency behaviour on both.

### L099 Publishing free and commercial plugins

- Whether "for Rust" may appear in a product title was not settled by the Facepunch pages. They say nothing specific about the Rust name or logo. A cautious approach is to describe the plugin by function and add the unofficial sentence. Facepunch lists a legal contact address on the pages for questions.
- The `OnServerSave` hook is documented for Oxide. Whether Carbon fires it was not confirmed. The example also saves in `Unload`, so data is written when the plugin unloads or reloads even if Carbon does not call `OnServerSave`.

### L100 Maintaining compatibility after Rust updates

- For Rust, Oxide also defines further symbols (`RUST` is expected, as is a branch form such as `RUST_PUBLIC` and versioned forms), but the exact spellings were inferred from source code and not checked on a server. Read your own server's compiler log before you depend on any symbol other than `OXIDE`.
- The grammar of Carbon's dated protocol symbols is described with examples that carry dates. Read the current conditionals page before you use one, and do not copy the example names from this lesson. When exactly `STAGING` is defined was not confirmed.
- The `+force_install_dir` and `+login anonymous` parts are standard SteamCMD usage and were not re-checked here. The Facepunch wiki page in Further reading documents the `+app_update 258550 -beta staging` part. The Facepunch wiki says no Steam account is needed to run the server.

### L107 Support, issue tracking and community etiquette

- The `CARBON` and `OXIDE` compile symbols come from the compiler documentation and source of each framework. They were not confirmed on a running server. If the report says "unknown framework", the symbol was not defined on your build: check your framework's compiler settings and do not rely on the label.

## Projects

### P01 Hello World

- Unverified assumptions that matter here: that `BasePlayer.displayName`, `BasePlayer.UserIDString` and `BasePlayer.ChatMessage` exist with these names in the current Rust build (they are game members; confirm them in your IDE after referencing your server's assemblies); that Carbon accepts `[ChatCommand]` handlers with this signature exactly as Oxide does; and that the permission prefix rule behaves the same on Carbon.

### P02 Server information

- Unverified assumptions that matter here: `ConVar.Server.hostname` (a string) and `ConVar.Server.maxplayers` (an int) exist and are readable; `BasePlayer.activePlayerList` exposes a `Count` property; `Time.realtimeSinceStartup` is available in the plugin's references; `BasePlayer.ChatMessage` exists; Carbon exposes the same members.

### P03 Welcome messages

- Unverified assumptions that matter here: `OnPlayerConnected(BasePlayer)` is documented for Oxide, but its firing time relative to the client finishing loading is not documented; `BasePlayer.IsConnected`, `displayName`, `UserIDString`, `ChatMessage` and `activePlayerList` are game members to confirm in your IDE; Carbon's behaviour for `Config.ReadObject`, `ObjectCreationHandling.Replace` and timers on unload is not verified by this project.

### P04 Server rules

- Unverified assumptions that matter here: `BasePlayer.ChatMessage` exists and shows a multi-line string correctly; the config API (`Config.ReadObject`, `WriteObject`, `LoadDefaultConfig`) behaves on Carbon as documented for Oxide; `ObjectCreationHandling.Replace` is honoured by the bundled Newtonsoft.Json version.

### P05 Discord information

- Unverified assumptions that matter here: `BasePlayer.ChatMessage` exists with this name; the config API behaves on Carbon as documented for Oxide; how the game client displays a URL in chat.

### P16 Resource multipliers

- Unverified assumptions that matter here: that changing `item.amount` inside `OnDispenserGather` before returning null makes the game give the changed amount (the Oxide hook documentation say the item already exists); the members `Item.info.shortname` and `Item.amount`; `ItemManager.FindItemDefinition(string)`; `BasePlayer.ChatMessage` and `BasePlayer.userID`; that Carbon fires `OnDispenserGather` and `OnDispenserBonus` with the same arguments (the Oxide docs do not mark Carbon equivalents).

### P17 Crafting speed control

- Unverified assumptions that matter here: `ItemCrafter.owner`; `ItemBlueprint.targetItem.shortname`; `ItemManager.FindItemDefinition`; `BasePlayer.ChatMessage`, `IsConnected` and `userID`; which `CanCraft` form fires for which kind of craft; and that Carbon calls `CanCraft` identically (Oxide docs do not mark Carbon equivalents).

### P18 Building restrictions

- Unverified assumptions that matter here: `Planner.GetOwnerPlayer()`; `BasePlayer.ChatMessage`, `userID`, `UserIDString`, `displayName`; that `OnEntityBuilt` fires once per placed piece; when `OnNewSave` fires relative to plugin load; and that Carbon fires `CanBuild`, `OnEntityBuilt` and `OnNewSave` with the same arguments (Oxide docs do not mark Carbon equivalents).

### P19 Item blacklists

- Unverified assumptions that matter here: `ItemCrafter.owner`; `PlayerInventory.baseEntity`; `ItemBlueprint.targetItem.shortname`; `Item.info.shortname`; `ItemManager.FindItemDefinition`; `BasePlayer.ChatMessage` and `IsConnected`; the exact `CanMoveItem` parameter types on your Rust build; and that Carbon fires `CanCraft` and `CanMoveItem` identically.

### P20 Player reports

- Unverified assumptions that matter here: `BasePlayer.ChatMessage`, `displayName`, `userID`, `UserIDString` and `IsConnected`; `BasePlayer.activePlayerList` enumeration (named in the sources used for this project); that chat command arguments arrive split on spaces as the lessons assume; the JSON serialization of `DateTime` and `null` by the data file system; and Carbon's `OnServerSave`, command and data behaviour.



---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
