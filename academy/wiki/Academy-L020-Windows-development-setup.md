[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L020 Windows development setup

| | |
| --- | --- |
| Module | 3 · Development environment |
| Level | Beginner |
| Time | About 45 minutes |
| Framework | General |

**What you will learn**

- Install the current .NET SDK with winget and confirm it
- Install Visual Studio Code with the C# Dev Kit extension, or choose another editor
- Create a short workspace folder away from synced and system folders
- Run a PowerShell check script that reports every tool

**Before you start**

- [L019 Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer)
- Windows 11 with an internet connection


## In plain English

A plugin for Rust is a single text file ending in `.cs`, and the server compiles it for you. So why install anything at all? Because a good **code editor** shows you mistakes while you type, completes names for you and lets you search a whole project. Those helpers are called **IntelliSense**, and they need two more things: a **compiler toolkit** that understands C# (the .NET SDK, short for software development kit) and a list of the game's code to check names against (lesson [Assemblies and project references](Academy-L023-Assemblies-and-project-references)).

You will install four things on Windows:

- the **.NET SDK**, which includes the `dotnet` command-line tool;
- a **code editor**: Visual Studio Code with the C# Dev Kit extension is the Academy's default, and Visual Studio or JetBrains Rider are alternatives;
- **Git**, the version-control tool used in lesson [Git and version control](Academy-L024-Git-and-version-control);
- **PowerShell**, which Windows already has. You type commands into it and it prints answers.

The installs use **winget**, Microsoft's package manager. A package manager downloads and installs a program from a list of known packages, which is safer and more repeatable than clicking through random download pages.

> **Note:** You do not need the .NET SDK for the Rust server to run your plugin. The server has its own compiler. The SDK is for your editor and for building a reference project, which gives you red squiggly underlines for mistakes before you copy the file to the server.

## Compatibility and framework notes

This lesson is general: the same editor setup serves Oxide and Carbon plugins. What differs is the project reference setup in lesson [Assemblies and project references](Academy-L023-Assemblies-and-project-references).

- **Target framework.** Rust plugins run on the .NET Framework 4.x profile (named `net48`) used by Unity's Mono runtime. Your editor project should therefore target `net48` even though the SDK you install is modern. Oxide's documentation lists Rust as targeting `net48`, and Carbon's guide has you choose .NET Framework 4.8.
- **SDK version.** Neither Oxide nor Carbon publishes which SDK version to install for plugin editing. The Academy suggests the current long-term-support release. As of 2026-12-15 that is .NET 10: .NET 8 and .NET 9 reached the end of support on 2026-11-10. This is Academy guidance, inferred rather than documented by Oxide or Carbon.
- **.NET Framework 4.8 itself** is preinstalled on Windows 11 according to Microsoft's framework documentation. Building a `net48` project with the modern SDK needs reference assemblies from a NuGet package (explained in lesson [Assemblies and project references](Academy-L023-Assemblies-and-project-references)).
- **Visual Studio.** If you choose Visual Studio instead of Visual Studio Code, Microsoft's page pairs .NET 10 with Visual Studio 2026 (18.0 or later), and .NET 9 and .NET 8 with Visual Studio 2022 17.12 and 17.8. Carbon's guide assumes Visual Studio 2022. Visual Studio's own workload called ".NET desktop development" brings in the .NET Framework targeting components.

> **Unverified:** The winget package ids for Visual Studio Code and Git were not confirmed for this lesson. The id for the .NET SDK (`Microsoft.DotNet.SDK.10`) comes from Microsoft's installation page. For the others, use `winget search` to confirm the id before installing, as shown in the steps.

> **Unverified:** Whether a `net48` class library builds on a given machine with only the reference-assemblies package has not been run by the Academy.

## Step by step

All commands are typed into PowerShell. To open it, press <kbd>Win</kbd>, type `PowerShell`, and press <kbd>Enter</kbd>. A normal (non-administrator) window is enough for most steps. Installing the .NET SDK system-wide asks Windows for permission, and you will see a prompt.

1. **Check that winget exists.** Windows 11 normally includes it.

   ```powershell
   winget --version
   ```

   If this prints a version number, continue. If PowerShell says the command is not recognised, install or update "App Installer" from the Microsoft Store, then close and reopen PowerShell.

2. **Install the current .NET SDK.** Microsoft's installation page gives this command and notes that the winget id follows the pattern `Microsoft.DotNet.SDK.<number>`.

   ```powershell
   winget install Microsoft.DotNet.SDK.10
   ```

   Accept the licence prompts if winget shows them. Close PowerShell and open a new window, because an open window does not see programs installed after it started.

3. **Confirm the SDK.** `dotnet --list-sdks` prints one line per installed SDK and `dotnet --list-runtimes` prints the runtimes.

   ```powershell
   dotnet --list-sdks
   dotnet --list-runtimes
   ```

   You should see a line starting with `10.` in the first list.

4. **Choose an editor.** The Academy's default is Visual Studio Code. Search for it with winget and read the id it prints before installing:

   ```powershell
   winget search "Visual Studio Code"
   ```

   Install the entry named Microsoft Visual Studio Code with `winget install <Id>`, replacing `<Id>` with the id shown. You can also download VS Code from its official page (listed under Further reading). Rider and Visual Studio are covered in lesson [Code editor configuration](Academy-L022-Code-editor-configuration).

5. **Install the C# Dev Kit extension.** Open VS Code, press <kbd>Ctrl+Shift+X</kbd> to open the Extensions view, type `C# Dev Kit`, and install the one published by Microsoft (id `ms-dotnettools.csdevkit`). It installs the base C# extension (`ms-dotnettools.csharp`) automatically. The Marketplace page says it is free for individuals, academic use and open-source work, under the same terms as Visual Studio Community, and organisations need other licences. Read the licence yourself before using it for a business.

6. **Install Git.** Search, then install:

   ```powershell
   winget search Git
   ```

   Pick the entry named Git whose publisher is the Git project (read the publisher column) and install it with `winget install <Id>`. Close PowerShell and open a new window. Then check:

   ```powershell
   git --version
   ```

7. **Create a short workspace folder.** Windows can hit a 256-character path limit, and Carbon's own guide warns about it. Use a short path on a local disk, not inside OneDrive and not inside the server's folder:

   ```powershell
   New-Item -ItemType Directory -Force -Path C:\Dev\RustPlugins | Out-Null
   Set-Location C:\Dev\RustPlugins
   ```

8. **Tell Git who you are.** Commits record a name and an email address. Use a name and an address you are happy to see on public repositories. A GitHub private no-reply address is an option.

   ```powershell
   git config --global user.name "Your Name"
   git config --global user.email "you@example.com"
   ```

9. **Run the check script** from the next section and read what it reports.

10. **Locate the development server.** If you built one with the installer (lesson [Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer)), note its folder. It is under your LocalAppData folder, by default `WildCatRustServer`. Print the real path with:

    ```powershell
    Join-Path $env:LOCALAPPDATA "WildCatRustServer"
    ```

    Write it in your plan; lesson [Assemblies and project references](Academy-L023-Assemblies-and-project-references) needs it.

## Complete example

This lesson is about tools, not plugin code, so the worked example is a PowerShell script. Save it as `Check-DevTools.ps1` in `C:\Dev\RustPlugins`. It only reads: it installs nothing and changes nothing.

```powershell
# Check-DevTools.ps1 - reports which development tools PowerShell can find.
# It changes nothing on the computer.

function Show-Tool([string]$Label, [string]$Command, [string]$Argument) {
    if (-not (Get-Command $Command -ErrorAction SilentlyContinue)) {
        Write-Host ('{0,-14} MISSING (install it, then open a new PowerShell window)' -f $Label)
        return
    }

    $text = (& $Command $Argument 2>$null | Select-Object -First 3) -join '; '
    if ([string]::IsNullOrWhiteSpace($text)) { $text = 'found, but printed nothing' }
    Write-Host ('{0,-14} OK      {1}' -f $Label, $text)
}

Show-Tool 'winget'        'winget' '--version'
Show-Tool '.NET SDKs'     'dotnet' '--list-sdks'
Show-Tool '.NET runtimes' 'dotnet' '--list-runtimes'
Show-Tool 'git'           'git'    '--version'
Show-Tool 'VS Code'       'code'   '--version'

$here = (Get-Location).Path
Write-Host ''
Write-Host "Workspace path: $here"
if ($here.Length -gt 60) { Write-Host 'WARNING: this path is long. Windows limits paths to about 256 characters.' }
if ($here -match 'OneDrive|Dropbox|Google Drive') { Write-Host 'WARNING: this folder looks synced. Build files change constantly.' }
```

Run it with:

```powershell
.\Check-DevTools.ps1
```

If Windows says running scripts is disabled, you can run the single script in a one-off way without changing your saved policy:

```powershell
powershell -NoProfile -ExecutionPolicy RemoteSigned -File .\Check-DevTools.ps1
```

## How the code works

- `function Show-Tool` is a **function**: a named, reusable block of instructions. It takes three **parameters**: a label to print, the name of the program to look for, and one argument to give that program. The last five lines before the workspace check call it once per tool.
- `Get-Command $Command -ErrorAction SilentlyContinue` asks PowerShell whether a program with that name can be found, without printing an error if it cannot. The `if` block prints MISSING and `return` leaves the function early, so a missing tool never produces an ugly red error.
- `& $Command $Argument` runs the program (the `&` is PowerShell's call operator, which runs a command held in a variable). `2>$null` hides error text. `Select-Object -First 3` keeps the output short, because `dotnet --list-sdks` prints one line per SDK, and `-join '; '` glues the lines into one.
- The last block reads the current folder with `Get-Location` and warns if the path is long or looks like a synced folder. These warnings come from the advice in the steps, not from a rule in the tools.
- The script never calls `winget install` or edits settings, so reading it is enough to know it is safe to run.

## Expected behavior

If the tools are installed, each line in the script's output should start with the label, then `OK`, then a version or a list: a `10.` SDK line, a git version and a VS Code version with a commit id. A missing tool shows `MISSING`. If you just installed something and still see `MISSING`, close PowerShell and open a new window.

## Common mistakes

- **Not reopening PowerShell.** An already open window keeps the old list of programs, so a newly installed tool seems missing.
- **Installing an old SDK.** The installation page for Windows lists .NET 8 and 9 files, but both reached end of support on 2026-11-10. Prefer .NET 10.
- **Confusing the SDK with the plugin runtime.** Installing .NET 10 does not make plugins run on .NET 10. The server still runs Unity's Mono with the .NET Framework profile.
- **Choosing a long or synced folder.** A project under a long path or in a cloud-synced folder produces confusing file errors and constant syncing of `bin` and `obj` folders.
- **Using a work email for a hobby repository** in `git config`. Commits keep the address.
- **Running the installer's wizard as administrator.** That is the server installer's rule, not the editor's, but it is a common mix-up when many tools are installed at once.

## Troubleshooting

| Symptom | Likely cause and fix |
| --- | --- |
| `winget` is not recognised | Install or update App Installer from the Microsoft Store, then reopen PowerShell. |
| `dotnet` is not recognised after install | Close and reopen PowerShell; check `Get-Command dotnet`. |
| `dotnet --list-sdks` prints nothing | Only a runtime is installed. Install the SDK id, not a runtime id. |
| VS Code is installed but `code` is not recognised | Reopen PowerShell. If it still fails, use the Start menu to open VS Code instead of the `code` command. |
| The C# Dev Kit asks to sign in | Its page says it follows Visual Studio licence terms and involves a sign-in. Read the terms or use another editor. |
| Script policy blocks `.ps1` files | Use the one-off command shown above. Do not disable protections system-wide. |
| Paths longer than about 256 characters fail | Move the workspace to `C:\Dev` and shorten folder names. |

## Security considerations

**Naive version.** Following a forum post, you run `Set-ExecutionPolicy Unrestricted`, download an "all-in-one Rust plugin developer kit" from a file-sharing link, and run its installer as administrator.

**Why that is unsafe.** An unrestricted policy lets any script run, including ones you did not read. A bundle from an unknown publisher can contain anything: a program that reads your browser sessions, or code that changes your Git configuration. Administrator rights give such a program control of the whole computer. Development machines hold valuable things: tokens for GitHub, access to your server, sometimes payment accounts.

**Safer version.**

- Install tools from their publishers' own pages or from winget, and read the package name and publisher that winget prints before you accept.
- Leave the execution policy at the default. When you need to run one script, read it first and use a single-run option like the command above.
- Use a normal account for editing. Approve an elevation prompt only for an installer you chose on purpose, such as the .NET SDK, and read the publisher name it shows.
- Keep tokens, passwords and RCON secrets out of the workspace. They do not belong in plugin source files or repositories (lesson [Git and version control](Academy-L024-Git-and-version-control)).
- Sign in to the C# Dev Kit only with an account you control and only if you accept its licence.

## Performance considerations

An editor with the C# language service is memory-hungry: allow a few gigabytes while it indexes a project. Running the editor, a browser, the Rust client and the dedicated server on one Windows computer can exhaust 16 GiB of RAM, so use a small world and a low player limit on your development server, and close the client when you are only editing. Keep the workspace on a local solid-state disk. Antivirus scanners slow down folders full of build files; do not turn protection off, but you can ask the scanner's own settings whether it needs to scan your build output continuously. Cloud-synced folders are also slow, because every build rewrites many files.

## Practice exercises

1. Install the SDK and run `dotnet --list-sdks`. Copy the output into a notes file.
2. Save `Check-DevTools.ps1` and run it. Which lines are `OK`? Install one missing tool and run it again.
3. Change the script so it prints a clear line saying "No SDK found" when `dotnet` exists but `dotnet --list-sdks` prints nothing.
4. Add a check that prints a warning if the folder `$env:LOCALAPPDATA\WildCatRustServer` does not exist.
5. Explain in your own words why `dotnet` can be installed but your plugin still runs on the `net48` profile.

## Exercise solutions

<details>
<summary>Solution 1</summary>

The output has one line per SDK, for example a version beginning `10.` followed by a path in square brackets. The exact numbers depend on your install date. If the list is empty, you installed only a runtime or the PowerShell window was open before the install.

</details>


<details>
<summary>Solution 2</summary>

A fresh Windows 11 PC usually shows `winget` OK and the others MISSING until installed. After installing Git and reopening PowerShell, the `git` line should change to OK.

</details>


<details>
<summary>Solution 3</summary>

Add before the final block:

```powershell
if (Get-Command dotnet -ErrorAction SilentlyContinue) {
    $sdks = dotnet --list-sdks 2>$null
    if (-not $sdks) { Write-Host 'No SDK found: only a runtime is installed.' }
}
```

The outer `if` skips the check when `dotnet` is missing altogether, because that case already prints MISSING. An empty variable is treated as false in PowerShell, so the message only appears when the SDK list is empty.

</details>


<details>
<summary>Solution 4</summary>

```powershell
$server = Join-Path $env:LOCALAPPDATA 'WildCatRustServer'
if (-not (Test-Path -LiteralPath $server)) { Write-Host "No development server folder at $server" }
```

`Test-Path` returns true or false. `-LiteralPath` stops PowerShell treating characters such as square brackets as wildcards.

</details>


<details>
<summary>Solution 5</summary>

The SDK is a toolkit for building programs on your computer. Your plugin is not built by you at all: the server's compiler builds it and loads it into the game, which runs on Unity's Mono with the .NET Framework 4.x class library. The editor project targets `net48` so that its code checks match what the server offers.

</details>


## Knowledge check

**Question:** Which command lists installed .NET SDKs?

- dotnet --sdk
- dotnet --list-sdks
- winget list sdk

<details>
<summary>Show the answer</summary>

**Answer:** dotnet --list-sdks

Microsoft's Ubuntu and Windows pages show `dotnet --list-sdks` and `dotnet --list-runtimes`.

</details>


**Question:** Which .NET release was the current long-term-support version on 2026-12-15?

- .NET 8
- .NET 9
- .NET 10

<details>
<summary>Show the answer</summary>

**Answer:** .NET 10

.NET 8 and 9 reached end of support on 2026-11-10; .NET 10 is supported until 2028-11-14.

</details>


**Question:** Why does PowerShell not find a program you installed a minute ago?

- The open window was started before the install and has the old list of programs
- winget removes programs after a minute
- PowerShell can only see programs in C:\Dev

<details>
<summary>Show the answer</summary>

**Answer:** The open window was started before the install and has the old list of programs

Reopen PowerShell so it reads the updated environment.

</details>


**Question:** What is the safest way to run a downloaded script once on a default Windows setup?

- Set the execution policy to Unrestricted for the whole computer
- Run it as administrator without reading it
- Read it first and run it with a one-off policy option for that single run

<details>
<summary>Show the answer</summary>

**Answer:** Read it first and run it with a one-off policy option for that single run

A narrow, single-run setting leaves your saved protections in place.

</details>


## Further reading

- [Microsoft: Install .NET on Windows](https://learn.microsoft.com/en-us/dotnet/core/install/windows) for the winget ids, the support table and the Visual Studio pairing.
- [Microsoft: .NET Framework versions and dependencies](https://learn.microsoft.com/en-us/dotnet/framework/install/versions-and-dependencies) for the statement that .NET Framework 4.8 is preinstalled on Windows 11 and the Visual Studio workload names.
- [VS Code: C# getting started](https://code.visualstudio.com/docs/csharp/get-started) for installing the C# Dev Kit and creating a project.
- [C# Dev Kit on the Marketplace](https://marketplace.visualstudio.com/items?itemName=ms-dotnettools.csdevkit) for the extension id and the licence summary.
- [Oxide docs: development environment](https://docs.oxidemod.com/guides/developers/development-environment) for the editors Oxide lists and the libraries to reference.


---

← [L019 Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer) | [L021 Ubuntu development setup](Academy-L021-Ubuntu-development-setup) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
