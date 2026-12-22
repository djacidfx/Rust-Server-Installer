[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L021 Ubuntu development setup

| | |
| --- | --- |
| Module | 3 · Development environment |
| Level | Beginner |
| Time | About 45 minutes |
| Framework | General |

**What you will learn**

- Install the current .NET SDK with apt and confirm it
- Install Git and choose a code editor
- Create a workspace in your home folder, separate from the server folders
- Copy a plugin to the server's plugin folder with the right owner and permissions

**Before you start**

- [L019 Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer)
- Ubuntu 24.04 with sudo access


## In plain English

Ubuntu is a Linux operating system. You control it mostly by typing commands into a **terminal**, a window where you type a line and press <kbd>Enter</kbd>. The terminal runs a **shell** called **bash**, which understands the commands in this lesson. Programs on Ubuntu come from **apt**, the package manager: you ask apt to install a named package, and it downloads the program and the other packages it needs from Ubuntu's own list.

You have two jobs on Ubuntu. First, set up **your development tools**: the .NET SDK, Git and a code editor, so that your editor can underline mistakes before you copy a plugin to the server. Second, understand **who owns what**. The installer runs the Rust server as a separate, locked account called `rustserver`, not as you. That is good for safety, and it means you cannot drag a file into the plugin folder without telling Linux who should own it.

This lesson does not ask you to run the server installer. If you want it, lesson [Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer) describes the sequence.

> **Note:** The server compiles your plugin itself. The SDK and editor are for your convenience. You can write a plugin in any text editor and copy it to the server, but you will see typing mistakes only when the server tries to load the file.

## Compatibility and framework notes

This lesson is general. The tools are the same for Oxide and Carbon plugins.

- **Ubuntu version.** The installer's Ubuntu guide targets Ubuntu 24.04 LTS x86-64 with systemd and sudo. Microsoft's .NET instructions in this lesson are for the same release.
- **.NET feeds on 24.04.** Microsoft's page says the built-in Ubuntu feed offers .NET 10.0 and 8.0 and the `dotnet/backports` PPA offers 11.0 and 9.0. The Microsoft package repository no longer carries .NET packages for Ubuntu 24.04. Microsoft also warns against mixing several feeds. The Academy suggests the built-in feed with .NET 10, which is the current long-term-support release as of 2026-12-15 (.NET 8 and 9 reached end of support on 2026-11-10). This is Academy guidance, because Oxide and Carbon do not state an SDK version for plugin editing.
- **Target framework.** As on Windows, your editor project targets `net48` because the Rust server runs Unity's Mono with the .NET Framework 4.x profile. Compiling `net48` code on Linux needs the NuGet package `Microsoft.NETFramework.ReferenceAssemblies` (lesson [Assemblies and project references](Academy-L023-Assemblies-and-project-references)).
- **Linux and frameworks.** Rust servers on Linux, Ubuntu included, run Oxide and Carbon. The installer's 2.0.0 guide describes installing a framework on Ubuntu, and installing and switching Oxide and Carbon were tried on a real Ubuntu server in a test virtual machine, but not with real players. The superseded rc.1 pre-release did not automate frameworks on Ubuntu, and `docs/EXTENSIONS.md` says it had only limited testing, on Windows. Treat Ubuntu framework installation as an experiment and keep verified backups.

> **Unverified:** The Academy did not install Visual Studio Code or any other editor on Ubuntu while researching this lesson. Use each editor's official download page, and read its Ubuntu instructions yourself. The commands below for .NET come from Microsoft's Ubuntu page; the command for Git is the ordinary Ubuntu package and is not taken from an official Rust or plugin-framework page.

> **Unverified:** Whether a `net48` library builds on Ubuntu with only the reference-assemblies package, and whether Visual Studio Code's C# Dev Kit supports your Ubuntu architecture, have not been run by the Academy.

## Step by step

Open a terminal. Type each command exactly, then press <kbd>Enter</kbd>.

1. **Refresh the package list and look at your Ubuntu version.**

   ```bash
   sudo apt-get update
   lsb_release -a
   ```

   `sudo` runs a command with administrator rights, and may ask for your password. Nothing shows while you type a password; that is normal. The second command prints the Ubuntu release. This lesson assumes 24.04.

2. **Install the .NET SDK from the built-in feed.** The package name pattern is `{product}-{type}-{version}`, so the SDK is `dotnet-sdk-10.0`.

   ```bash
   sudo apt-get install -y dotnet-sdk-10.0
   ```

   If your release lacks 10.0 in its built-in feed, Microsoft's page explains the backports PPA (`sudo add-apt-repository ppa:dotnet/backports`). Do not add a PPA you have not read about.

3. **Confirm it.**

   ```bash
   dotnet --list-sdks
   dotnet --list-runtimes
   ```

   You should see a version starting `10.` in the first list.

4. **Install Git.**

   ```bash
   sudo apt-get install -y git
   git --version
   git config --global user.name "Your Name"
   git config --global user.email "you@example.com"
   ```

   The name and email appear in every commit. Use values you are happy to publish.

5. **Install a code editor.** Visual Studio Code with the C# Dev Kit is the Academy's default, and JetBrains Rider is an alternative. Follow the editor's official instructions for Ubuntu (links in Further reading). The C# Dev Kit's id is `ms-dotnettools.csdevkit`; its Marketplace page lists a .NET 10 SDK as a requirement.

6. **Create a workspace inside your own home folder.**

   ```bash
   mkdir -p ~/dev/rustplugins
   cd ~/dev/rustplugins
   ```

   `~` means your home folder. Keep your code here, not in `/opt/rustserver`. The installer's server folders belong to the `rustserver` account, and mixing your files into them causes permission trouble and risks damaging the server.

7. **Find the server's plugin folder.** On the installer's first server the Oxide path is `/opt/rustserver/game/oxide/plugins` and the Carbon path is `/opt/rustserver/game/carbon/plugins`. For an additional server it is under `/opt/rustserver-instances/NAME`. List the folder, which may need `sudo` because it is owned by `rustserver`:

   ```bash
   sudo ls -l /opt/rustserver/game/oxide/plugins
   ```

8. **Copy a file there with the right owner.** The installer's guide gives this pattern for plugin files:

   ```bash
   sudo install -o rustserver -g rustserver -m 600 Name.cs /opt/rustserver/game/oxide/plugins/
   ```

   `install` copies the file and sets its owner (`-o`), group (`-g`) and **mode** (`-m`). Mode `600` means only the owner can read and write it. Replace `Name.cs` with your real file, and `oxide` with `carbon` for Carbon.

9. **Remote editing.** If the server is a separate headless machine, edit on your own computer and copy files with `scp` or a similar secure copy tool. Copy into your home folder on the server, then use the `sudo install` command above. Do not open the plugin folder to everyone to avoid this step.

10. **Run the check script** from the next section.

## Complete example

This lesson is about tools, so the worked example is a bash script. Save it as `check-devtools.sh` in `~/dev/rustplugins`. It only reads: it installs nothing and changes nothing.

```bash
#!/usr/bin/env bash
# check-devtools.sh - reports which development tools bash can find.
# It changes nothing on the computer.

show_tool() {
    local label="$1"; shift
    if ! command -v "$1" >/dev/null 2>&1; then
        printf '%-15s MISSING (install it, then open a new terminal)\n' "$label"
        return
    fi
    local output
    output="$("$@" 2>/dev/null | head -n 3 | tr '\n' ';')"
    printf '%-15s OK      %s\n' "$label" "${output:-found, but printed nothing}"
}

show_tool "dotnet SDKs"     dotnet --list-sdks
show_tool "dotnet runtimes" dotnet --list-runtimes
show_tool "git"             git --version
show_tool "code (VS Code)"  code --version

echo
echo "Workspace: $(pwd)"
for dir in /opt/rustserver/game/oxide/plugins /opt/rustserver/game/carbon/plugins; do
    if [ -d "$dir" ]; then
        echo "Plugin folder found: $dir  (owner: $(stat -c '%U' "$dir"))"
    fi
done
```

Run it with:

```bash
bash check-devtools.sh
```

The script is run with `bash` as a program, so you do not need to change its permissions.

## How the code works

- The first line is a **shebang**: it tells Linux which program should run the file if you make it executable. Running it with `bash check-devtools.sh` does not depend on it.
- `show_tool` is a **function**: a named block of commands. `local label="$1"` stores the first argument, and `shift` discards it. After the `shift`, `$1` is the program name and `"$@"` is the whole command with its arguments.
- `command -v "$1"` prints where a program lives and fails if it does not exist. The `if !` branch prints MISSING and `return` leaves the function early.
- `"$@" 2>/dev/null | head -n 3 | tr '\n' ';'` runs the probe, hides error text, keeps only three lines and turns line breaks into semicolons. The result goes into `output`. The text `${output:-found, but printed nothing}` means "use `output`, or this message if it is empty".
- The `for` loop checks whether either installer plugin folder exists, with `[ -d "$dir" ]`. `stat -c '%U'` prints the folder's owner, which should be `rustserver`.

## Expected behavior

You should see one line per tool. With the SDK installed the `dotnet SDKs` line should begin with a `10.` version. A tool that is not installed shows MISSING. If the installer has created a plugin folder and your account is allowed to look at it, the script prints its path and the owner, which should be `rustserver`. The server folders belong to `rustserver`, so an ordinary account may not be able to see them. In that case no folder line appears. That is not a fault: use `sudo ls` as in step 7.

## Common mistakes

- **Copying with plain `cp` and the wrong owner.** A plugin file owned by your account, or readable by everyone, may not match the installer's guidance. Use `sudo install -o rustserver -g rustserver -m 600 ...`.
- **Editing files in `/opt/rustserver` directly with sudo.** One slip changes the owner of a game file. Edit in your home folder and copy.
- **Installing .NET from several feeds.** Microsoft warns of package mix-ups when feeds are combined. Use one feed.
- **Choosing an unsupported SDK.** .NET 8 and 9 are past end of support. The 24.04 archive may still offer 8.0, but choose 10.0.
- **Forgetting that `code` may not exist.** The check script reports it missing if the editor was installed in a way that does not add a `code` command. Open the editor from its launcher instead.
- **Pasting `curl ... | sudo bash` from a blog.** Do not run an unread script as root (see Security).

## Troubleshooting

| Symptom | Likely cause and fix |
| --- | --- |
| `Unable to locate package dotnet-sdk-10.0` | Run `sudo apt-get update`. If it persists, read Microsoft's Ubuntu page for your release. |
| `dotnet: command not found` after install | Open a new terminal. Check `apt list --installed 'dotnet*'`. |
| `Permission denied` listing the plugin folder | The folder belongs to `rustserver`. Use `sudo ls` or `sudo install`. |
| The server does not see a copied plugin | Check the framework folder name (`oxide` or `carbon`), the file name equals the class name, and read the logs (lesson [Reading logs and the console while developing](Academy-L103-Reading-logs-and-the-console-while-developing)). |
| Editor warns about missing `net48` references | You need the reference-assemblies package and server DLL references (lesson [Assemblies and project references](Academy-L023-Assemblies-and-project-references)). |
| `sudo` asks for a password and rejects it | Your account may not be an administrator account. Use an account that is. |

## Security considerations

**Naive version.** To avoid typing `sudo install`, you run `sudo chmod -R 777 /opt/rustserver` so that every account can write everywhere, and you paste `curl https://example.invalid/setup.sh | sudo bash` to install tools quickly.

**Why that is unsafe.** `777` lets every account and every program on the computer read, change and delete the server's world, backups, admin list and plugins. A plugin is a program that runs with the server account's access, so a world-writable plugin folder lets any other program put code into your server. Piping a downloaded script into `sudo bash` runs whatever the remote site returns, with full rights, before you have read it.

**Safer version.**

- Edit in your home folder, then copy files with `sudo install -o rustserver -g rustserver -m 600 ...` as the installer's guide shows. Leave the server folders' permissions as the installer made them.
- Install tools with `apt` from Ubuntu's archive, or download a script, read it, then run it.
- Add a PPA only after reading what it contains. A PPA can replace system packages.
- Remember that `rustserver` is a locked service account: nobody should log in as it. The installer made it that way on purpose.
- Keep passwords, tokens and webhook addresses out of plugin source files and out of your Git repository (lesson [Git and version control](Academy-L024-Git-and-version-control)).

## Performance considerations

The .NET SDK and an editor with a C# language service use a few gigabytes of memory while indexing. If the Rust server runs on the same machine, give the server the memory it needs first: the installer suggests a smaller world below 12 GiB of RAM and a small player limit. Do not build a project inside `/opt/rustserver`: build output creates thousands of small files in a folder the installer manages and the server account owns. Keep the workspace in your home folder on a local disk. If memory is tight, close the editor while only restarting the server, or edit on a second computer.

## Practice exercises

1. Install the SDK and run `dotnet --list-sdks`. Save the output.
2. Create `~/dev/rustplugins`, save the check script, run it and read the output line by line.
3. Extend the script so that it also reports the output of `git config --global user.name`, and prints `not set` when the value is empty.
4. Write the exact `sudo install` command that copies a file called `Hello.cs` into the Carbon plugin folder of the installer's first server.
5. Explain why `chmod -R 777` on the server folder is a worse idea than `sudo install`.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Expect a line such as a `10.` version followed by a path in square brackets. If you see nothing, the SDK is not installed (you may have only installed a runtime).

</details>


<details>
<summary>Solution 2</summary>

The script prints one line for each tool and the workspace. If the installer's plugin folder exists, you see its path and `rustserver` as owner. A missing folder prints nothing for that line, because the script only reports folders that exist. A folder your account is not allowed to look into also prints nothing, so check it with `sudo ls`.

</details>


<details>
<summary>Solution 3</summary>

Add near the end of the script:

```bash
name="$(git config --global user.name 2>/dev/null)"
echo "git user.name: ${name:-not set}"
```

`$( ... )` captures the command's output in a variable, and `${name:-not set}` prints the fallback when the variable is empty.

</details>


<details>
<summary>Solution 4</summary>

```bash
sudo install -o rustserver -g rustserver -m 600 Hello.cs /opt/rustserver/game/carbon/plugins/
```

Run it from the folder that contains `Hello.cs`, or give the file's full path.

</details>


<details>
<summary>Solution 5</summary>

`777` gives every account write access to everything, including the world, admin list and backups, and makes it impossible to know who changed a file. `sudo install` changes one file at a time, with a known owner and a restrictive mode.

</details>


## Knowledge check

**Question:** Which account runs the game on the installer's Ubuntu server?

- Your own login account
- root
- A locked service account named rustserver

<details>
<summary>Show the answer</summary>

**Answer:** A locked service account named rustserver

The Ubuntu guide says the server runs as the locked account `rustserver`.

</details>


**Question:** Which apt package installs the .NET 10 SDK on Ubuntu 24.04?

- dotnet10
- dotnet-sdk-10.0
- mono-devel

<details>
<summary>Show the answer</summary>

**Answer:** dotnet-sdk-10.0

Microsoft's Ubuntu page uses the pattern {product}-{type}-{version}, for example `dotnet-sdk-10.0`.

</details>


**Question:** What does mode 600 on a file mean?

- Only the owner can read and write it
- Everyone can read and write it
- Only root can delete it

<details>
<summary>Show the answer</summary>

**Answer:** Only the owner can read and write it

The three digits are for owner, group and others; 6 means read and write, 0 means no access.

</details>


**Question:** Where should you keep your plugin source while editing?

- Inside /opt/rustserver/game/oxide/plugins
- In a folder in your home directory, then copy files to the server
- In /etc

<details>
<summary>Show the answer</summary>

**Answer:** In a folder in your home directory, then copy files to the server

Editing outside the server folders avoids permission problems and accidental changes to server files.

</details>


## Further reading

- [Microsoft: Install .NET on Ubuntu](https://learn.microsoft.com/en-us/dotnet/core/install/linux-ubuntu-install) for the feeds, the package naming and the warning about mixing feeds.
- [NuGet: Microsoft.NETFramework.ReferenceAssemblies](https://www.nuget.org/packages/Microsoft.NETFramework.ReferenceAssemblies) for the package that lets a `net48` project compile without the Windows targeting pack.
- [VS Code: C# getting started](https://code.visualstudio.com/docs/csharp/get-started) for the editor and the Dev Kit extension.
- [Oxide docs: development environment](https://docs.oxidemod.com/guides/developers/development-environment) for the editors Oxide lists and the libraries to reference.
- [Facepunch wiki: Creating a server](https://wiki.facepunch.com/rust/Creating-a-server) for the Linux server basics behind the installer.


---

← [L020 Windows development setup](Academy-L020-Windows-development-setup) | [L022 Code editor configuration](Academy-L022-Code-editor-configuration) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
