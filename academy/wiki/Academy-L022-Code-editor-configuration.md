[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L022 Code editor configuration

| | |
| --- | --- |
| Module | 3 · Development environment |
| Level | Beginner |
| Time | About 35 minutes |
| Framework | General |

**What you will learn**

- Choose between Visual Studio Code, Visual Studio and JetBrains Rider
- Write an .editorconfig file that keeps indentation and line endings consistent
- Configure VS Code workspace settings for C# files
- Use workspace trust and extension choices to keep the editor safe

**Before you start**

- [L020 Windows development setup](Academy-L020-Windows-development-setup)
- [L021 Ubuntu development setup](Academy-L021-Ubuntu-development-setup)


## In plain English

A code editor is a text editor that understands programming languages. It colours words by meaning, finishes names for you, warns you about mistakes as you type and can tidy the layout of your code. All of that is free help, but only if it is configured. Without settings, two editors on two computers will use different indentation, different line endings and different file encodings, and your plugin repository fills with meaningless differences.

Three terms appear in this lesson:

- **Indentation** is the space at the start of a line that shows which lines belong together. C# does not need it to run, but humans do. The Academy uses four spaces per level.
- **Line endings** are the invisible characters that end each line. Windows traditionally uses two (carriage return and line feed, written CRLF); Linux and macOS use one (line feed, LF). Mixed line endings make files look changed in version control when nothing changed.
- **Encoding** is how characters are stored as bytes. UTF-8 is the common, safe choice and supports letters from many languages, which matters for chat messages.

An **EditorConfig** file (named `.editorconfig`) is a small text file that states these rules for a whole folder. Many editors read it automatically, so the rules follow the project rather than the person.

## Compatibility and framework notes

The editor setup is the same for Oxide and Carbon plugins. What differs is how the project references the server's code, covered in lesson [Assemblies and project references](Academy-L023-Assemblies-and-project-references).

- **Editors the frameworks name.** Oxide's development-environment page lists Visual Studio, Visual Studio Code and JetBrains Rider. Carbon's project guide assumes Visual Studio 2022 and mentions Rider.
- **VS Code.** Microsoft's setup page names the C# Dev Kit (`ms-dotnettools.csdevkit`) as the extension. The Marketplace page says it installs the C# extension (`ms-dotnettools.csharp`) automatically, which uses the .NET Install Tool, and that it lists a .NET 10 SDK as a requirement. Its licence follows Visual Studio's model: free for individuals, academia and open-source work; organisations need a Visual Studio subscription or Codespaces.
- **Rider.** JetBrains states Rider is free for individual non-commercial use (learning, hobby projects, open source without commercial benefit); commercial use needs a paid licence.
- **Visual Studio Community.** Its exact licence terms were not read for the Academy. Check them before commercial use.
- **C# language level.** The editor's idea of C# can be newer than what Rust plugins use. The Academy teaches conservative C# (lesson [Assemblies and project references](Academy-L023-Assemblies-and-project-references) shows how to pin the language version in a project). This is Academy guidance, not a rule published by Oxide or Carbon.

> **Unverified:** The setting names shown for VS Code (such as `editor.formatOnSave`) are VS Code's own and were not checked against VS Code's documentation for this lesson. Confirm each in the Settings search box if your version differs.

## Step by step

1. **Choose an editor.** For a first plugin, Visual Studio Code is light and free and runs on Windows and Ubuntu. Visual Studio is heavier and Windows-only. Rider is paid for commercial use. You can use any text editor to write a plugin, but only the three above give full C# IntelliSense.

2. **Install the C# Dev Kit in VS Code.** Open the Extensions view with <kbd>Ctrl+Shift+X</kbd>, search `C# Dev Kit`, and check that the publisher is Microsoft. Install it. If you prefer to see exactly what runs, install only the base C# extension and read what each does.

3. **Open a folder, not a single file.** Use File > Open Folder and pick your workspace (for example `C:\Dev\RustPlugins` or `~/dev/rustplugins`). Opening the folder lets the editor see every file and your settings together.

4. **Decide about trust.** VS Code asks whether to trust the authors of the folder. For code you wrote or a repository you created, choose Trust. For a folder you downloaded from the internet, choose to browse in Restricted Mode first (the editor then does not run tasks or some extensions in it).

5. **Create the `.editorconfig` file** from the next section in the root of the workspace.

6. **Create the workspace settings.** Make a folder named `.vscode` in the workspace and put `settings.json` in it, as shown below.

7. **Create the practice plugin** `EditorCheck.cs` from the complete example. Type a deliberate mistake (delete a closing brace) and watch the editor underline it in red. Fix it again.

8. **Test the formatter.** In VS Code open the Command Palette with <kbd>Ctrl+Shift+P</kbd>, type `Format Document` and press <kbd>Enter</kbd> (the shortcut is shown beside the command and differs between Windows and Ubuntu). Change the indentation by hand first so you can see the difference.

9. **Check line endings.** The status bar at the bottom right shows `LF` or `CRLF`. Click it to switch. With the settings below, new files use LF.

10. **Optional: generate a .NET-flavoured editorconfig.** In a project folder, `dotnet new editorconfig` creates a longer file with C# style rules. Microsoft's template page lists this, and `dotnet new gitignore` for lesson [Git and version control](Academy-L024-Git-and-version-control). Read the generated file before keeping it.

## Complete example

First, `.editorconfig`, in the workspace root:

```text
# EditorConfig: https://editorconfig.org
root = true

[*]
charset = utf-8
end_of_line = lf
indent_style = space
indent_size = 4
insert_final_newline = true
trim_trailing_whitespace = true

[*.{json,md,yml,yaml}]
indent_size = 2

[*.{bat,cmd,ps1}]
end_of_line = crlf
```

The `.vscode/settings.json` file:

```json
{
  "files.encoding": "utf8",
  "files.eol": "\n",
  "files.trimTrailingWhitespace": true,
  "files.insertFinalNewline": true,
  "editor.insertSpaces": true,
  "editor.tabSize": 4,
  "editor.rulers": [100],
  "editor.formatOnSave": false,
  "[csharp]": {
    "editor.defaultFormatter": "ms-dotnettools.csharp",
    "editor.formatOnSave": true
  },
  "files.watcherExclude": {
    "**/bin/**": true,
    "**/obj/**": true
  },
  "search.exclude": {
    "**/bin": true,
    "**/obj": true
  }
}
```

A tiny plugin to practise on. It is a complete Oxide-style file named after its class, like every plugin in this course. Lesson [Creating an empty plugin](Academy-L026-Creating-an-empty-plugin) explains each line.

**EditorCheck.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("EditorCheck", "YourName", "1.0.0")]
    [Description("Prints one line when the server has started, to check the editor setup.")]
    public class EditorCheck : RustPlugin
    {
        private void OnServerInitialized()
        {
            Puts("EditorCheck: the server has finished starting.");
        }
    }
}
```

This is source-reviewed only: not compiled, not executed, not runtime-qualified, and it is for Oxide-style loading (Carbon loads Oxide-style source plugins too; that is unverified for this exact file).

## How the code works

**`.editorconfig`.** `root = true` stops editors looking for rules in parent folders. `[*]` applies the following lines to every file. `charset`, `end_of_line` and the indent lines are standard EditorConfig properties. The `[*.{json,md,yml,yaml}]` section uses two spaces for data and documents, which is the usual convention. The last section keeps Windows batch and PowerShell files in CRLF, because those tools expect Windows line endings.

**`settings.json`.** The first group sets encoding, line ending, trimming of trailing spaces and a final newline. The `[csharp]` block applies only to C# files: it names the formatter and turns on formatting at save. `editor.rulers` draws a vertical line at column 100, a gentle limit for line length. The `watcherExclude` and `search.exclude` blocks hide `bin` and `obj` folders (build output) from file watching and search, which keeps the editor fast.

**`EditorCheck.cs`.** The file has one **namespace** (a named folder for code) called `Oxide.Plugins`, which Oxide's loader expects. `[Info(...)]` is an **attribute**: a label on a class that gives its title, author and version, which must look like `1.0.0`. `[Description(...)]` is an optional description. The class declaration is on one line and the class name matches the file name, which Oxide requires. The class has no constructor. `OnServerInitialized` is a **hook**: a method the framework calls when the server has finished starting. `Puts` prints a line to the server console.

## Expected behavior

- Opening the workspace should offer the Dev Kit prompts and show the folder tree. Saving `EditorCheck.cs` should colour the code. Until the project references from lesson [Assemblies and project references](Academy-L023-Assemblies-and-project-references) exist, you may still see red squiggles under the framework names (`RustPlugin`, `Info`, `Puts`), because the editor cannot see the server's DLLs yet. They do not mean the plugin is wrong.
- The status bar should show UTF-8 and `LF`.
- Formatting on save should re-indent the file to four spaces per level.
- If you copy the file to the server's plugin folder and the framework loads it, you should see the `Puts` line in the console after the server finishes starting. Reading that console is lesson [Reading logs and the console while developing](Academy-L103-Reading-logs-and-the-console-while-developing).

## Common mistakes

- **Opening a single file instead of the folder.** Settings in `.vscode` and `.editorconfig` are then ignored.
- **A file named `editorconfig` or `.editorconfig.txt`.** Windows hides extensions by default. The name must be exactly `.editorconfig`.
- **Tabs and spaces mixed.** Visible as ragged lines. Set `indent_style = space`.
- **Putting secrets in `settings.json`** and committing it. Workspace settings are plain text and often shared.
- **Installing a second formatter** for C#. Two formatters fight over each file at save.
- **Expecting red squiggles to be gone before references exist.** Names like `RustPlugin` come from the server's DLLs, which the editor cannot see yet.
- **Using a newer language than the server supports.** The editor may accept syntax that the server's compiler or runtime does not. Stay with plain C# (lesson [Assemblies and project references](Academy-L023-Assemblies-and-project-references)).

## Troubleshooting

| Symptom | Likely cause and fix |
| --- | --- |
| No IntelliSense at all | The C# extension is still loading, or no project is open. Open the folder and wait. Check the Output panel for the C# language server. |
| `.editorconfig` seems ignored | The file name has the wrong extension, or the editor needs the EditorConfig support for your version. Restart the editor. |
| Format on save does nothing | Another formatter is selected. Check `editor.defaultFormatter` for C#. |
| Line endings keep changing to CRLF | Git may convert them. See lesson [Git and version control](Academy-L024-Git-and-version-control). |
| The editor is slow on big folders | Exclude `bin`, `obj` and log folders from watching and search, as in the settings above. |
| "Restricted Mode" blocks features | You declined trust. Trust only folders you created or reviewed. |

## Security considerations

**Naive version.** You install an extension called something like "Rust Plugin Superpack" from an unknown publisher, trust every folder you open, and add a task that deploys the file to your live server automatically each time you press save, with the server password written in `tasks.json`.

**Why that is unsafe.** An editor extension is a program running with your account's access to your files, tokens and network. An unknown publisher can read your workspace. Automatic tasks inside a downloaded folder can run commands as soon as you trust it. Auto-deploying on every save means a half-typed mistake is loaded into a live server, and a password in a settings file is copied into every backup, repository and screenshot.

**Safer version.**

- Install extensions only from publishers you recognise (check the publisher name, install count and source). The Dev Kit's publisher is Microsoft.
- Use Restricted Mode for folders you did not write.
- Never put credentials in `settings.json`, `tasks.json` or any file under version control. Use the operating system's own secret store, or type secrets at a prompt.
- Deploy by hand or by a script you read and understand (lesson [Plugin directories and deployment](Academy-L025-Plugin-directories-and-deployment)), and only to your development server.
- If you use settings sync, check what the editor syncs and to which account.

## Performance considerations

The C# language service reads every file in the workspace and may use a few gigabytes of memory. Open the project folder, not your whole drive. Exclude `bin`, `obj` and big log folders from file watching and search, as `settings.json` above does. Turn off extensions you do not use for C#. A very large file can make formatting at save slower, so keep plugins in several small, well-named methods. Carbon documents `.cszip` packages that split one plugin over several files; this lesson does not document an Oxide equivalent.

## Practice exercises

1. Create `.editorconfig` and `.vscode/settings.json` in a new workspace folder, and open the folder in your editor.
2. Open `EditorCheck.cs`, break the indentation on purpose, and format it. What changed?
3. Change `.editorconfig` so C# files use tabs instead of spaces. Describe what the editor does, then change it back.
4. Add a rule that sets `end_of_line = crlf` for `*.txt` files only.
5. Explain in three sentences why you should not commit a `settings.json` that contains a server password.

## Exercise solutions

<details>
<summary>Solution 1</summary>

You should see the folder tree with a `.vscode` folder and `.editorconfig` at the top. If the editor ignores them, check the exact file names and that you opened the folder.

</details>


<details>
<summary>Solution 2</summary>

After formatting, each nested block moves to four spaces per level and trailing spaces disappear. The shape of the code (what is inside what) does not change.

</details>


<details>
<summary>Solution 3</summary>

Add a section such as:

```text
[*.cs]
indent_style = tab
```

New lines then start with a tab character. Mixed files will look uneven until formatted. Change it back to `indent_style = space` to restore the Academy's convention.

</details>


<details>
<summary>Solution 4</summary>

```text
[*.txt]
end_of_line = crlf
```

The status bar for a `.txt` file should show CRLF for new files.

</details>


<details>
<summary>Solution 5</summary>

A password in a file is copied everywhere the file goes: Git history, backups, screenshots, shared folders. Anyone who reads a copy can use it, and removing it later does not remove it from old copies. Passwords belong in a secret store or are typed when needed.

</details>


## Knowledge check

**Question:** What does a `.editorconfig` file do?

- It compiles the plugin
- It records indentation, line-ending and encoding rules that editors read automatically
- It installs the C# extension

<details>
<summary>Show the answer</summary>

**Answer:** It records indentation, line-ending and encoding rules that editors read automatically

EditorConfig keeps style consistent across editors and computers.

</details>


**Question:** Which extension does Microsoft's VS Code C# setup page name?

- ms-vscode.cpptools
- ms-dotnettools.csdevkit
- oxide.rustplugin

<details>
<summary>Show the answer</summary>

**Answer:** ms-dotnettools.csdevkit

C# Dev Kit has the id ms-dotnettools.csdevkit and installs the C# extension automatically.

</details>


**Question:** Why open a folder rather than a single file?

- Workspace settings and the editorconfig file apply, and the editor can see the whole project
- A single file cannot contain C#
- The server needs the folder open

<details>
<summary>Show the answer</summary>

**Answer:** Workspace settings and the editorconfig file apply, and the editor can see the whole project

Settings and project context are folder-based.

</details>


**Question:** Which is the safest choice for a folder you just downloaded?

- Trust it immediately so everything works
- Open it in Restricted Mode and read it before trusting it
- Delete the editor

<details>
<summary>Show the answer</summary>

**Answer:** Open it in Restricted Mode and read it before trusting it

Trust lets tasks and extensions run code from the folder.

</details>


## Further reading

- [EditorConfig](https://editorconfig.org/) for the file format and the properties used above.
- [VS Code: C# getting started](https://code.visualstudio.com/docs/csharp/get-started) for installing the Dev Kit and creating a project.
- [C# Dev Kit on the Marketplace](https://marketplace.visualstudio.com/items?itemName=ms-dotnettools.csdevkit) for the extension id, requirements and licence summary.
- [JetBrains Rider](https://www.jetbrains.com/rider/) for its free non-commercial licence and trial.
- [Microsoft: dotnet new templates](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-new-sdk-templates) for `dotnet new editorconfig` and `dotnet new gitignore`.
- [Oxide docs: development environment](https://docs.oxidemod.com/guides/developers/development-environment) for the editors and references Oxide lists.


---

← [L021 Ubuntu development setup](Academy-L021-Ubuntu-development-setup) | [L023 Assemblies and project references](Academy-L023-Assemblies-and-project-references) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
