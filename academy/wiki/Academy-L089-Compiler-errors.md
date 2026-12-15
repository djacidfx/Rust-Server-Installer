[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L089 Compiler errors

| | |
| --- | --- |
| Module | 11 · Security and troubleshooting |
| Level | Beginner |
| Time | About 40 minutes |
| Framework | Oxide and Carbon |

**What you will learn**

- Find the compiler output for a plugin that refuses to load
- Read a C# compiler message as file, line, column, code and text
- Recognise the loader rules that cause errors: file name, class line, namespace, constructor and Info attribute
- Tell a mistake in your code apart from a language-version or missing-reference problem

**Before you start**

- [L026 Creating an empty plugin](Academy-L026-Creating-an-empty-plugin)
- [L027 Metadata and naming conventions](Academy-L027-Metadata-and-naming-conventions)
- [L103 Reading logs and the console while developing](Academy-L103-Reading-logs-and-the-console-while-developing)


## In plain English

A plugin is written as text in a `.cs` file. The server cannot run text, so before the plugin can do anything, a program called a **compiler** translates it into instructions the computer understands. Oxide uses a separate compiler program for this (built on Microsoft's Roslyn compiler library), and Carbon compiles the same kind of source files with its own Roslyn-based compiler thread. If the compiler finds something it cannot translate, it refuses, and the plugin does not load. That refusal is a **compiler error**.

Compiler errors are the friendliest failures you will meet. They happen before any player is affected, they point at a line, and they never corrupt a data file. The skill this lesson teaches is reading them calmly: find the message, split it into its parts, fix the first error, and compile again.

There are two families of problems, and it helps to keep them apart:

- **C# language errors.** You broke a rule of the language itself, for example a missing semicolon. Any C# compiler would reject the file.
- **Loader rules.** Oxide's plugin loader reads your file before and around compilation and enforces its own rules: the file name must match the class name, the main class must be declared on one line, there must be no constructor, the namespace must be `Oxide.Plugins`, and the `Info` attribute must exist. These are not C# rules; they belong to Oxide.

A **class** is a named block that groups a plugin's data and actions. A **namespace** is a named folder-like container for classes, so two authors can both write a class called `Config` without clashing. An **attribute** is a label in square brackets, such as `[Info(...)]`, placed above a class or method to give the loader extra information. A **hook** is a method the server calls when something happens. A **reference** is a pointer from your code to a library (a `.dll` file) that already contains types you want to use. You will meet all of these below.

## Compatibility and framework notes

This lesson targets both frameworks, with the Oxide loader rules documented most completely.

- **Oxide:** the loader behaviours below come from reading the Oxide.CSharp source on its `develop` branch. A release you run may differ.
- **Carbon:** Carbon compiles `.cs` plugins with its own compilation thread, using `LanguageVersion.Preview`. Carbon's docs list a `Compiler` section in `carbon/config.json` with `UnloadOnFailure` and `ConditionalCompilationSymbols`. A community hook file named `OnCompilationFail` exists in Carbon's hook folder. What `UnloadOnFailure` does, what arguments `OnCompilationFail` receives and how Carbon words its error lines were not confirmed.
- **Same on both:** C# language errors, error codes and their meaning are the compiler's, so they read the same on both.

> **Unverified:** the exact layout of the lines Oxide and Carbon print for a failed compile was not confirmed in the sources the Academy reviewed. The examples below labelled "illustrative" show the general shape of a Roslyn message only. Your console will show the real text for your version.

> **Unverified:** whether a given newer C# feature compiles and runs on your server depends on the compiler version your Oxide or Carbon build ships and on the Mono runtime, which is the .NET Framework 4.x (`net48`) profile. The Academy teaches conservative C# for that reason. That advice is the Academy's own inference, not a published rule of Oxide or Carbon.

> **Unverified:** Game members such as `BasePlayer` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

You will make a deliberate mistake in a working plugin, find the message, read it and repair it. Use a development server (see [Creating a development server](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer)), never a live one.

1. Save the complete file from the next section as `CompilerDrill.cs`. The file name must equal the class name, including capital letters.

2. Copy it into the plugins folder: `oxide/plugins` on Oxide or `carbon/plugins` on Carbon. The file watcher compiles it automatically when the file appears or changes. Watch the server console; you should see a loading message for the plugin. Oxide's install guide shows the pattern `[Oxide] Loading plugin "PluginName" v1.0.0`.

3. Open `CompilerDrill.cs` and delete the semicolon at the end of the line `notes.Add("Plugin initialised");`. Save the file. The watcher recompiles it.

4. Look at the console. A failure prints one or more error lines. If the console scrolled away, open the log. Oxide's owner guide says errors are logged under `oxide/logs`, and the compiler's own log is named `oxide.compiler_<date>.log`. List the folder first, because the exact date format was not confirmed.

   Windows (PowerShell), run from the server folder:

   ```powershell
   Get-ChildItem .\oxide\logs | Sort-Object LastWriteTime -Descending | Select-Object -First 5
   Get-Content .\oxide\logs\<the newest compiler log file> -Tail 40
   ```

   Ubuntu (bash), run from the server folder:

   ```bash
   ls -t oxide/logs | head -5
   tail -n 40 oxide/logs/<the newest compiler log file>
   ```

   On Carbon the matching folder is `carbon/logs`. That folder name is inferred from Carbon's source, not confirmed on a server.

5. Read the message using the method in the next subsection. The error should name your file and a line number near the line you changed.

6. Fix the problem, save, and watch the console again. If the plugin loaded before and fails after an edit, the old version is no longer running. Do not assume the plugin is still active after a failed compile. Look for the loading message in the console, and on Carbon the `c.plugins` command is documented as a way to list plugins.

7. Repeat the drill with two more mistakes from the catalogue below, restoring a working file each time. Fix only the first error you see, then recompile: later errors are often echoes of the first.

### How to read a C# compiler message

A Roslyn message has five parts. This is an illustrative example of the kind of message, not a recorded log line:

```text
CompilerDrill.cs(13,44): error CS1002: ; expected
```

- **File:** `CompilerDrill.cs` is the source file.
- **Line and column:** `(13,44)` means line 13, column 44. Columns count characters from the left. The compiler often reports the position where it *noticed* the problem, which for a missing semicolon is the end of the line that lacks it, or the start of the next line. If line 13 looks correct, look at line 12.
- **Severity:** `error` stops the plugin from compiling. A `warning` does not.
- **Code:** `CS1002` is a stable identifier. Search the code to find Microsoft's page for it. Codes do not change between versions, which makes them better search terms than the wording.
- **Text:** the human-readable description.

A few codes are safe to memorise:

| Code | Meaning in plain words | Typical cause |
| --- | --- | --- |
| CS1002 | `;` expected | A missing semicolon at the end of a statement |
| CS1513 | `}` expected | A missing closing brace, often far from the line reported |
| CS0103 | The name does not exist in the current context | A typo in a variable or method name, or a variable used outside the block where it was created |
| CS0246 | The type or namespace name could not be found | A missing `using` line, a missing reference, or a misspelt type |
| CS1061 | The type has no member with that name | Calling a method that does not exist on that object, for example a wrong game member name |
| CS0029 | Cannot implicitly convert one type to another | Putting text where a number belongs, or the reverse |
| CS0161 | Not every code path returns a value | A method that promises a result but has a branch that ends without one |

These are standard, long-lived compiler codes. If you meet a code not in this table, do not guess: search it. Microsoft documents each one.

## Complete example

This is the working starting file, written for Oxide-style plugins (also loadable by Carbon). It is source-reviewed only: not compiled, not executed, not runtime-qualified.

**CompilerDrill.cs** (complete file)

```csharp
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("CompilerDrill", "WildCat Studio", "1.0.0")]
    [Description("A small plugin used to practise reading compiler messages.")]
    public class CompilerDrill : RustPlugin
    {
        private readonly List<string> notes = new List<string>();

        private void Init()
        {
            notes.Add("Plugin initialised");
            Puts("CompilerDrill started with {0} note(s).", notes.Count);
        }

        [ChatCommand("drill")]
        private void CmdDrill(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("Compiler drill is loaded. Notes recorded: " + notes.Count);
        }
    }
}
```

Here is the catalogue of mistakes to practise on it. Each is a fragment, never a file to save.

**Missing semicolon (C# error).**

*Fragment, not a complete file:*

```csharp
notes.Add("Plugin initialised")
Puts("CompilerDrill started with {0} note(s).", notes.Count);
```

**Misspelt name (C# error, CS0103).**

*Fragment, not a complete file:*

```csharp
Puts("CompilerDrill started with {0} note(s).", note.Count);
```

**Missing `using` line (C# error, CS0246).** If you remove `using System.Collections.Generic;` the type `List<string>` is no longer known. The compiler reports that the type or namespace `List<>` cannot be found.

**Wrong namespace (loader rule).** Changing the block opener to `namespace uMod.Plugins` makes the loader reject the file. This is the only one of these where the cause is a rule of Oxide, not of C#.

**Class and file name mismatch (loader rule).** If the file is saved as `Compilerdrill.cs` or `CompilerDrill2.cs` while the class is `CompilerDrill`, the loader reports that the file name must match the main class.

**Class declaration split over two lines (loader rule).**

*Fragment, not a complete file:*

```csharp
public class CompilerDrill
    : RustPlugin
```

**Constructor in the main class (loader rule).**

*Fragment, not a complete file:*

```csharp
public CompilerDrill()
{
    notes.Add("constructed");
}
```

**Version string not in `x.x.x` form (loader warning).** `[Info("CompilerDrill", "WildCat Studio", "1.0")]` is accepted by the attribute but the source warns when the version is not `major.minor.patch`.

## How the code works

- `using System.Collections.Generic;` brings the `List<T>` type into scope so you can write `List<string>` without its full name. A **using directive** is a line that says "names from this namespace may be used here".
- `namespace Oxide.Plugins { ... }` wraps the file. Oxide expects `Oxide.Plugins`, and the braces must balance: every `{` has one `}`.
- `[Info("CompilerDrill", "WildCat Studio", "1.0.0")]` gives the loader the title, author and version, in that order. The version is three numbers separated by dots.
- `[Description(...)]` is optional text for a human reader.
- `public class CompilerDrill : RustPlugin` is the main class declaration. It sits on one line and ends with a base type whose name ends in `Plugin`, because the loader finds the main class with a pattern that expects exactly that shape. `: RustPlugin` means "this class inherits what `RustPlugin` provides", including `Puts` and `ChatMessage` helpers.
- `private readonly List<string> notes = ...` creates a list of text values that the class keeps. The assignment is a **field initialiser**, so the class needs no constructor.
- `Init()` is a hook the loader calls early in the plugin's life. `Puts` writes a line to the server console and log.
- `[ChatCommand("drill")]` registers a chat command named `drill`. The method receives the `BasePlayer` who typed it, the command name, and the arguments as an array of text.

## Expected behavior

If the file loads, you should see the plugin's loading message in the console and the `Puts` line from `Init()`. A player typing `/drill` in chat should receive a message saying the drill is loaded and how many notes were recorded; with the code above the count should be 1.

If you introduce one of the catalogue mistakes, you should see the plugin fail to load and an error in the console and log. A C# language error should name the file, line, column and code. A loader-rule error should state the rule that was broken. After you restore the working file the plugin should load again.

## Common mistakes

- **Fixing the last error first.** Compilers report many errors in order of position, and one missing brace can produce a long chain. Fix the first, recompile, and then read what remains.
- **Trusting the line number literally.** The reported line is where the compiler gave up, not always where you slipped. Check the line above, and count braces.
- **Splitting the class line.** Putting `: RustPlugin` on the next line is valid C# but fails Oxide's loader pattern, which reads one line at a time.
- **Writing `namespace uMod.Plugins`.** That form belongs to the separate uMod framework. Oxide.CSharp scans each line for it, reports that the file "is a uMod plugin, not an Oxide plugin", records a compiler error and removes the plugin.
- **Adding a constructor.** The loader fails the plugin with "Main plugin class should not have a constructor defined". Put start-up work in `Init()`.
- **Leaving out `Info`.** The loader fails with "Info attribute missing".
- **Copying a file and changing only the file name.** The class name inside must change too.
- **Using the file-scoped form `namespace Oxide.Plugins;`.** The official tutorial page uses it, but it was not confirmed that the loader's line scan handles it. The block form with braces is the safe choice.
- **Using newer C# syntax.** The next subsection covers it.

### Newer syntax than the runtime allows

C# gains features every year. Oxide's compiler source on `develop` defaults to a very recent language version, and Carbon uses the preview setting, so the compiler itself will usually parse new syntax. The problem is the other half: the plugin runs on Unity's Mono with the .NET Framework 4.x class library, and some features need library types that the framework does not have. The result can be a compile error that names a missing type, or, worse, a plugin that compiles and then fails when the code runs. Microsoft's own page on language versioning says that a language version newer than the target framework's default is unsupported and can cause hard-to-diagnose errors.

The Academy therefore avoids `record`, `init`, file-scoped namespaces, switch expressions, ranges and indices, nullable reference annotations, default interface members, `using var` and top-level statements. If you copy a snippet from the internet and the compiler complains about something that looks right, check whether it uses one of those.

### A missing reference

Oxide gives every plugin a default set of references: `mscorlib`, `Oxide.Core`, `Oxide.CSharp`, `Oxide.Common`, `System`, `System.Core`, `System.Data` and `System.Xml`. To use another library, write a line comment on its own line, such as `// Reference: System.Drawing`. The loader warns when the named assembly cannot be found, and ignores references that are already supplied, such as `Oxide.*`, `Newtonsoft.Json` and `protobuf-net`. A missing reference shows up later as CS0246. To depend on another *plugin*, write `// Requires: PluginName` on its own line; the plugin then refuses to start if that plugin is absent.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| No loading message and no error | The file is not in the plugins folder, has a wrong extension such as `.cs.txt`, or the watcher is off | Check the path and extension. On Oxide, `PluginWatchers` defaults to true; on Carbon, `Watchers.ScriptWatchers`. Reload manually with `oxide.reload CompilerDrill` or `c.reload CompilerDrill` |
| Error naming `uMod` | `namespace uMod.Plugins` in the file | Change to `namespace Oxide.Plugins` and use `RustPlugin`, not uMod framework code |
| Message about file name and main class | File name differs from class name | Rename the file or the class so both match exactly |
| CS0246 on a game type such as `BasePlayer` | The server's game assemblies are not available to the compiler, or the type name is wrong | Check spelling; confirm names in your IDE using the server's `RustDedicated_Data/Managed` assemblies |
| Plugin worked yesterday, fails after a Rust update | A game member was renamed or removed | Read the CS1061 or CS0103 message and check the member in your IDE; see the lesson on keeping compatible after Rust updates |
| Only a warning appears | Version string not `x.x.x`, or a `// Reference:` that cannot be found | Correct it; warnings do not stop loading but should not be ignored |

If you edit a file in an editor that saves in two steps, the watcher may compile a half-written file and print an error that disappears on the next save. Wait for the next compile before drawing conclusions.

## Security considerations

Compiler errors are a safety net, not a security tool, but they touch security in three ways.

**Naive version:** pasting a plugin's compiler error, with the full path and server details, into a public support thread, or pasting the whole file including secrets. A plugin file that holds a webhook URL or an API key in a string would then be published.

**Why it is unsafe:** a webhook URL or key grants whoever has it the ability to post or call as you. A log or file path can also reveal your server's folder layout and other plugin names.

**Safer version:** copy only the error lines and the few code lines around the reported position, remove any token, address or key, and describe the framework build. Keep secrets in a configuration file that you never post, not in source.

Second, **do not "fix" a compile error by loading a plugin from an untrusted source.** A file that compiles runs with the full power of the server process. Never download and run code you have not read.

Third, never disable a failing check to make a plugin load. If the loader rejects `namespace uMod.Plugins`, it is protecting you from running code written for a different framework, not being fussy.

## Performance considerations

Compilation happens in a separate process for Oxide, so a compile does not freeze the game loop in the way a slow hook does. Still, keep these in mind.

- Every save of a plugin file triggers a compile. A script that rewrites a plugin file in a tight loop, or an editor that autosaves on every keystroke into the live plugins folder, causes repeated compiles. Edit in a working folder and copy the finished file over.
- Many large plugins compiled at once, such as after a restart, make server start slower. Remove plugins you do not use.
- Warnings are cheap, but a plugin that prints a warning on every start teaches administrators to ignore warnings. Fix warnings.
- Oxide's compiler process shuts down after an idle timeout (`IdleShutdown`, default true, and `IdleTimeout`, default 60, in Oxide's own configuration file) and starts again when needed, so the first compile after a quiet period can be slower.

## Practice exercises

1. Remove the semicolon from `notes.Add("Plugin initialised");`, save, and write down the file name, line, column, code and text of the first error you see. Then restore the file.
2. Change `notes.Count` to `note.Count` in the `Puts` line. Predict the error code before you save, then check your prediction.
3. Change the namespace line to `namespace uMod.Plugins`. Write down the message the loader prints and explain in one sentence why Oxide rejects it.
4. Add an empty constructor `public CompilerDrill() { }`. Find the error, then move the work into `Init()`.
5. Remove the final closing brace of the file. Describe why the reported line may be far from the real cause, and what you would count to find it.

## Exercise solutions

<details>
<summary>Solution 1</summary>

You should find a message in the shape `CompilerDrill.cs(line,column): error CS1002: ; expected`. The column normally points just after the last character of the line missing its semicolon, or at the start of the next line. Restore the semicolon and the plugin should compile.

</details>


<details>
<summary>Solution 2</summary>

`note` is not defined, only `notes` is, so the code is CS0103: the name does not exist in the current context. The fix is to use the correct name, `notes`.

</details>


<details>
<summary>Solution 3</summary>

The loader scans each line for the text `namespace uMod.Plugins`. When it finds it, the loader reports that the file is a uMod plugin, not an Oxide plugin, records an error and removes the plugin. Oxide rejects it because that namespace belongs to a different framework whose classes and methods are different. The fix is `namespace Oxide.Plugins`.

</details>


<details>
<summary>Solution 4</summary>

The loader fails the plugin with a message that the main plugin class should not have a constructor defined. The fix is to delete the constructor and put start-up work in `Init()`:

*Fragment, not a complete file:*

```csharp
private void Init()
{
    notes.Add("Plugin initialised");
}
```

</details>


<details>
<summary>Solution 5</summary>

The compiler expects a `}` and reports CS1513, but it only notices at the end of the file, after reading everything, so the position is the last line even though the missing brace belongs earlier. Count opening and closing braces for each nested level: the namespace, the class, then each method. An editor that highlights matching braces, or auto-formatting the file, makes the unmatched one obvious by its indentation.

</details>


## Knowledge check

**Question:** Which part of a compiler message is the best search term, because it does not change when the wording changes?

- The line number
- The error code, such as CS1002
- The file name
- The column number

<details>
<summary>Show the answer</summary>

**Answer:** The error code, such as CS1002

Error codes are stable identifiers with their own documentation pages, while line numbers and wording depend on your file and version.

</details>


**Question:** A plugin is saved as `Welcome.cs` but its class is `WelcomePlugin`. What does the Oxide loader do?

- Loads it, because only the Info title matters
- Reports that the file name must match the main class
- Renames the file automatically
- Loads it but disables its commands

<details>
<summary>Show the answer</summary>

**Answer:** Reports that the file name must match the main class

The loader enforces that the file name equals the main class name.

</details>


**Question:** Why is `namespace uMod.Plugins` wrong for a Rust plugin on Oxide?

- It is not valid C#
- It makes the plugin run twice
- Oxide.CSharp detects it, reports a uMod plugin, adds a compiler error and removes the plugin
- It only works on Carbon

<details>
<summary>Show the answer</summary>

**Answer:** Oxide.CSharp detects it, reports a uMod plugin, adds a compiler error and removes the plugin

The loader scans each line for that namespace and rejects the file.

</details>


**Question:** You see ten errors after one edit. What do you do first?

- Fix the last one
- Fix the first one and recompile
- Delete the plugin folder
- Add a constructor

<details>
<summary>Show the answer</summary>

**Answer:** Fix the first one and recompile

Later errors are frequently consequences of the first, so repairing it often clears the rest.

</details>


**Question:** The compiler accepts a very new C# feature, yet the plugin fails when it runs. Which is the most likely reason?

- The server ignores new features
- The runtime class library lacks a type that the feature needs
- Semicolons are optional in new C#
- The file name is too long

<details>
<summary>Show the answer</summary>

**Answer:** The runtime class library lacks a type that the feature needs

The plugin runs on the .NET Framework 4.x profile in Unity's Mono, so some features compile but need types that are absent at run time.

</details>


## Further reading

- [Oxide.CSharp Compilation.cs](https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/Compilation.cs): the source that scans for `namespace uMod.Plugins` and handles `// Reference:`.
- [Oxide.CSharp Constants.cs](https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/Common/Constants.cs): the patterns that define the main class line, `// Requires:` and `// Reference:`.
- [Oxide plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle): what happens when `Init` or `Loaded` throws.
- [Installing Oxide plugins](https://docs.oxidemod.com/guides/owners/install-plugins): how a dropped `.cs` file compiles and loads.
- [C# language versioning](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/language-versioning): why a newer language version than the runtime default is unsupported.
- [Carbon: creating your project](https://carbonmod.gg/devs/creating-your-project): Carbon's net48 setup and developer mode for patched assemblies.

Continue with [Runtime exceptions](Academy-L090-Runtime-exceptions), the errors that appear after a plugin has compiled.


---

← [L088 Carbon-specific features and compatibility](Academy-L088-Carbon-specific-features-and-compatibility) | [L090 Runtime exceptions](Academy-L090-Runtime-exceptions) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
