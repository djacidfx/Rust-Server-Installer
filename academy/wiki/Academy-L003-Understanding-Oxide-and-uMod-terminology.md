[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L003 Understanding Oxide and uMod terminology

| | |
| --- | --- |
| Module | 1 · Introduction to Rust modding |
| Level | Beginner |
| Time | About 25 minutes |
| Framework | Oxide |

**What you will learn**

- Say what Oxide is and what uMod means as a website, a plugin directory and a separate framework
- Summarise the history that explains why both names appear on Rust modding pages
- Recognise an Oxide-style plugin header and tell it apart from a uMod-framework or Carbon-native header
- Explain why the namespace uMod.Plugins is rejected by Oxide and which namespace to use instead
- Choose between RustPlugin and CovalencePlugin for a Rust-only plugin

**Before you start**

- [L001 What is a Rust server plugin?](Academy-L001-What-is-a-Rust-server-plugin)
- [L002 Vanilla versus modded servers](Academy-L002-Vanilla-versus-modded-servers)


## In plain English

If you search for Rust plugins you will see the words **Oxide** and **uMod** used almost interchangeably, sometimes in the same sentence. Beginners often copy code from the wrong place because of that, and the framework then refuses to load it. This lesson sorts the names out.

The short version, which the rest of the lesson backs up:

- **Oxide** is the modding framework that this course uses. It is the program installed on the server that loads plugins. Its documentation is at `docs.oxidemod.com` and its code is in the `OxideMod` organisation on GitHub.
- **uMod** is a name with three different meanings that people mix up. It is the **website** `umod.org`, where plugins are listed and downloaded and where there are community forums. It is also the **plugin directory** on that website. And it was the name of a **separate framework project** (a new design for a modding framework) that has its own guides, its own base class and its own namespace. Those guides state plainly "This guide is for uMod, not Oxide."
- **Oxide plugins**, the ones for Rust servers, use a namespace called `Oxide.Plugins`. A plugin that uses `uMod.Plugins` is not an Oxide plugin, and Oxide rejects it.

A **namespace**, to repeat the term from L001, is a named box around code that keeps names from clashing. In C# it is written as the word `namespace` followed by the box's name. Oxide looks inside plugin files for the box name, and it treats the name as a label that says which framework the file was written for.

### A short history

All of the history below comes from the uMod website's own history page, except where a different source is named.

1. **2013.** Oxide begins as a modding framework for Rust. It is written by one developer and plugins are written in the Lua language.
2. **2014.** The project becomes open source ("Oxide 2") and moves mostly to C#.
3. **2016.** Plugins in Lua, Python and JavaScript are deprecated (marked as going away) in favour of C# only.
4. **2017.** The plugin ecosystem moves to a new home and the project is rebranded **uMod** (uMod.org version 1).
5. **2018.** Development starts on uMod.org version 2, a redesigned framework.

What happened next is less clearly documented. A staff post on a uMod forum thread says that the "uMod project" (the new framework) is probably never going to happen, that Oxide is still actively developed and updated with each Rust update, and that a new site would replace the old one to reduce confusion. The page shows the post's date only as "1 year ago", and no official, dated announcement was found. Treat this as a community statement, not a formal announcement.

> **Note:** The practical conclusion needs no certainty about the history. For a Rust server today, the framework to learn is Oxide (or Carbon, in [L004](Academy-L004-Understanding-Carbon)), its plugins use `namespace Oxide.Plugins`, and its current source code is on GitHub under `OxideMod`.

### The vocabulary table

| Term | What it means | Where you will meet it |
| --- | --- | --- |
| **Oxide** | The modding framework for Rust that this course teaches | `docs.oxidemod.com`, `github.com/OxideMod`, the `oxide` folder on your server |
| **Oxide.Rust** | The part of Oxide that knows about Rust (the game extension); it provides the base class `RustPlugin` and Rust hooks | The GitHub repository `Oxide.Rust`, the file `Oxide.Rust.dll` |
| **Oxide.Core** | The part of Oxide that is the same for every game: plugin loading, permissions, timers, data files | The GitHub repository `Oxide.Core` |
| **Oxide.CSharp** and **Oxide.Compiler** | The pieces that read your `.cs` file and compile it. The compiler is a separate program using Microsoft's Roslyn compiler | Compile errors in the console and in log files |
| **uMod (the website)** | The site `umod.org` with plugin pages, forums and guides | Plugin downloads, forum threads |
| **uMod (the framework)** | A separate framework project with its own API: namespace `uMod.Plugins`, base class `Plugin`, logging with `Logger.Info`, a `umod` directory | Guides at `umod.org/guides` |
| **RustPlugin** | The Rust-specific base class that Oxide plugins for Rust extend | The class line of nearly every Rust plugin in this course |
| **CovalencePlugin** | The game-agnostic base class built on Covalence | Plugins meant to run on several games |
| **Covalence** | A cross-game layer: players are objects of type `IPlayer` rather than the Rust-specific `BasePlayer` | Plugins using `[Command]` and `[Permission]` attributes |
| **Extension** | A larger addition at framework level, for example a Discord or RustEdit extension | Explained in [L005](Academy-L005-Plugins-versus-extensions-versus-client-modifications) |
| **Plugin** | One `.cs` file with one main class | Your `oxide/plugins` folder |

### The two base classes

A **base class** is an existing class that a new class builds on, inheriting everything the base class provides. The Oxide glossary defines `RustPlugin` as the Rust-specific base class that exposes Rust hooks, and `CovalencePlugin` as the game-agnostic base class. Both are built on a shared class called `CSharpPlugin`. For a plugin that only ever runs on Rust, the Academy uses `RustPlugin`, because it gives direct access to `BasePlayer` (the game's own player object) and to Rust hooks. This choice is the Academy's recommendation, not an official rule. `CovalencePlugin` is the right choice only when the same plugin must also run on other games.

## Compatibility and framework notes

This lesson targets **Oxide** and explains uMod. Carbon appears only as a comparison.

| | Oxide-style (this course) | uMod framework | Carbon-native |
| --- | --- | --- | --- |
| Namespace | `Oxide.Plugins` | `uMod.Plugins` | `Carbon.Plugins` |
| Base class | `RustPlugin` (or `CovalencePlugin`) | `Plugin` | `CarbonPlugin` |
| Log a line | `Puts("...")` | `Logger.Info("...")` | `Puts("...")` |
| Accepted by Oxide? | Yes | No: rejected | No (not an Oxide class) |
| Accepted by Carbon? | Yes, described by Carbon as the common case | Not confirmed | Yes |
| Folder | `oxide/plugins` | a `umod` directory | `carbon/plugins` |

> **Compatibility:** The Oxide docs mention that plugins may sit in `umod/plugins` "on some installations". That is a folder name on an Oxide server, not a different namespace. Do not read it as meaning that uMod-framework plugins load on Oxide.

Two details about the namespace line itself:

- The official Oxide tutorial writes `namespace Oxide.Plugins;` with a semicolon (a "file-scoped" namespace), while the loader reads the file line by line looking for particular text. Whether the semicolon form passes every loader check is unconfirmed. The Academy therefore always writes the older **block form**, `namespace Oxide.Plugins` followed by braces around the whole file.
- The loader facts in this lesson come from the `develop` branch of the Oxide source on GitHub. A release you run may be older or newer.

> **Unverified:** The facts about the loader come from reading Oxide.CSharp's source on its `develop` branch, not from running a server. The error text below is quoted from that source and may differ in your version.

## Step by step

In these steps you learn to **read the dialect** of any plugin file before you put it on a server. It takes a minute and prevents most terminology mistakes.

1. **Open the file in a plain text editor.** Do not copy it into the plugins folder first.

2. **Find the namespace line.** It should be near the top, after any lines beginning `using`. Read it exactly.

3. **Classify it with this rule.**

- `namespace Oxide.Plugins` means an Oxide-style plugin. Continue to step 4.
- `namespace uMod.Plugins` means the file was written for the uMod framework. Oxide will not load it. Do not put it in `oxide/plugins`.
- `namespace Carbon.Plugins` means a Carbon-native plugin. It needs Carbon and will not load on Oxide. See L004.

4. **Find the class line.** It starts with `public class`, then the plugin name, a colon and a base class. The base class should be `RustPlugin` (or `CovalencePlugin`). If it is `Plugin` on its own, that points to the uMod framework. If it is `CarbonPlugin`, it is Carbon-native.

5. **Check the logging call.** `Puts(` is used by Oxide-style plugins (and works on Carbon). `Logger.Info(` indicates the uMod framework.

6. **Search a whole folder in one go.** If you inherited a folder of plugins, list any that use the rejected namespace.

On Windows (PowerShell), from the server root:

```powershell
Select-String -Path .\oxide\plugins\*.cs -Pattern 'namespace uMod.Plugins' -SimpleMatch
```

On Ubuntu (bash), from the server root:

```bash
grep -n "namespace uMod.Plugins" oxide/plugins/*.cs
```

Any match is a file that Oxide will refuse. If the search finds nothing, the output is empty and nothing is wrong on this point.

7. **Check where you are reading guides.** Before copying a code sample from a web page, look at the address and the heading. Pages under `docs.oxidemod.com` document Oxide. Pages under `umod.org/guides` document the uMod framework, and one of them says outright that it is not for Oxide. If the page does not say which framework it is for, treat the sample as unverified until you have read the namespace and base class.

8. **Write down the dialect in your notes** for each plugin you adopt: Oxide-style, Carbon-native, or not usable. You will use the same habit in [L006](Academy-L006-Planning-your-first-plugin) when you plan your own plugin.

## Complete example

This is a conceptual lesson, so the worked example is a **dialect reading exercise** with four plugin headers. Each is shown as plain text. They are headers only, not runnable plugins, and the names are made up.

```text
--- Header A ---
namespace Oxide.Plugins
{
    [Info("StarterKit", "WildCat Studio", "1.0.0")]
    public class StarterKit : RustPlugin
    {
        // ...
    }
}

--- Header B ---
namespace uMod.Plugins
{
    public class StarterKit : Plugin
    {
        // uses Logger.Info("...") to write to the log
    }
}

--- Header C ---
namespace Carbon.Plugins
{
    [Info("StarterKit", "WildCat Studio", "1.0.0")]
    public class StarterKit : CarbonPlugin
    {
        // ...
    }
}

--- Header D ---
namespace Oxide.Plugins;

[Info("StarterKit", "WildCat Studio", "1.0.0")]
public class StarterKit : RustPlugin
{
    // ...
}
```

Classify each one. The table below is the answer key; try to fill in your own first.

| Header | Dialect | Loads on Oxide? | Loads on Carbon? |
| --- | --- | --- | --- |
| A | Oxide-style, block namespace | Yes (the course form) | Yes, according to Carbon's own claim |
| B | uMod framework | No: rejected with "is a uMod plugin, not an Oxide plugin" | Not confirmed |
| C | Carbon-native | No | Yes |
| D | Oxide-style, file-scoped namespace | Unconfirmed: the official tutorial uses it, but whether the line scan accepts it is not verified | Carbon's own docs use this form for Oxide-style plugins |

## How the code works

Nothing here runs as a program, so this section explains the reasoning behind the answer key.

**Header A** is the form every Academy plugin uses. The namespace line contains the exact text `namespace Oxide.Plugins`. The class line is on one line and ends in a base type whose name ends with `Plugin`, which is what the loader's pattern for the main class requires.

**Header B** fails at the first check. In the Oxide.CSharp source, a constant holds the text `namespace Oxide.Plugins` and another holds `namespace uMod.Plugins`. When the compiler reads a plugin file line by line and one line contains the second text, it logs that the file is a uMod plugin and not an Oxide plugin, records a compiler error and removes the plugin. A consequence of "a line contains" is that even a **comment** that mentions `namespace uMod.Plugins` may be enough to trip the check. That consequence is inferred from the wording and has not been tested, so do not keep that text anywhere in an Oxide plugin, comments included.

**Header C** is not wrong in itself. `CarbonPlugin` and the `Carbon.Plugins` namespace belong to Carbon. In Carbon's source, `CarbonPlugin` is a class that extends `RustPlugin` and adds a few helpers. Oxide has no such class, so on Oxide the file cannot compile.

**Header D** is the interesting one. Newer C# allows a "file-scoped" namespace that ends in a semicolon and covers the whole file without braces. The official Oxide tutorial uses it. Because the loader scans for text, and that scan has not been confirmed against this form, the Academy treats the block form as the safe choice. On a server of your own you can find out whether D loads, but until then do not teach or publish it as certain.

The `[Info("StarterKit", "WildCat Studio", "1.0.0")]` line deserves a word. An **attribute** is a label in square brackets placed above a class or method. `Info` carries three pieces of text: the title, the author and the version. Oxide's source warns when the version is not three numbers separated by dots, and fails to load the plugin with "Info attribute missing" when the line is absent.

## Expected behavior

- A plugin with Header A, placed in `oxide/plugins` with a correct file name, should be compiled and loaded. The console should show the load message with the plugin's title and version.
- A plugin with Header B placed in `oxide/plugins` should not load. You should see an error that names the file and says it is a uMod plugin, not an Oxide plugin.
- A plugin with Header C should fail to compile on Oxide, with errors about the unknown name `CarbonPlugin` or the namespace.
- The search commands in step 6 should print a file name and line number for each file that contains the rejected text, and nothing otherwise.

These are expectations from source reading. Nothing was run to produce them.

## Common mistakes

- **Copying a sample from `umod.org/guides` into an Oxide plugin.** Those guides describe the uMod framework: `uMod.Plugins`, base class `Plugin`, `Logger.Info`. The mistake shows up as the "is a uMod plugin, not an Oxide plugin" error.
- **Assuming "uMod" always means the framework.** On a plugin download page it usually means the website. The plugin itself may well be an Oxide plugin.
- **Changing only the namespace of a uMod-framework file.** Swapping `uMod.Plugins` for `Oxide.Plugins` does not make the rest of the file valid. The base class, the logging calls and other API calls differ too.
- **Mixing a Carbon-native header with Oxide.** `Carbon.Plugins` plus `CarbonPlugin` only works on Carbon.
- **Leaving the rejected text in a comment.** Because the loader scans lines for text, avoid it.
- **Expecting the docs to cover every API.** The Oxide docs do not document every library, and none document the game's own types such as `BasePlayer`. Those are read from the game's assemblies; see L023.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Error: the file is a uMod plugin, not an Oxide plugin | The file contains `namespace uMod.Plugins` (possibly in a comment) | Find a version written for Oxide, or rewrite it deliberately; do not only rename the namespace |
| `CarbonPlugin` not found | Carbon-native plugin on an Oxide server | Use an Oxide-style version, or run Carbon |
| Plugin is on a uMod page but will not load | It targets the uMod framework, or a different game | Read the plugin page and its namespace before downloading |
| Docs example does not compile | The page was for a different framework | Check the page's address and heading; compare namespace and base class |
| Plugin in `umod/plugins` is not loaded | The server reads a different folder | Check which plugins folder your installation uses |

## Security considerations

Terminology mistakes become security mistakes in three ways.

- **Downloading from an unofficial source.** Use the official places: `docs.oxidemod.com` and the Oxide.Rust releases on GitHub for the framework, and `umod.org` for plugin pages. The Oxide install guide tells owners to download from the Oxide.Rust releases. A look-alike site or a "cracked" bundle can hide anything in a file you then run with full server trust.
- **Trusting a plugin because of the label.** A page that says "uMod approved" is saying something about a review process, not guaranteeing safety. The uMod approval guide needs two passing reviews from two different reviewers, a permissible open-source licence, and it rules out `System.Reflection`, but it is not confirmed whether those rules are applied to Oxide plugins on the site. Read the code yourself.
- **Compiler references.** Oxide's source shows that a plugin can declare extra assemblies to reference with a comment line. A file that pulls in unexpected references is a signal to read it more carefully.

The naive approach is "copy whatever compiles". The safer approach is to read the header, the references and any web requests before the file ever reaches your plugins folder, and to keep a record of where each plugin came from.

## Performance considerations

- **Compilation happens on the server.** Each save of a plugin file triggers a recompile of that plugin on the running server. Oxide's compiler is a separate process, and the Oxide configuration has an option for shutting it down when idle (`IdleShutdown`, default true, with an `IdleTimeout` of 60). A first compile after an idle period may therefore take longer than the next one. That is an inference from the options, not a measured result.
- **A rejected plugin costs almost nothing at run time,** because it never loads. The cost is your time and the log noise from repeated failed attempts, so fix the cause once rather than re-saving.
- **Subscribing to hooks is the real runtime cost,** whichever dialect you use. A plugin that is accepted by the loader but answers a hook that fires every frame is much more expensive than a rejected one.

## Practice exercises

1. **Say it.** Write three sentences: one for uMod the website, one for uMod the framework, and one for Oxide.
2. **Classify.** For the four headers in the Complete example, write the framework, the base class and whether the Oxide loader accepts it, without looking at the answer key.
3. **Find the bad ones.** Pretend a folder contains three files. Write the PowerShell command and the bash command that would list which of them contain the rejected namespace.
4. **Spot the page.** You find a guide page that shows `Logger.Info("Hello")` inside a class that extends `Plugin`. Name the framework it was written for and say whether you would copy it into an Oxide server.
5. **Plan a conversion.** A friend gives you a file that begins `namespace uMod.Plugins`. List at least four things you would have to check or change, other than the namespace line, before you could even try it on Oxide, and say why renaming alone is not enough.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Example: uMod the website is `umod.org`, where plugins are listed and downloaded and where the forums are. uMod the framework was a separate project with its own API (`uMod.Plugins`, base class `Plugin`). Oxide is the Rust modding framework that loads plugins whose namespace is `Oxide.Plugins`.

</details>


<details>
<summary>Solution 2</summary>

A: Oxide-style, `RustPlugin`, accepted. B: uMod framework, base class `Plugin`, rejected. C: Carbon-native, `CarbonPlugin`, not valid on Oxide. D: Oxide-style with a file-scoped namespace, `RustPlugin`; whether Oxide accepts it is unconfirmed, so the safe form is A.

</details>


<details>
<summary>Solution 3</summary>

PowerShell: `Select-String -Path .\oxide\plugins\*.cs -Pattern 'namespace uMod.Plugins' -SimpleMatch`. Bash: `grep -n "namespace uMod.Plugins" oxide/plugins/*.cs`. Each prints the file name and line of any match.

</details>


<details>
<summary>Solution 4</summary>

It was written for the uMod framework (namespace `uMod.Plugins`, base class `Plugin`, `Logger.Info`). Do not copy it into an Oxide plugin: the Oxide equivalent uses `RustPlugin` and `Puts("Hello")`, and the namespace is `Oxide.Plugins`.

</details>


<details>
<summary>Solution 5</summary>

Check the base class (`Plugin` versus `RustPlugin`), logging calls (`Logger.Info` versus `Puts`), how commands and permissions are declared, how config and data are loaded, any other uMod-only API calls, and the folder it expects. Renaming the namespace alone leaves calls to API members that Oxide does not have, so the file would fail to compile or would behave unexpectedly. Also check the licence before changing someone else's file.

</details>


## Knowledge check

**Question:** Which namespace does an Oxide plugin for Rust use in this course?

- `uMod.Plugins`
- `Oxide.Plugins`
- `Carbon.Plugins`
- `Rust.Plugins`

<details>
<summary>Show the answer</summary>

**Answer:** `Oxide.Plugins`

The Oxide loader looks for `namespace Oxide.Plugins` and rejects `namespace uMod.Plugins`.

</details>


**Question:** What is the best description of "uMod" on a plugin download page?

- A game server host
- The website and plugin directory at umod.org (it is also the name of a separate framework project)
- The compiler Oxide uses
- A Rust console command

<details>
<summary>Show the answer</summary>

**Answer:** The website and plugin directory at umod.org (it is also the name of a separate framework project)

The name covers a site, a directory and a separate framework, which is why context matters.

</details>


**Question:** What does Oxide do when a plugin file has a line containing `namespace uMod.Plugins`?

- It converts the file automatically
- It loads the plugin but warns
- It logs that the file is a uMod plugin and not an Oxide plugin, adds a compiler error and removes the plugin
- It loads it under Carbon

<details>
<summary>Show the answer</summary>

**Answer:** It logs that the file is a uMod plugin and not an Oxide plugin, adds a compiler error and removes the plugin

This is what the Oxide.CSharp source does when it scans the plugin source.

</details>


**Question:** For a plugin that only ever runs on Rust, which base class does this course use?

- `Plugin`
- `RustPlugin`
- `CarbonPlugin`
- `CSharpPlugin`

<details>
<summary>Show the answer</summary>

**Answer:** `RustPlugin`

`RustPlugin` exposes Rust hooks and `BasePlayer`; `CovalencePlugin` is for cross-game code.

</details>


## Further reading

- [Oxide glossary](https://docs.oxidemod.com/glossary): the official definitions of plugin, hook, extension, `RustPlugin` and `CovalencePlugin`.
- [uMod history](https://umod.org/history): the dated story of Oxide becoming uMod.
- [uMod forum thread on Oxide, uMod and Carbon](https://umod.org/community/general-support/56555-oxide-umod-and-carbon): a staff post on the state of the uMod project (a community statement, undated).
- [uMod guide: Plugins (the uMod framework)](https://umod.org/guides/the-basics/plugins): the page that says it is for uMod, not Oxide; read it to see the other dialect.
- [Oxide.CSharp compilation source](https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/Compilation.cs): where the namespace check lives.
- [Oxide: installing plugins](https://docs.oxidemod.com/guides/owners/install-plugins): the plugin folder, including the `umod/plugins` mention.


---

← [L002 Vanilla versus modded servers](Academy-L002-Vanilla-versus-modded-servers) | [L004 Understanding Carbon](Academy-L004-Understanding-Carbon) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
