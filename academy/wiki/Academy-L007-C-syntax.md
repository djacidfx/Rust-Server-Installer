[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L007 C# syntax

| | |
| --- | --- |
| Module | 2 · C# fundamentals |
| Level | Beginner |
| Time | About 30 minutes |
| Framework | General |

**What you will learn**

- Name the parts of a C# plugin file: using lines, namespace, attribute, class, method and statement
- End statements with semicolons and group code with matching braces
- Write comments that explain intent and leave code untouched
- Explain why C# is case-sensitive and why the file name must equal the class name
- Save a small plugin that prints a line to the server console and replies to a chat command

**Before you start**

- [L006 Planning your first plugin](Academy-L006-Planning-your-first-plugin)


## In plain English

A programming language is a set of spelling and punctuation rules, called its **syntax**, that lets you write instructions a computer can follow. English tolerates a missing comma. A compiler does not. A **compiler** is the program that reads your text and turns it into instructions the computer can run. When Oxide or Carbon loads your plugin, it hands your text to a compiler. If a single rule is broken, compilation stops, the plugin does not load, and an error appears in the server console.

This lesson teaches the grammar rules of C# (pronounced "C sharp"), the language Rust server plugins are written in. You do not need to memorise everything. You need to recognise the shapes, because every later lesson builds on them.

Here are the shapes, in the order they appear in a plugin file:

- A **statement** is one complete instruction, such as "print this line". Most statements end with a semicolon (`;`), the way a sentence ends with a full stop.
- A **block** is a group of statements wrapped in curly braces `{ }`. Braces always come in pairs: every `{` needs a matching `}`.
- A **method** is a named block of statements you can run on demand, for example "greet the player". Running a method is called **calling** it.
- A **class** is a named container that holds methods and data that belong together. A plugin is one class.
- A **namespace** is a named folder-like label that stops names from clashing. Every Oxide plugin sits inside `namespace Oxide.Plugins`.
- A **using line** (for example `using System;`) at the very top of a file lets you write short names from a namespace. This lesson's plugin needs none; [Variables and data types](Academy-L008-Variables-and-data-types) adds the first one.
- An **attribute** is a label in square brackets, such as `[Info("Title", "Author", "1.0.0")]`, that attaches information to the code just below it. The server reads the label.
- A **comment** is text for humans that the compiler ignores.

C# also cares about **capital letters**. It is **case-sensitive**: `Player`, `player` and `PLAYER` are three different names. Most of the "it will not compile" problems that beginners meet are a wrong capital letter, a missing semicolon or an unmatched brace. After this lesson you will be able to spot all three by eye.

You will work with the same small plugin all through the lesson. It prints a line when the plugin starts and answers a chat command. You can type or paste it into a file, but you do not need a game client open to understand it.

## Compatibility and framework notes

This lesson targets **Oxide-style plugins** (the dialect that Oxide loads and that Carbon also accepts). Everything about C# grammar is identical on every framework, because it belongs to the language. What differs is the plugin wrapper around it.

- Oxide plugins use the block-scoped `namespace Oxide.Plugins { ... }`, the base class `RustPlugin`, and the folder `oxide/plugins`.
- Carbon loads Oxide-style source plugins, so the example is expected to load there too, from `carbon/plugins`. Carbon also has its own style (`namespace Carbon.Plugins`, base class `CarbonPlugin`) which is taught in the Carbon lessons, not here.
- Do not write `namespace uMod.Plugins`. Oxide's compiler rejects it with a message saying the file is a uMod plugin, not an Oxide plugin. "uMod" in this course means the community website and plugin directory, plus a separate framework whose code is not interchangeable with Oxide code.

A note about C# versions. C# keeps gaining new syntax every year, but the Rust server runs on an older .NET Framework 4.x runtime on top of Unity's Mono. This course therefore teaches conservative C#. As a rule of thumb, avoid `record` types, `init` accessors, file-scoped namespaces (a `namespace X;` line with no braces), switch expressions, ranges such as `[1..3]`, top-level statements and nullable annotations such as `string?`. Some newer features need library types that the runtime does not supply, and the Oxide and Carbon documents do not publish a list of allowed syntax. This is Academy guidance (inferred), not a rule published by Oxide or Carbon. The official version-by-version feature list is at the C# version history page linked under Further reading, and the page about default language versions explains why newer syntax and older runtimes can disagree.

> **Unverified:** Game members such as `BasePlayer` and `player.displayName` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** Which C# language version the Oxide and Carbon plugin compilers apply to your `.cs` file is not stated in their documentation. Treat the conservative list above as the safe ceiling.

## Step by step

You will create the plugin file, save it where the server watches for plugins, and read the console output. If you do not yet have a development server, [Creating a development server](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer) shows how to make one. You can also read this lesson without a server and come back.

1. Open a plain text editor or a code editor such as Visual Studio Code. A word processor such as Microsoft Word adds hidden formatting and curly "smart" quotes that C# does not understand, so do not use one.

2. Create a new file named exactly `SyntaxTour.cs`. The name must match the class name inside it, including the capital letters. Oxide logs an error if the file name and the main class name differ.

3. Paste the code from the Complete example section below into the file and save it.

#### 4. Copy the file to the plugin folder

Copy the file into your server's plugin folder. On Oxide this is `oxide/plugins`. On Carbon it is `carbon/plugins`.

On Windows (PowerShell), from the folder that contains the file:

```powershell
Copy-Item .\SyntaxTour.cs C:\rustserver\oxide\plugins\
```

On Ubuntu (bash):

```bash
cp SyntaxTour.cs ~/rustserver/oxide/plugins/
```

Replace `C:\rustserver` or `~/rustserver` with the real location of your server. For Carbon use the `carbon/plugins` folder instead.

#### 5. Watch the console

The server notices new and changed files by itself and compiles them, so you do not restart anything. A successful load prints a line saying the plugin is loading (Oxide's documented form is `Loading plugin "SyntaxTour" v1.0.0`; the wording depends on your version), and the plugin then prints its own lines.

#### 6. Try the command

Join your development server, open the in-game chat box and type `/tour`. You need to be connected as a player for this.

#### 7. Break the plugin on purpose

Delete one semicolon, save, and read the error. Putting the semicolon back and saving again reloads the plugin. Learning to read an error message is a skill, and the quickest way to learn it is to cause errors that you understand.

## Complete example

Save this as `SyntaxTour.cs`. It is original teaching code for an Oxide-style plugin.

**SyntaxTour.cs** (complete file)

```csharp
// The two slashes start a comment. The compiler ignores everything to the end of the line.
// This file is a complete plugin. Read it from top to bottom.

namespace Oxide.Plugins
{
    /* A comment can also use slash-star and star-slash
       and then span as many lines as you like. */

    [Info("Syntax Tour", "Your Name", "1.0.0")]
    [Description("Shows the basic parts of a C# plugin file")]
    public class SyntaxTour : RustPlugin
    {
        // Init is a hook: Oxide calls it once, early, when the plugin loads.
        private void Init()
        {
            Puts("SyntaxTour: Init ran.");
        }

        // OnServerInitialized runs when the server is ready (and after a reload).
        private void OnServerInitialized()
        {
            Puts("SyntaxTour: the server is ready.");
            Puts("SyntaxTour: type /tour in chat to try the command.");
        }

        // A chat command. The attribute above the method tells Oxide the command name.
        [ChatCommand("tour")]
        private void TourCommand(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("Hello, " + player.displayName + "! This message came from C#.");
        }
    }
}
```

## How the code works

Read the file in the order the compiler reads it.

**Comments (lines 1, 2, 6 and 7 of the file).** A line that starts with `//` is a comment, and so is everything between `/*` and `*/`. Comments let you explain *why* the code does something. The compiler skips them, so they cost nothing at run time. Good comments say what the code cannot say for itself, such as the reason for a limit. A comment that repeats the code ("add one to the counter") only adds noise.

**`namespace Oxide.Plugins` and the braces.** The word `namespace` begins a named region. Everything inside the matching pair of braces belongs to `Oxide.Plugins`. The compiler pairs each `{` with the next unmatched `}`, so the final `}` at the bottom of the file closes the namespace, the one above it closes the class, and so on inward. Indenting each nested level by four spaces is not required by C#, but it lets a person see which brace closes which block. Editors indent for you.

**The attributes `[Info(...)]` and `[Description(...)]`.** Each is a label in square brackets placed directly above the class. `Info` takes three pieces of text, separated by commas: the plugin title, the author and the version. The version should look like `1.0.0` (major, minor and patch numbers). `Description` takes one piece of text. The text pieces are **strings**: characters wrapped in double quotes. Strings are the subject of [Strings and interpolation](Academy-L009-Strings-and-interpolation).

**The class declaration.** `public class SyntaxTour : RustPlugin` is a single line, and that matters. Read it left to right: `public` means other code may use this class, `class` introduces a class, `SyntaxTour` is the name, the colon means "builds on", and `RustPlugin` is the class provided by Oxide that supplies the plugin machinery such as `Puts`. Oxide finds your main class by scanning your source for one line of this shape. If you split the declaration over two lines, the loader may fail to find the class. The class has no constructor (a special setup method), which is also a loader rule for the main class. [Classes, objects and inheritance](Academy-L016-Classes-objects-and-inheritance) explains these terms properly.

**The methods.** A method is written as an optional access word (`private` means only this class may call it), a **return type** (`void` means "gives nothing back"), a name, parentheses holding the **parameters** (the pieces of information the method receives), and a block of statements. `Init()` has empty parentheses because it receives nothing. `TourCommand` receives three things: the `BasePlayer` who typed the command, the command text, and the list of words typed after it. The `[]` after `string` means "a list of strings".

**Hook methods are found by name.** You never write code that calls `Init()` or `OnServerInitialized()`. A **hook** is a method with an agreed name that the framework calls for you when something happens. Because they are found by name, a spelling or capital-letter slip such as `oninit` or `Oninit` means the method is simply never called, and nothing warns you.

**Statements.** `Puts("SyntaxTour: Init ran.");` is one statement. `Puts` is a method provided by `RustPlugin` that writes a line to the server console. The text in parentheses is the argument, the value handed to the method. The semicolon ends the statement. In `TourCommand`, `"Hello, " + player.displayName + "! ..."` joins pieces of text with `+`, and `player.ChatMessage(...)` sends the result to that player's chat. The dot means "the thing on the right belongs to the thing on the left": `displayName` belongs to `player`.

**White space.** C# ignores extra spaces, tabs and blank lines outside strings. Both `Puts("x");` and `Puts ( "x" ) ;` mean the same. The one rule is to keep a space between two separate words, so `publicclass` does not mean `public class`.

## Expected behavior

If the plugin loads, you should see these things.

- The console shows a line saying the plugin was loaded. Its exact wording depends on your Oxide or Carbon version.
- The console shows `SyntaxTour: Init ran.` once when the plugin loads.
- The console shows the two `OnServerInitialized` lines. On a server that is already running they appear right after the plugin loads, because that hook is also called on a runtime reload.
- When a connected player types `/tour`, they should receive a chat line reading `Hello, ` followed by their own display name and the rest of the sentence.
- After you edit and save the file, the server should reload the plugin automatically and print the Init lines again.

If you delete a semicolon and save, you should see a compile error that names `SyntaxTour.cs`, a line number and a message. The plugin will not load until the error is fixed.

## Common mistakes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Error mentioning "; expected" | A statement is missing its semicolon. The reported line is often the line after the real problem. | Look at the end of the previous statement and add `;`. |
| Error about "} expected" or "Type or namespace definition, or end-of-file expected" | One `{` has no matching `}`, or there is an extra `}`. | Count the braces. Indent consistently so each `}` lines up with the line that opened it. |
| "The name 'puts' does not exist in the current context" | Capital letter wrong. C# is case-sensitive. | Write `Puts`, with a capital P. |
| Plugin does not load and the console says the file name must match the class | The file is called `Syntax Tour.cs` or `syntaxtour.cs` but the class is `SyntaxTour`. | Rename the file to `SyntaxTour.cs`. |
| Plugin loads but nothing prints | A hook method is misspelled, for example `OnServerInitalized`. | Compare the hook name letter by letter with the documentation. |
| Error near a quote mark | The file was edited in a word processor, so quotes became curly characters. | Retype the quotes in a code editor. |
| The loader cannot find the main class | The class declaration was split across two lines or does not end in a base type ending in `Plugin`. | Keep `public class SyntaxTour : RustPlugin` on one line. |
| Error saying a uMod plugin is not an Oxide plugin | The namespace is `uMod.Plugins`. | Use `namespace Oxide.Plugins`. |

Two extra habits help. First, fix the **first** error in the list before the others, because one early mistake often causes many later messages. Second, save after every small change so that when something breaks you know which change broke it.

## Troubleshooting

**The plugin never appears in the console.** Confirm the file is in `oxide/plugins` (or `carbon/plugins`), that the extension is `.cs` and not `.cs.txt`, and that the server really has Oxide or Carbon installed. Windows hides known extensions by default, so a file you named `SyntaxTour.cs` in Notepad can end up as `SyntaxTour.cs.txt`. Turn on "File name extensions" in File Explorer's View menu to see the truth.

**The plugin loads but `/tour` says unknown command.** Check that the attribute sits directly above the method with no blank code in between, that the command name is written without a slash inside the quotes, and that you typed the slash in game chat.

**You changed the file but nothing happened.** The server watches the folder and reloads on save. If your editor saves to a temporary file and renames it, or you copied to the wrong folder, there is no change to see. Check the file's modified time, and as an administrator you can reload by hand with `oxide.reload SyntaxTour` on Oxide, or `c.reload SyntaxTour` on Carbon.

**The error line number looks wrong.** The compiler reports the point where it became confused, which is often a line or two after the cause. Look upward from the reported line.

**The error mentions something you did not write.** Messages about "Info attribute missing" or a missing main class mean the loader did not find what it needs at the top of the file. Re-check the attribute and the class line.

## Security considerations

Syntax by itself is not an attack surface, but the habits you form now matter later.

- **Treat copied code as untrusted.** Pasting a plugin from a forum thread runs that author's code with full server permissions inside your game process. A plugin can read files, send data over the network and change the world. Read the code before you load it. The statements you can now recognise (calls to `Puts`, methods, braces) are the first step in being able to read what you are about to run.
- **Do not put secrets in source.** A comment such as `// password: hunter2` or a token typed into a string is visible to anyone who gets the file. Source files are routinely shared, committed to repositories and posted when asking for help.
- **Comments do not disable security.** Commenting out a line removes it. If you comment out a permission check "just for testing" and forget it, every player gets the feature. Search for lines you commented out before you release a plugin.
- **The naive version of chat output.** In `TourCommand`, the player's display name is placed into the message. That is a value the player chose. A name is harmless here, but the pattern "paste a player-supplied text into a message" becomes a problem when the text is long, contains formatting tags or is used in a command or file path. [Strings and interpolation](Academy-L009-Strings-and-interpolation) covers the safe pattern.

## Performance considerations

Syntax rarely affects speed, but two points apply from the start.

- Comments and blank lines cost nothing at run time. Do not shorten your code to be fast; write it to be readable.
- **Hooks and commands run on the server's main thread.** The main thread also runs the game itself, so a method that takes a long time makes the whole server stutter for everybody. The methods in this lesson do almost nothing, which is why they are safe. As you add loops and calculations in later lessons, keep each method short.
- `Init` and `OnServerInitialized` run once, so doing a little setup there is cheap. A hook that Rust fires many times per second must stay much lighter. [Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle) names which hooks are called how often.

## Practice exercises

1. **Add a line.** In `OnServerInitialized`, add a third `Puts` statement that prints the plugin's name followed by the word `ready`. Save and watch the console. (Easy)

2. **Add comments.** Write a one-line comment above each method explaining when it runs. Then deliberately remove one semicolon, read the error, and fix it. (Easy)

3. **Change the reply.** Change the chat message so it reads `Welcome to the server, <name>.` using `+` to join the pieces. Check that every opening quote has a closing quote. (Easy)

4. **A second command.** Add a second chat command named `about` that sends the player the line `This server uses SyntaxTour 1.0.0`. Copy the structure of `TourCommand`, but give the new method its own name. (Medium)

5. **Spot the five errors.** The code below contains five mistakes of the kinds described in this lesson. Four stop it compiling; one only stops a hook from being called. List them and write the corrected version. (Medium)

*Fragment, not a complete file:*

```csharp
namespace Oxide.Plugins
{
    [Info("Broken", "Me", "1.0.0")]
    public class Broken : RustPlugin
    {
        private void init()
        {
            puts("Loaded")
        }

        [ChatCommand("hi")]
        private void HiCommand(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("Hi!);
        }
    }
```

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add this inside `OnServerInitialized`, before its closing brace:

*Fragment, not a complete file:*

```csharp
Puts("SyntaxTour ready");
```

The statement ends with a semicolon and lives inside the braces of the method. Placing it outside the method, between two methods, is a syntax error.

</details>


<details>
<summary>Solution 2</summary>

For example:

*Fragment, not a complete file:*

```csharp
// Runs once when the plugin loads.
private void Init()
{
    Puts("SyntaxTour: Init ran.");
}
```

If you remove the semicolon after `Puts(...)` the compiler reports a message such as "; expected" with the file name and a line number. Adding the semicolon back and saving fixes it.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
player.ChatMessage("Welcome to the server, " + player.displayName + ".");
```

The pieces are: a string ending in a comma and a space, the player's name, and a string holding the full stop. Each piece is separated by `+`.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("about")]
private void AboutCommand(BasePlayer player, string command, string[] args)
{
    player.ChatMessage("This server uses SyntaxTour 1.0.0");
}
```

The method name `AboutCommand` must differ from `TourCommand`. Two methods with the same name and the same parameters in one class are a compile error.

</details>


<details>
<summary>Solution 5</summary>

1. `init` should be `Init` (capital I), otherwise the hook is never called.
2. `puts` should be `Puts` (capital P).
3. `puts("Loaded")` is missing its semicolon.
4. `player.ChatMessage("Hi!);` has no closing double quote, so the string never ends.
5. The final closing brace for the namespace is missing: there is one `}` too few.

Corrected code:

*Fragment, not a complete file:*

```csharp
namespace Oxide.Plugins
{
    [Info("Broken", "Me", "1.0.0")]
    public class Broken : RustPlugin
    {
        private void Init()
        {
            Puts("Loaded");
        }

        [ChatCommand("hi")]
        private void HiCommand(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("Hi!");
        }
    }
}
```

</details>


## Knowledge check

**Question:** What does the semicolon at the end of `Puts("Loaded");` do?

- It makes the text appear in chat instead of the console
- It ends the statement, the way a full stop ends a sentence
- It starts a comment
- It tells the compiler to run the line twice

<details>
<summary>Show the answer</summary>

**Answer:** It ends the statement, the way a full stop ends a sentence

In C# most statements end with a semicolon. Without it the compiler cannot tell where one instruction stops and the next begins.

</details>


**Question:** You name the file `syntaxtour.cs` but the class is `SyntaxTour`. What is the most likely result?

- Nothing, because capital letters never matter
- The plugin loads with a different name
- Oxide reports that the file name must match the main class and does not load the plugin
- The server restarts

<details>
<summary>Show the answer</summary>

**Answer:** Oxide reports that the file name must match the main class and does not load the plugin

C# is case-sensitive, and the Oxide loader requires the file name to equal the main class name.

</details>


**Question:** What does a pair of curly braces do?

- It marks text that the compiler ignores
- It sends text to chat
- It groups statements into a block, and every opening brace needs a matching closing brace
- It declares a comment

<details>
<summary>Show the answer</summary>

**Answer:** It groups statements into a block, and every opening brace needs a matching closing brace

Braces mark the start and end of namespaces, classes, methods and other blocks. An unmatched brace is a compile error.

</details>


**Question:** Which line should you NOT use in an Oxide plugin?

- `namespace Oxide.Plugins`
- `namespace uMod.Plugins`
- `public class SyntaxTour : RustPlugin`
- `[Info("Syntax Tour", "Your Name", "1.0.0")]`

<details>
<summary>Show the answer</summary>

**Answer:** `namespace uMod.Plugins`

Oxide rejects the uMod namespace and reports that the file is a uMod plugin, not an Oxide plugin.

</details>


**Question:** Why might a method named `oninitialized` never run?

- Methods in lower case run too early
- Hooks are found by exact name and C# is case-sensitive, so the spelling must be `OnServerInitialized`
- The compiler removes methods that start with "on"
- Hooks only run on Carbon

<details>
<summary>Show the answer</summary>

**Answer:** Hooks are found by exact name and C# is case-sensitive, so the spelling must be `OnServerInitialized`

The server looks for a method with the exact hook name. A different spelling is just an ordinary method that nothing calls.

</details>


## Further reading

- [A tour of the C# language](https://learn.microsoft.com/en-us/dotnet/csharp/tour-of-csharp/): Microsoft's overview, with links to the beginner tutorials and the language reference.
- [Beginner C# tutorials](https://learn.microsoft.com/en-us/dotnet/csharp/tour-of-csharp/tutorials/): an in-browser Hello World and a beginner series for extra practice.
- [Built-in types](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/builtin-types/built-in-types): the type keywords you meet in the next lesson.
- [C# language versioning](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/language-versioning): explains why the default language version depends on the target framework.
- [C# version history](https://learn.microsoft.com/en-us/dotnet/csharp/whats-new/csharp-version-history): which syntax arrived in which version, useful for spotting newer code to avoid.
- [Oxide: My first plugin](https://docs.oxidemod.com/guides/developers/my-first-plugin): the official walkthrough of a minimal plugin. It shows a file-scoped namespace, which this course avoids; use the block form shown here.

Next: [Variables and data types](Academy-L008-Variables-and-data-types).


---

← [L006 Planning your first plugin](Academy-L006-Planning-your-first-plugin) | [L008 Variables and data types](Academy-L008-Variables-and-data-types) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
