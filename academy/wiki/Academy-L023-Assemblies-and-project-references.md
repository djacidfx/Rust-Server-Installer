[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L023 Assemblies and project references

| | |
| --- | --- |
| Module | 3 · Development environment |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide and Carbon |

**What you will learn**

- Explain what an assembly, a reference and a project file are
- Create a net48 project that references the server's own assemblies in place
- Use Carbon.targets and DeveloperMode for a Carbon project
- Keep Facepunch and framework DLLs out of your repository and out of anything you share

**Before you start**

- [L020 Windows development setup](Academy-L020-Windows-development-setup)
- [L021 Ubuntu development setup](Academy-L021-Ubuntu-development-setup)
- [L022 Code editor configuration](Academy-L022-Code-editor-configuration)


## In plain English

When you write `BasePlayer` or `Puts` in a plugin, the editor needs to know where those names come from. They are not part of C# itself. They live in **assemblies**: compiled packages of code, stored in files ending in `.dll` (dynamic-link library). Rust's own code is in assemblies such as `Assembly-CSharp.dll`. Unity's code is in `UnityEngine*.dll`. The framework's code is in `Oxide.Core.dll` and `Oxide.Rust.dll`, or in Carbon's files.

A **reference** is an instruction that says "when you check this project, also look inside that assembly". A **project file** (ending `.csproj`) is a small XML file that lists the references, which .NET version to target and which source files belong to the project. XML is a text format made of nested tags such as `<Name>value</Name>`.

References have one job in this course: **IntelliSense and error checking in your editor**. The server compiles your plugin from the `.cs` source file and links it against its own copies of the same assemblies. So the project you create here is a **reference project**. Its build output is not what you deploy. You copy the `.cs` file to the server's plugin folder (lesson [Plugin directories and deployment](Academy-L025-Plugin-directories-and-deployment)).

There is one rule above all in this lesson: **the game's DLLs belong to the server install they came from. Reference them where they are. Never copy them into a repository, a zip, a chat or an issue.** Section after section below keeps to that rule.

## Compatibility and framework notes

This lesson targets both frameworks, with one route for each.

- **Oxide (manual references).** Oxide's development-environment page lists the commonly referenced files: `Oxide.Core.dll`, `Oxide.Rust.dll`, `Assembly-CSharp.dll` and `UnityEngine.dll`. In Visual Studio you use Add Reference > Browse; in Rider, Add Reference > From disk; in VS Code you add a `<Reference Include="path_to_dll" />` line in an `ItemGroup` of the `.csproj`. The page names no `Managed` folder and no SDK version.
- **Carbon (Carbon.targets and DeveloperMode).** Carbon's project guide has you create a project that targets .NET Framework 4.8, enable `DeveloperMode` in `carbon/config.json`, restart the server so Carbon writes patched assemblies to `carbon/developer/patched_assemblies/`, and import `Carbon.targets` on the second line of the `.csproj`. `Carbon.targets` adds references for everything in `RustDedicated_Data/Managed` and `carbon/developer/patched_assemblies`, and for Carbon's own assemblies under `carbon/managed`.
- **Game members are not documented by either framework.** Oxide documents its own API, not Rust's classes. Community answers say to read the game's types by decompiling `Assembly-CSharp.dll`. Decompiling is for reading only: a decompiled copy of Facepunch's code is also not something to share.
- **The publicizer.** Rust's classes have private and internal members. Oxide's **publicizer** patches the server's assemblies at runtime so plugins can reach those members; it is on by default and only runs if at least one plugin is loaded. Carbon patches and publicizes in memory and writes the result to disk only in Developer Mode. For the editor to accept the same code as the server, it needs the patched copies. Oxide mentions an `OXIDE_PublicizerOutput` option that writes patched DLLs for IDE use, and an `OXIDE_PUBLICIZED` compile symbol.
- **Same-server rule.** Oxide and Carbon cannot be on the same server, so each reference project belongs to one framework and one server install.
- **How the installer helps.** The installer's `game` folder holds the Rust server. On Windows that is `game` inside your installation folder; on Ubuntu it is `/opt/rustserver/game`. Installer-managed servers are for stable builds only. The superseded rc.1 framework installation had limited testing, and 2.0.0 is described in lesson [Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer)), so confirm the framework files exist before you rely on any path below.

> **Unverified:** The exact folder that holds `Oxide.Core.dll` and `Oxide.Rust.dll` on an installer-managed server was not confirmed. Search for them (the steps show how) rather than trusting a path. Likewise whether the installer leaves `Carbon.targets` in the server folder is unconfirmed: it is shipped in the Carbon release archive.

> **Unverified:** Oxide's page lists `Oxide.Core.dll` and `Oxide.Rust.dll`, but `RustPlugin` is built on a base class (`CSharpPlugin`) that may live in another Oxide file, probably `Oxide.CSharp.dll`. If the editor reports that a base type is defined in an assembly that is not referenced, add that file from the list printed in step 2 in the same way. Which Oxide file holds which type was not confirmed.

> **Unverified:** Community advice also lists `Assembly-CSharp-firstpass`, `Facepunch.*`, `Rust.*`, `UnityEngine.CoreModule` and `Newtonsoft.Json` as references that fix missing-namespace errors. That advice is not official documentation and was not checked against a current server.

> **Unverified:** One community report claims Rust's server assemblies changed form so that some DLLs are not readable by an editor. No Facepunch source confirms it, so it is not taught here. If your editor refuses to read a server assembly, ask the framework's community and check the framework's current documentation.

> **Unverified:** Game members such as `BasePlayer.activePlayerList` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

### A. Prepare once

1. **Locate your server's Managed folder.** It should be `RustDedicated_Data/Managed` inside the server folder. Unity's convention puts a game's .NET assemblies there, and Carbon's documentation names the same folder. Search for it:

   ```powershell
   Get-ChildItem -Path "$env:LOCALAPPDATA\WildCatRustServer\game" -Recurse -Filter Assembly-CSharp.dll | Select-Object -ExpandProperty FullName
   ```

   ```bash
   sudo find /opt/rustserver/game -name Assembly-CSharp.dll
   ```

   The folder that contains the printed file is your Managed folder. Replace `WildCatRustServer` and `/opt/rustserver` if you chose another name.

2. **Find the Oxide files** (Oxide route only):

   ```powershell
   Get-ChildItem -Path "$env:LOCALAPPDATA\WildCatRustServer\game" -Recurse -Filter Oxide.*.dll | Select-Object -ExpandProperty FullName
   ```

   ```bash
   sudo find /opt/rustserver/game -name 'Oxide.*.dll'
   ```

   Expect to see `Oxide.Core.dll` and `Oxide.Rust.dll`. If nothing is printed, the framework is not installed yet. Note which folder each printed file is in. If it is the same Managed folder as `Assembly-CSharp.dll`, you need nothing extra. If the Oxide files are in a different folder, also set an environment variable called `OXIDE_DLLS` to that folder in step 3; the project file below uses it when it is set.

3. **Store the folder in an environment variable.** An **environment variable** is a named setting every program you start can read. Putting the path there keeps your personal path out of the project file and out of Git. Set a variable called `RUST_MANAGED` to the Managed folder you found.

   ```powershell
   [Environment]::SetEnvironmentVariable('RUST_MANAGED', 'C:\Users\you\AppData\Local\WildCatRustServer\game\RustDedicated_Data\Managed', 'User')
   ```

   ```bash
   echo 'export RUST_MANAGED="/opt/rustserver/game/RustDedicated_Data/Managed"' >> ~/.profile
   ```

   Replace the example paths with the real ones. If step 2 showed the Oxide files in a different folder, set `OXIDE_DLLS` the same way. Close and reopen the editor so it reads the new value. On Ubuntu, log out and in, or run `source ~/.profile` before starting the editor from that terminal. On Ubuntu the installer's folders belong to the `rustserver` account. Test whether your own account can read the files with `ls` on the Managed folder. The Academy did not confirm what permissions the installer sets there. If your account cannot read them, do not loosen permissions on the server folder to fix it, and do not copy the files elsewhere (see Security). Build the reference project on a machine where you own the server install, such as a Windows development server, or ask in the installer's issue tracker how to give your account read access.

### B. Oxide route

4. **Create the workspace and project.**

   ```bash
   mkdir PluginWorkspace
   cd PluginWorkspace
   dotnet new classlib -n PluginWorkspace -o . -f net10.0
   ```

   The same three lines work in PowerShell and in bash. Run them in a folder of your own, not inside the server folder. The `dotnet new classlib` command creates a class library, and `-f` chooses its target framework. Microsoft's template page does not list `net48` as a value for that option, so you edit the file next.

5. **Replace the generated `.csproj`** with the Oxide project file in the next section and delete the sample `Class1.cs`. Create a folder called `plugins` for your plugin files.

6. **Restore and build** (this downloads the reference-assemblies package):

   ```bash
   dotnet build
   ```

7. **Open the folder** in your editor. Add `plugins/ReferenceCheck.cs` from the example. The red underlines under `RustPlugin`, `Info` and `Puts` should be gone.

### C. Carbon route

8. **Enable Developer Mode.** Stop the server first. Open `carbon/config.json` in the framework's folder under the server's `game` folder and set `DeveloperMode` to `true`. The file is JSON (lesson [JSON fundamentals](Academy-L053-JSON-fundamentals)): keep its commas and quotes exactly as they are, and make a copy of it before editing. Start the server and wait until Carbon has finished starting. `carbon/developer/patched_assemblies/` should now contain patched DLLs.

   The installer manages Carbon's `config.json` itself: its Windows guide says the manager switches Carbon's self-update off in that file before every start, and that a `config.json` that cannot be read stops the start. A broken edit therefore stops your server.

9. **Find `Carbon.targets`.** It ships in the root of the Carbon release archive. Search your server folder:

   ```powershell
   Get-ChildItem -Path "$env:LOCALAPPDATA\WildCatRustServer\game" -Recurse -Filter Carbon.targets | Select-Object -ExpandProperty FullName
   ```

   ```bash
   sudo find /opt/rustserver/game -name Carbon.targets
   ```

10. **Create the project** as in step 4, then replace its `.csproj` with the Carbon version below. Set an environment variable `CARBON_TARGETS` to the full path of `Carbon.targets` in the same way as `RUST_MANAGED`.

11. **Restart the editor** and open the folder. Carbon's guide says to restart the IDE after adding the import.

## Complete example

**Oxide project file**, `PluginWorkspace.csproj`. It is XML, shown in a `text` block. It is source-reviewed only: not built by the Academy.

```text
<Project Sdk="Microsoft.NET.Sdk">

  <PropertyGroup>
    <TargetFramework>net48</TargetFramework>
    <LangVersion>7.3</LangVersion>
    <AssemblyName>PluginWorkspace</AssemblyName>
    <RustManaged Condition="'$(RustManaged)' == ''">$(RUST_MANAGED)</RustManaged>
    <OxideDlls Condition="'$(OXIDE_DLLS)' != ''">$(OXIDE_DLLS)</OxideDlls>
    <OxideDlls Condition="'$(OxideDlls)' == ''">$(RustManaged)</OxideDlls>
  </PropertyGroup>

  <Target Name="CheckRustManaged" BeforeTargets="CoreCompile" Condition="'$(RustManaged)' == ''">
    <Error Text="Set the RUST_MANAGED environment variable to your server's Managed folder." />
  </Target>

  <ItemGroup>
    <PackageReference Include="Microsoft.NETFramework.ReferenceAssemblies" Version="1.0.3" PrivateAssets="all" />
  </ItemGroup>

  <ItemGroup>
    <Reference Include="Oxide.Core">
      <HintPath>$(OxideDlls)/Oxide.Core.dll</HintPath>
      <Private>false</Private>
    </Reference>
    <Reference Include="Oxide.Rust">
      <HintPath>$(OxideDlls)/Oxide.Rust.dll</HintPath>
      <Private>false</Private>
    </Reference>
    <Reference Include="Assembly-CSharp">
      <HintPath>$(RustManaged)/Assembly-CSharp.dll</HintPath>
      <Private>false</Private>
    </Reference>
    <Reference Include="UnityEngine">
      <HintPath>$(RustManaged)/UnityEngine.dll</HintPath>
      <Private>false</Private>
    </Reference>
  </ItemGroup>

</Project>
```

**Carbon project file**, based on the steps in Carbon's guide:

```text
<Project Sdk="Microsoft.NET.Sdk">
  <Import Project="$(CARBON_TARGETS)" />

  <PropertyGroup>
    <TargetFramework>net48</TargetFramework>
    <LangVersion>7.3</LangVersion>
    <AssemblyName>PluginWorkspace</AssemblyName>
  </PropertyGroup>

</Project>
```

> **Unverified:** Carbon's guide describes a .NET Framework class library created in Visual Studio 2022, with the import on the second line. Whether an SDK-style project like the one above works the same way, and whether it needs the reference-assemblies package, has not been run by the Academy. `Carbon.targets` disables the standard library references and supplies Unity's own copies from `RustDedicated_Data/Managed`, so start without the package, and add it only if the editor reports missing .NET Framework 4.8 references.

**A plugin to check the references**, `plugins/ReferenceCheck.cs`, for Oxide-style loading:

**ReferenceCheck.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("ReferenceCheck", "YourName", "1.0.0")]
    [Description("Prints how many players are online when the server starts, to prove the references work.")]
    public class ReferenceCheck : RustPlugin
    {
        private void OnServerInitialized()
        {
            int online = 0;
            foreach (BasePlayer player in BasePlayer.activePlayerList)
            {
                online++;
            }

            Puts("ReferenceCheck: " + online + " player(s) online.");
        }
    }
}
```

This is source-reviewed only: not compiled, not executed, not runtime-qualified. It uses the Oxide namespace, and Carbon loads Oxide-style source plugins, but that is unverified for this file.

## How the code works

**The Oxide project file.**

- `Sdk="Microsoft.NET.Sdk"` selects the modern build system. `TargetFramework` `net48` is the moniker for .NET Framework 4.8, matching the Rust server's runtime.
- `LangVersion` 7.3 is the default C# version for .NET Framework, per Microsoft. Fixing it stops the editor from suggesting newer syntax that the server's runtime may not support. Microsoft advises against `latest` because it changes between machines. This is Academy guidance, and Oxide's compiler default (C# 14 on its develop branch) and Carbon's `Preview` setting do not follow it.
- `RustManaged` copies the environment variable into an MSBuild **property** (a named value inside the project). The `Condition` only fills it when it is empty. `OxideDlls` is the folder for the two Oxide files: it uses `OXIDE_DLLS` when you set that variable and otherwise falls back to the Managed folder.
- The `CheckRustManaged` **target** is a build step that stops with a clear message when the variable is missing, instead of showing dozens of confusing errors.
- The `PackageReference` brings in the net48 reference assemblies from NuGet. `PrivateAssets="all"` keeps the package from flowing into anything built from this project. The NuGet page says the main package has no framework assets itself and lists a net48-specific sibling package, so the editor may pull that in transitively.
- Each `Reference` names an assembly and a `HintPath`, where to find it. `$(RustManaged)` is replaced by your folder. `Private` false means "do not copy this DLL next to my build output", which is how the rule above is kept.

**The Carbon project file.** The first `Import` pulls in Carbon's own build instructions, which add the references. Only the framework target and language version remain here.

**`ReferenceCheck.cs`.** `foreach` repeats its block once for every item in a collection. `BasePlayer.activePlayerList` is the game's collection of connected players (a game member, see the callout above). `online++` adds one each time. The string with `+` joins text and a number. If the references are right, the editor shows no red underline under `BasePlayer`, `RustPlugin`, `Info` or `Puts`.

## Expected behavior

- After the references are in place, opening `ReferenceCheck.cs` should show no unresolved-name errors, and hovering over `BasePlayer` should show the class from the game's assembly.
- `dotnet build` should finish without errors. It produces a DLL in a `bin` folder. **Do not deploy that DLL.** Deploy the `.cs` file.
- If you deploy the `.cs` file and the server loads it, the console should print one line with the number of players when the server finishes starting (usually zero on a fresh server).
- If `RUST_MANAGED` is unset, the build should stop with your own error message.

## Common mistakes

- **Copying DLLs into the project** "so the path is simple". The copies become stale after each Rust update, and they are Facepunch's files (see Security).
- **Committing `bin`, `obj` or any DLL** to Git. Lesson [Git and version control](Academy-L024-Git-and-version-control) gives the ignore file.
- **Referencing the wrong server.** A reference project aimed at one build's DLLs can accept code that a different build rejects.
- **Targeting `net10.0`** because that is what `dotnet new` offered. The server runs the .NET Framework profile, so editor checks against the wrong runtime hide errors.
- **Forgetting to restart the editor** after setting an environment variable.
- **Mixing frameworks.** Oxide references and Carbon.targets in one project give duplicate types.
- **Using `latest` as the language version.**
- **Editing Carbon's `config.json` with a trailing comma or missing quote.** JSON allows neither, and the installer's start will stop.

## Troubleshooting

| Symptom | Likely cause and fix |
| --- | --- |
| CS0246 "type or namespace could not be found" for `BasePlayer` | Missing `Assembly-CSharp.dll` reference, or `RUST_MANAGED` points to the wrong folder. Print the variable and list the folder. |
| Errors about `ProtoBuf` or `ConsoleSystem` | Community advice says another game assembly is missing. Check the Managed folder for `Rust.*` and `Facepunch.*` files and add them the same way. |
| "Reference assemblies for .NETFramework,Version=v4.8 were not found" | Add the reference-assemblies package, or on Windows install the targeting pack (Visual Studio's ".NET desktop development" workload). |
| Red lines under private members such as non-public fields | The editor sees the original assemblies, not the publicized ones. Use the framework's patched output (Oxide: `OXIDE_PublicizerOutput`; Carbon: Developer Mode). |
| Editor still shows errors after a fix | Restart the editor and run `dotnet build` to refresh the project. |
| Paths with spaces fail | Quote the whole path in the environment variable and avoid trailing slashes. |
| `Carbon.targets` not found | Search the Carbon release archive. The file ships at the root of the release. |

## Security considerations

**Naive version.** You copy the server's whole `Managed` folder into `libs/` inside your repository, push it to a public GitHub repository, and send the repository link to friends and to a support channel.

**Why that is unsafe.** The game's assemblies are Facepunch's property. Facepunch's modding guidelines allow you to distribute your own mod but not the underlying game or other Facepunch property, and they do not mention DLLs by name; the Academy's reading is that you should reference your own install and not ship the files. A public repository with those DLLs is also hundreds of megabytes of files that go stale each month. Worse, a **reference pack** from a stranger is a different risk: a DLL you did not build can contain anything, and a project file or `.targets` file from someone else can run build commands on your computer the moment you build it.

**Safer version.**

- Reference the server's DLLs in place through an environment variable, with `Private` false so nothing is copied. Add `*.dll`, `bin` and `obj` to `.gitignore` (lesson [Git and version control](Academy-L024-Git-and-version-control)).
- Never post, attach or zip the game's or the framework's DLLs. When asking for help, quote the error text, not the files.
- Import `Carbon.targets` only from a Carbon release you downloaded from its official site or repository or from your own server. Open a `.csproj`, `.props` or `.targets` file from the internet in a text editor first.
- Use read access only. Do not give your own account write access to the server's game folder to make references work.
- Remember that publicized assemblies exist for your editor's benefit: code that touches private members can break after a Rust update, and publicizing is not permission to ignore the game's rules (never use it for cheating or for bypassing protections).

## Performance considerations

`Assembly-CSharp.dll` is large, and the editor must read and index it. Reference only what you need (the four assemblies above plus any the compiler asks for) rather than every file in the Managed folder. `Carbon.targets` references the whole folder, which is heavier; expect more memory use and a slower first load. `Private` false avoids copying large files on every build. Keep `bin` and `obj` out of the editor's file watching, as in lesson [Code editor configuration](Academy-L022-Code-editor-configuration). None of this affects the server: references are used only by your editor.

## Practice exercises

1. Run the folder search for `Assembly-CSharp.dll` on your own server and write down the Managed folder.
2. Create the Oxide project, add `ReferenceCheck.cs` and confirm the editor shows no unresolved names.
3. Break one `HintPath` on purpose (change `Oxide.Core` to `Oxide.Cor`) and read the error. Fix it.
4. Create `.gitignore` entries so that `*.dll`, `bin` and `obj` are ignored, and show how `git status` confirms it.
5. Write three sentences explaining why the project's build output is not what you deploy to the server.

## Exercise solutions

<details>
<summary>Solution 1</summary>

The printed path ends in `Assembly-CSharp.dll`; the folder around it is the Managed folder. On an installer-managed Windows server it should be inside `game\RustDedicated_Data\Managed`, but trust the search result over this path.

</details>


<details>
<summary>Solution 2</summary>

Once `RUST_MANAGED` points to the right folder and the editor is restarted, names like `RustPlugin`, `Info` and `BasePlayer` resolve. If they do not, check each `HintPath` file exists.

</details>


<details>
<summary>Solution 3</summary>

The build reports that the reference file cannot be found, and names the path it tried. This is the same error you would see when the folder moves after a server update.

</details>


<details>
<summary>Solution 4</summary>

Add these lines to `.gitignore`:

```text
*.dll
bin/
obj/
```

Run `git status` after a build. The `bin` and `obj` folders should not be listed as untracked. If a DLL was already committed, ignoring it does not remove it from history; remove it with `git rm --cached` and keep it out from now on.

</details>


<details>
<summary>Solution 5</summary>

The server compiles `.cs` source files itself, with its own compiler and its own copies of the game's assemblies. The project's DLL is only a by-product of your editor's check. Deploying it would not even be loaded as a plugin source, and it would carry your machine's references with it.

</details>


## Knowledge check

**Question:** What is an assembly?

- A text file listing players
- A compiled package of code, stored in a .dll file
- A plugin permission

<details>
<summary>Show the answer</summary>

**Answer:** A compiled package of code, stored in a .dll file

Rust, Unity and the framework each ship assemblies that plugins use.

</details>


**Question:** Which target framework should an editor project for Rust plugins use?

- net10.0
- net48
- netstandard2.1

<details>
<summary>Show the answer</summary>

**Answer:** net48

Oxide lists Rust as targeting net48 and Carbon's guide has you select .NET Framework 4.8.

</details>


**Question:** Which route does Carbon document for editor references?

- Copying the DLLs into the repository
- Enabling DeveloperMode and importing Carbon.targets into the project file
- Downloading a NuGet package called Carbon.Rust

<details>
<summary>Show the answer</summary>

**Answer:** Enabling DeveloperMode and importing Carbon.targets into the project file

Carbon.targets references the Managed folder and the patched assemblies Developer Mode writes.

</details>


**Question:** What is the safe way to use the game's DLLs in a project you share?

- Commit them so others can build
- Reference them in place from your own server and ignore *.dll in Git
- Attach them to a bug report

<details>
<summary>Show the answer</summary>

**Answer:** Reference them in place from your own server and ignore *.dll in Git

The assemblies belong to the install they came from, and the Academy's rule is never to redistribute them.

</details>


## Further reading

- [Oxide docs: development environment](https://docs.oxidemod.com/guides/developers/development-environment) for the libraries Oxide lists and how each editor adds a reference.
- [Carbon: creating your project](https://carbonmod.gg/devs/creating-your-project) for the Developer Mode and Carbon.targets steps and the .NET Framework 4.8 choice.
- [Oxide docs: publicizer](https://docs.oxidemod.com/guides/developers/publicizer) for what the publicizer does and the options that write patched DLLs for an IDE.
- [Oxide docs: target frameworks](https://docs.oxidemod.com/guides/developers/target-frameworks) for the statement that Rust targets net48.
- [NuGet: Microsoft.NETFramework.ReferenceAssemblies](https://www.nuget.org/packages/Microsoft.NETFramework.ReferenceAssemblies) for the package that supplies .NET Framework reference assemblies.
- [Facepunch: modding guidelines](https://facepunch.com/legal/modding) for what you may distribute. Read it yourself; this lesson is not legal advice.


---

← [L022 Code editor configuration](Academy-L022-Code-editor-configuration) | [L024 Git and version control](Academy-L024-Git-and-version-control) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
