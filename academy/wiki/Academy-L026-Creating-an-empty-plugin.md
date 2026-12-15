[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L026 Creating an empty plugin

| | |
| --- | --- |
| Module | 4 · Your first plugins |
| Level | Beginner |
| Time | About 30 minutes |
| Framework | Oxide |

**What you will learn**

- Write a complete empty plugin file with a namespace, an Info attribute and a one-line class declaration
- Name the file so that it matches the class exactly
- Copy the file into oxide/plugins or carbon/plugins and reload it from the console
- Explain the order of Init, Loaded, OnServerInitialized and Unload by reading your own log lines

**Before you start**

- [L018 Attributes, namespaces and access modifiers](Academy-L018-Attributes-namespaces-and-access-modifiers)
- [L019 Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer)
- [L025 Plugin directories and deployment](Academy-L025-Plugin-directories-and-deployment)


## In plain English

A **plugin** is a small program that a Rust server loads while it runs. On an Oxide or Carbon server a plugin is a single text file ending in `.cs` (the ending used for C# source code). You do not build it with a separate program. You save the file in the server's plugins folder, and the server compiles it (turns the text into something the computer can run) and starts it for you.

In this lesson you write the smallest plugin that the server accepts. It does nothing useful. It only prints a line when each stage of its life happens. That sounds dull, but it is the most important first step: once you have seen a plugin load, run and unload with your own eyes, every later lesson is "the same file, plus one idea".

Four words appear in almost every plugin file, so here they are in one place:

- A **namespace** is a named box that holds code. It stops two programs from clashing when they both invent a class called `Helper`. Oxide expects plugin code to sit inside the namespace `Oxide.Plugins`.
- A **class** is a blueprint that groups data and actions. A plugin is one class.
- A **method** is a named list of instructions inside a class, such as `Init`.
- A **hook** is a method with a special name that the server calls at the right moment, for example when the plugin has finished loading. You do not call hooks yourself. You write them, and the server calls them.

The file you write is a *Rust* plugin because its class is built on `RustPlugin`, a ready-made class that Oxide provides. Building on it gives you the Rust-specific hooks and helpers. The lesson [Planning your first plugin](Academy-L006-Planning-your-first-plugin) explained why we start with this base class.

## Compatibility and framework notes

This lesson targets **Oxide-style plugins** and the file also loads on **Carbon**, which accepts Oxide-style source plugins. The course default is the classic block form of the namespace with curly braces, never the single-line form `namespace Oxide.Plugins;`, because the official Oxide tutorial uses the single-line form but nothing in the sources used for this course confirms that the loader's line scan accepts it.

What is the same on both frameworks: the file name rule, the `[Info]` attribute, the hook names `Init`, `Loaded`, `OnServerInitialized` and `Unload`, and the `Puts` logging helper. What differs is where files live and which console commands you type.

| Item | Oxide | Carbon |
| --- | --- | --- |
| Plugins folder | `oxide/plugins` | `carbon/plugins` |
| Reload one plugin | `oxide.reload EmptyPlugin` | `c.reload EmptyPlugin` |
| Show framework version | `oxide.version` | `c.version` |

Oxide and Carbon cannot be installed on the same server, so you only ever use one column. The Oxide docs say some installations keep plugins in `umod/plugins` instead; if your server has an `umod` folder, look there.

> **Compatibility:** Carbon also has its own dialect (`namespace Carbon.Plugins` and `CarbonPlugin`). It is not used in this lesson. The file here is the Oxide dialect, which both frameworks read.

> **Unverified:** Everything on this page is source-reviewed only: not compiled, not executed, not runtime-qualified. The loader details come from the Oxide and Carbon documentation and source as recorded in the sources used for this course. Whether Carbon prints exactly the same log lines as Oxide is not confirmed.

## Step by step

You need a development server from [lesson L019](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer), an editor from [lesson L022](Academy-L022-Code-editor-configuration), and the folder layout from [lesson L025](Academy-L025-Plugin-directories-and-deployment). Never practise on a live server with players on it.

### 1. Create the file with the right name

Open your editor and create a new file called `EmptyPlugin.cs`. The name matters: the loader compares the file name with the class name inside, and refuses the plugin if they differ. Capital letters count, so `emptyplugin.cs` is wrong. Keep the file in a work folder of your own, for example `Documents/PluginWork`, and copy it to the server when it is ready. This way a half-written file never reaches the server.

### 2. Type the plugin

Copy the complete example from the next section into the file. Type it by hand at least once; the small mistakes you make are the best teachers. Every line is explained in "How the code works".

### 3. Copy it into the plugins folder

On Windows, open PowerShell in the folder that holds your file and copy it. Replace the path with your own server folder:

```powershell
Copy-Item .\EmptyPlugin.cs "C:\RustServer\oxide\plugins\EmptyPlugin.cs"
```

On Ubuntu, use `cp` in a terminal opened in your work folder:

```bash
cp ./EmptyPlugin.cs /home/rust/server/oxide/plugins/EmptyPlugin.cs
```

For Carbon, use the same command but the folder `carbon/plugins` instead of `oxide/plugins`.

### 4. Watch the server console

If the server is running, the framework watches the plugins folder and notices the new file. In the server console (or the log file) you should see a line saying that the plugin is loading, followed by the lines your plugin prints. See [reading logs and the console](Academy-L103-Reading-logs-and-the-console-while-developing) if you are not sure where the console is.

### 5. Reload and unload by hand

Type this in the server console to unload and load the plugin again:

```text
oxide.reload EmptyPlugin
```

On Carbon type `c.reload EmptyPlugin`. To stop the plugin without loading it again, use `oxide.unload EmptyPlugin`. To start it, use `oxide.load EmptyPlugin`. Each of these runs your `Unload` or `Init` methods, so each prints lines you can read.

### 6. Change something and save

Edit the text of one `Puts` line, copy the file over the old one again, and watch the plugin reload by itself. The Oxide docs describe a file watcher that reloads a plugin when its file changes. If nothing happens, use the reload command from step 5.

## Complete example

Save this as `EmptyPlugin.cs`. The class declaration is on one line, there is no constructor, and the file name matches the class name.

**EmptyPlugin.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("EmptyPlugin", "YourName", "1.0.0")]
    [Description("A plugin that does nothing yet, used to practise loading and unloading.")]
    public class EmptyPlugin : RustPlugin
    {
        // Runs first, as soon as the plugin has compiled.
        private void Init()
        {
            Puts("EmptyPlugin: Init was called.");
        }

        // Runs after Init; a good place to read configuration and language data.
        private void Loaded()
        {
            Puts("EmptyPlugin: Loaded was called.");
        }

        // Runs when the server is fully started, or right after a reload on a running server.
        private void OnServerInitialized()
        {
            Puts("EmptyPlugin: the server is ready.");
        }

        // Runs when the plugin is unloaded or reloaded.
        private void Unload()
        {
            Puts("EmptyPlugin: Unload was called.");
        }
    }
}
```

## How the code works

We go through the file from top to bottom.

`namespace Oxide.Plugins` opens the named box. Everything between the matching curly braces `{` and `}` belongs to it. The loader looks for your class inside `Oxide.Plugins`, so this line must be exact. Writing `uMod.Plugins` instead makes Oxide reject the file with a message that it is a uMod plugin, not an Oxide plugin.

`[Info("EmptyPlugin", "YourName", "1.0.0")]` is an **attribute**: a label in square brackets placed above a class or method to give the server extra information. `Info` takes three pieces of text: the plugin's title, the author's name, and a version number in the form `major.minor.patch`. The loader refuses a plugin that has no `Info` attribute and warns when the version does not look like three numbers separated by dots. The next lesson, [metadata and naming conventions](Academy-L027-Metadata-and-naming-conventions), covers this in depth.

`[Description("...")]` is a second, optional attribute holding one sentence about the plugin.

`public class EmptyPlugin : RustPlugin` declares the class. `public` means other code may see it. `class` says we are defining a blueprint. `EmptyPlugin` is its name, which must match the file name. The colon followed by `RustPlugin` means "built on": our class inherits everything `RustPlugin` already knows, including `Puts`. Two rules from the loader apply here: the whole declaration must sit on one line, and the class must not define a constructor (a special method that runs when an object is created). Oxide stops loading with "Main plugin class should not have a constructor defined" if you add one. Use `Init` instead.

`private void Init()` defines a method. `private` means only this class may call it by name; the server still finds it by its name. `void` means the method gives nothing back. The empty parentheses `()` mean it needs no inputs. The body between the braces is what runs. `Puts("...")` writes a line of text to the server console and log. The text between double quotes is a **string**, a piece of text. Each statement ends with a semicolon `;`.

The four hooks run in a fixed order. `Init` is the earliest moment; other plugins may not be loaded yet, so it is a place for simple setup only. `Loaded` comes next, and it is where you read configuration and language data that the framework loads in the background (a later lesson uses this). `OnServerInitialized` runs once the server has finished starting, and also right after you reload the plugin on a server that is already running, which is why you see it again after `oxide.reload`. `Unload` runs last, when the plugin is removed; it is where you tidy up anything you started.

The `//` lines are **comments**: notes for humans that the compiler ignores.

## Expected behavior

If the plugin loads, you should see the framework announce the plugin and its version (the Oxide docs show a line like `Loading plugin "EmptyPlugin" v1.0.0`), then these three lines in this order after a fresh load on a running server:

```text
EmptyPlugin: Init was called.
EmptyPlugin: Loaded was called.
EmptyPlugin: the server is ready.
```

After `oxide.reload EmptyPlugin` you should see `EmptyPlugin: Unload was called.` first, then the three lines above again. After `oxide.unload EmptyPlugin` you should see only the `Unload` line. The exact decoration around each line (a time stamp or a plugin name in brackets) depends on the framework version.

Nothing happens in the game itself. No chat message, no command. That is correct for an empty plugin.

## Common mistakes

- **File name and class name differ.** Symptom: an error that the file name must match the main class. Fix: rename the file or the class so both read `EmptyPlugin`, including capitals.
- **Class declaration split over two lines.** Writing `public class EmptyPlugin` on one line and `: RustPlugin` on the next is valid C# but the loader scans each line separately and fails to find the main class. Keep it on one line.
- **A missing `[Info]` attribute.** Symptom: "Info attribute missing". Fix: add the attribute directly above the class.
- **A constructor.** Symptom: "Main plugin class should not have a constructor defined". Fix: delete it and do the work in `Init`.
- **Missing semicolon or brace.** Symptom: a compile error naming a line number. Count that every `{` has a matching `}` and every statement ends with `;`.
- **Wrong namespace.** `uMod.Plugins` is rejected by Oxide; the single-line `namespace Oxide.Plugins;` is not confirmed. Use the block form shown here.
- **Saving in a word processor.** Use a code editor; a word processor may replace straight quotes `"` with curly quotes, which C# cannot read.

## Troubleshooting

**Nothing appears in the console.** Check that the file really is in `oxide/plugins` (or `carbon/plugins`) and ends in `.cs`, not `.cs.txt`; Windows hides known extensions by default. Check the framework is installed by typing `oxide.version` or `c.version`.

**An error with a line number.** Read the first error only; later ones are often caused by the first. Open the file at that line and look one line above as well, because a missing semicolon is usually reported on the next line.

**The plugin loads but no `Init` line shows.** The log may be scrolled away, or you edited a different copy of the file than the one on the server. Compare the two files.

**The old text still shows after you edit.** Reload by hand with `oxide.reload EmptyPlugin`. If nothing reloads by itself (the file watcher can be switched off in the framework's configuration), `oxide.reload EmptyPlugin` or, on Carbon, `c.reload EmptyPlugin` is the way.

**Errors about the server version.** Rust updates monthly, and a framework must be updated to match. If every plugin fails after a game update, the cause is the framework build, not your file.

## Security considerations

A plugin runs with the full power of the server program. It can read files, send data over the network and change the game. That is why the first rule of plugin work is: only load code you understand and trust. An "empty plugin" someone sends you could hide anything below its first lines.

Compare two habits. The **naive** habit is to download a `.cs` file from a stranger and drop it straight onto a live server. This is unsafe because the server compiles and runs it at once, with no review and no way back if it steals data or damages saves. The **safer** habit is to read the whole file first, test it on a development server like the one from [lesson L019](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer), and keep your own work in version control ([lesson L024](Academy-L024-Git-and-version-control)) so you can see exactly what changed.

Also keep your work folder separate from the server folder, as in step 1. A half-written file never gets compiled on a server with real players, and a typo cannot crash the live plugin set.

## Performance considerations

An empty plugin costs almost nothing, and that is the point: a plugin only costs time when one of its hooks runs. The hooks in this lesson run once per load. Later you will meet hooks that run every server tick or for every entity; those must be tiny.

Two cheap habits start here. Print only what you need: `Puts` writes to the console and the log file, and a plugin that prints on every frame fills disks and hides useful messages. And do not keep editing a plugin on a busy server: each save recompiles and reloads it, which briefly stops its features and, for large plugin sets, takes noticeable time.

## Practice exercises

1. Change the author in `[Info]` to your own name, save, and find the new author in the console when the plugin reloads.
2. Add a fifth line to `Init` that prints the text `Hello from <your name>`, and reload with the console command.
3. Deliberately break the plugin: delete the semicolon after one `Puts(...)`. Read the error message, then fix it. Write down in one sentence what the message said.
4. Rename the class to `EmptyPlugin2` without renaming the file. Read the error, then fix it two ways: rename the file, or rename the class back.
5. Predict, without running it, the order of lines you will see after `oxide.unload EmptyPlugin` followed by `oxide.load EmptyPlugin`. Then run it and compare.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Change `"YourName"` to your name inside the `Info` attribute, for example `[Info("EmptyPlugin", "Alex", "1.0.0")]`. Save and copy the file. The plugin reloads by itself when the watcher is on; otherwise run `oxide.reload EmptyPlugin`. The author appears wherever the framework lists plugins.

</details>


<details>
<summary>Solution 2</summary>

Add `Puts("Hello from Alex");` inside the braces of `Init`, with your own name. The statement must end with a semicolon. After the reload the new line appears before the `Loaded` line, because `Init` runs first.

</details>


<details>
<summary>Solution 3</summary>

Without the semicolon the compiler reports an error such as "; expected", often pointing at the following line. Put the semicolon back at the end of the `Puts` line. The point of the exercise is to learn that error messages name a line and a rule, and that the real mistake is often the line above.

</details>


<details>
<summary>Solution 4</summary>

The loader reports that the plugin file name must match the main class. Fix A: rename the file to `EmptyPlugin2.cs` (and delete the old `EmptyPlugin.cs` from the server so two plugins are not loaded). Fix B: rename the class back to `EmptyPlugin`. Names are checked exactly, including capitals.

</details>


<details>
<summary>Solution 5</summary>

Expected order: `Unload` (from the unload), then on `oxide.load`: `Init`, `Loaded`, `OnServerInitialized`. `oxide.unload` prints only the unload line, and `oxide.load` prints the other three. That the server-ready line appears after a load on a running server is stated in the Oxide lifecycle documentation.

</details>


## Knowledge check

**Question:** The plugin class is called `EmptyPlugin`. What must the file be called?

- plugin.cs
- emptyplugin.txt
- EmptyPlugin.cs
- Any name, because the server reads the file contents

<details>
<summary>Show the answer</summary>

**Answer:** EmptyPlugin.cs

The Oxide loader requires the file name to equal the main class name and reports an error otherwise.

</details>


**Question:** Which hook runs first when a plugin loads?

- Init
- OnServerInitialized
- Unload
- Loaded

<details>
<summary>Show the answer</summary>

**Answer:** Init

The lifecycle runs Init, then Loaded, then OnServerInitialized, and Unload at the end.

</details>


**Question:** Which line is valid for the main class declaration?

- public class EmptyPlugin followed by a new line with : RustPlugin
- public class EmptyPlugin : RustPlugin with a constructor inside
- public class EmptyPlugin : RustPlugin on a single line, with no constructor
- namespace uMod.Plugins at the top

<details>
<summary>Show the answer</summary>

**Answer:** public class EmptyPlugin : RustPlugin on a single line, with no constructor

The loader scans for the declaration line by line, rejects a constructor, and rejects the uMod namespace.

</details>


**Question:** Where do Oxide and Carbon look for plugin files?

- oxide/plugins for Oxide and carbon/plugins for Carbon
- Both use a folder called plugins at the server root
- oxide/data for Oxide and carbon/data for Carbon
- The RustDedicated_Data folder

<details>
<summary>Show the answer</summary>

**Answer:** oxide/plugins for Oxide and carbon/plugins for Carbon

Each framework has its own folder tree under the server root; data folders hold saved data, not plugin source.

</details>


## Further reading

- [Oxide: your first plugin](https://docs.oxidemod.com/guides/developers/my-first-plugin) - the official tutorial, which also shows `Init`, a chat command and logging.
- [Oxide: plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle) - the order of Init, Loaded, OnServerInitialized and Unload, and the hot-reload watcher.
- [Oxide: installing plugins](https://docs.oxidemod.com/guides/owners/install-plugins) - where plugin files go and what the console says when one loads.
- [Carbon: creating your first plugin](https://carbonmod.gg/devs/creating-your-first-plugin) - the same first steps for Carbon, including its own dialect.
- [Oxide.CSharp constants (loader rules)](https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/Common/Constants.cs) - the source of the one-line class rule and the file name check.


---

← [L103 Reading logs and the console while developing](Academy-L103-Reading-logs-and-the-console-while-developing) | [L027 Metadata and naming conventions](Academy-L027-Metadata-and-naming-conventions) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
