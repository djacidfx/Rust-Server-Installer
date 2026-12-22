[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L019 Creating a development server using Rust Server Installer

| | |
| --- | --- |
| Module | 3 · Development environment |
| Level | Beginner |
| Time | About 40 minutes |
| Framework | General |

**What you will learn**

- Explain why plugin work needs a separate development server
- Describe the installer's setup sequence on Windows and Ubuntu
- Find the plugin folders the installer creates for Oxide and Carbon
- Take a verified backup before experimenting

**Before you start**

- [L001 What is a Rust server plugin?](Academy-L001-What-is-a-Rust-server-plugin)
- [L002 Vanilla versus modded servers](Academy-L002-Vanilla-versus-modded-servers)
- [L004 Understanding Carbon](Academy-L004-Understanding-Carbon)


## In plain English

A **development server** is a private copy of a Rust server that exists only so you can break things safely. When you write a plugin you will load it, reload it, crash it and fix it many times in one evening. A real community would not forgive that. So you keep two kinds of server: the live one players use, and a development one that only you connect to.

A development server for plugin work needs three things: the Rust dedicated server program, a **plugin framework** (Oxide, also called uMod in some places, or Carbon; see [Understanding Oxide and uMod terminology](Academy-L003-Understanding-Oxide-and-uMod-terminology) and [Understanding Carbon](Academy-L004-Understanding-Carbon)), and a folder where plugin files go. Setting these up by hand means using Valve's SteamCMD tool, picking the right framework build for your Rust version and placing files correctly. The **Rust Server Installer** from WildCat Studio is a free program that does this for you on Windows and Ubuntu and then gives you a small management menu to start, stop, back up and update the server.

This lesson explains the installer's sequence so you know what to expect. It does not ask you to run anything yet. The next lessons install your code tools ([Windows development setup](Academy-L020-Windows-development-setup) or [Ubuntu development setup](Academy-L021-Ubuntu-development-setup)). Come back to the sequence below when you are ready to build the server.

> **Note:** The installer is a separate product from this course. Its own guides, shipped inside each download, are the authority on its behaviour. This lesson summarises those guides and never invents commands. If the installer's guide and this lesson disagree, trust the installer's guide.

## Compatibility and framework notes

This lesson is general: it does not teach plugin code. It applies to both Oxide and Carbon, because the installer can install either one.

- **Oxide and Carbon cannot be installed on the same server.** Carbon's documentation says so, because Oxide ships modified copies of Facepunch's game files while Carbon patches them in memory. Pick one framework for each development server. If you want to try your plugin on both, build two development servers or switch frameworks with the installer's own command.
- **Plugin folder names differ.** Oxide uses `oxide/plugins`, Carbon uses `carbon/plugins`. Oxide's settings folder is `oxide/config`; Carbon's is `carbon/configs`. Data is `oxide/data` and `carbon/data`.
- **Which version to download.** I recommend [2.0.0](https://github.com/djacidfx/Rust-Server-Installer/releases), the current stable release. Its earlier test builds were tried on real Rust servers in isolated Windows and Ubuntu virtual machines, but I have not verified licensed gameplay or player connections. [2.0.0-rc.2](https://github.com/djacidfx/Rust-Server-Installer/releases/tag/v2.0.0-rc.2) and [2.0.0-rc.1](https://github.com/djacidfx/Rust-Server-Installer/releases/tag/v2.0.0-rc.1) are superseded pre-releases kept for history, and rc.1 has known defects, including backup cleanup that can delete a newer backup. The 2.0.1 beta and 2.1.0 alpha are development previews and are not the version to learn on.
- **How well tested is the installer?** The installer's own file `docs/EXTENSIONS.md` says that in version 2.0.0-rc.1 the framework installation was only limitedly tested: it ran on Windows only, with one small test plugin and a direct link to a copy of a procedural map. For 2.0.0, installing and switching Oxide and Carbon, managing an Oxide plugin and game updates and rollback with either framework were tried on real Windows and Ubuntu servers in test virtual machines. Plugins with real players and third-party plugins were not verified. Treat your first framework installation as an experiment, keep a verified backup, and read the "known limitations" in the installer's guide.

> **Unverified:** Everything about the installer in this lesson comes from its repository documentation (README.md, docs/QUICK_START.md, docs/EXTENSIONS.md, docs/OPERATIONS.md and the Windows and Ubuntu guides) as read for the Academy. The Academy did not run the installer, so screens, wording and menu numbers on your computer may differ.

> **Unverified:** Rust is changing. Facepunch announced a server branch built on a new engine on 3 December 2026. The installer documents the stable build, and frameworks are supported on the stable build only. Do not use the new-engine branch for this course unless the framework's own site says it supports it.

## Step by step

Read the whole list first. The order follows the installer's documentation, with extra advice for development use added where it matters.

1. **Decide what the server is for.** Write one line: "This server exists to test plugins I write. Nobody else connects to it." Give it a name that says so, for example `plugin-lab`. A clear name stops you running a risky command against the wrong server later.

2. **Download the installer package from the official releases page.** The installer is published at https://github.com/djacidfx/Rust-Server-Installer/releases. Each release has a Windows archive, an Ubuntu archive and a file called `SHA256SUMS`. A **SHA-256 hash** is a fingerprint of a file: if even one byte differs, the fingerprint is different. Compare the fingerprint of your download with the line for it in `SHA256SUMS`. If they differ, stop and download again.

   On Windows (PowerShell), with your own file name:

   ```powershell
   Get-FileHash -Algorithm SHA256 .\ExamplePackage.zip
   ```

   On Ubuntu (bash):

   ```bash
   sha256sum ExamplePackage.tar.gz
   ```

   The file names above are placeholders. Use the name of the file you actually downloaded. Newer releases may use a different archive format.

3. **Extract into a new folder you control.** The installer's Windows guide asks you to right-click the ZIP, choose Properties and tick **Unblock** if the box is shown, then extract the whole package. Do not run the setup wizard as administrator.

4. **Windows: run Start-Installer.bat.** The guide says to double-click the Start-Installer.bat that is inside the package. Choose Install. Pressing Enter accepts the default installation folder, `WildCatRustServer`, inside your private LocalAppData folder. Typing a different name creates a separate installation, which is how you would keep a second development server. Never share one folder or one set of ports between two servers.

5. **Ubuntu: run the installer script.** The Ubuntu guide asks you to open a terminal in the extracted folder and run:

   ```bash
   sudo bash ubuntu-install.sh
   ```

   The script needs administrator rights to install packages, a locked service account named `rustserver` and systemd service files. Your first server then lives in `/opt/rustserver`. The guide says the setup checks connectivity, may enable the i386 package architecture and Ubuntu's multiverse source, and shows you Steam's licence terms to read.

6. **Choose Quick Start and keep the world small.** The installer suggests a world size and player limit from your memory: 3000 and 25 players below 12 GiB of RAM, otherwise 3500 and 50. A **seed** is a number that decides what the terrain looks like; a **world size** is how large the map is. For a development server a small world starts faster and uses less memory. Quick Start only proposes the numbers above; to go smaller, use the installer's `presets` command (its `small` preset is 10 players and size 2500) or its `config` editor after setup. A different seed or size starts a new world, so make that change before you have anything worth keeping. Leave the owner blank unless you know your own 17-digit Steam64 ID. An owner has full control of the server, so never copy another person's number.

7. **Keep the server local.** Quick Start binds the game to your own computer. For development that is what you want. The installer also tells you that remote console (RCON) is not offered. On Windows it never opens firewall ports for you; on Ubuntu it offers firewall rules only if you choose network play, and you should decline them for a development server. Do not forward ports on your router for a development server.

8. **Start the server and join it.** The first start builds a world and can take several minutes. On the same computer, start the Rust game, press <kbd>F1</kbd> to open the client console and type `client.connect 127.0.0.1:28015`. The address `127.0.0.1` always means "this computer", and 28015 is the default game port, so change it if you chose another. The installer states that a running process or an open port is not proof that a player can join, so confirm with a real client.

9. **Stop, back up and verify before experimenting.** Players must leave first. The Windows manager's stop procedure asks you to type `server.save`, wait for `Saving complete`, then type `quit` in the server's own window. On Ubuntu, `sudo rustctl stop` asks the game to save and quit. Then create a backup and verify it. A verified backup of an empty test world looks pointless, but practising now means you will not be learning the procedure during an emergency.

10. **Add one framework, once.** The documented way to add Oxide or Carbon is the installer's `framework` command, with the server stopped. On Windows you open the manager (the guide says to run `./Manage-RustServer.ps1`, or use OpenServerManager.bat inside your installation folder) and choose `framework`, then `oxide` or `carbon`. On Ubuntu:

    ```bash
    sudo rustctl framework oxide
    ```

    or `carbon` in place of `oxide`. The installer downloads the project's official GitHub release, checks it against the SHA-256 that GitHub records, builds a fresh server, keeps your world and retains the previous installation so `rollback` can restore it. **Do not copy framework files into a managed server by hand.** The installer's documentation warns that the manager then refuses `framework` and `update` for that server.

11. **Confirm the framework is running.** Start the server and look in the console or logs for the framework's startup messages. In the server console, `oxide.version` (Oxide) or `c.version` (Carbon) prints the version. A server that merely started is not proof the framework loaded. L103 ([Reading logs and the console while developing](Academy-L103-Reading-logs-and-the-console-while-developing)) shows how to read this.

12. **Locate your plugin folder.** Plugin source files are single `.cs` files. On Windows the installer's folders are under your installation folder, in `game\oxide\plugins` or `game\carbon\plugins`. On Ubuntu they are `/opt/rustserver/game/oxide/plugins` or `/opt/rustserver/game/carbon/plugins`. Lesson [Plugin directories and deployment](Academy-L025-Plugin-directories-and-deployment) shows how to copy files there.

13. **Know the plugin helpers.** With a framework installed, the installer's `plugins` command lists the `.cs` files, tells you whether each has settings and data, and can disable or enable one while the server is stopped by moving the file into a disabled-plugins folder beside the plugin folder. Nothing is deleted.

## Complete example

This lesson has no C# code because no plugin exists yet. Instead, here is a worked example: a one-page **development server plan**. Copy it into a text file called `plugin-lab-plan.txt` and fill in your own values. Writing it down is the point.

```text
DEVELOPMENT SERVER PLAN
-----------------------
Name shown to players ...... plugin-lab
Installation folder ........ WildCatRustServer-lab   (Windows)  /  /opt/rustserver (Ubuntu)
Who may connect ............ me only, from 127.0.0.1
World size and seed ........ 2500 / any small number
Rust branch ................ stable
Framework .................. oxide                    (one only: oxide OR carbon)
Owner Steam64 ID ........... my own, written in my password manager, not in this file
Plugin folder .............. <installation>\game\oxide\plugins
Backup before first plugin . name/timestamp: ____________  verified: yes / no
Rollback plan .............. installer "rollback", then re-check the world
What I will NOT do ......... connect friends, forward ports, install plugins I did not
                             read, or reuse the live server's world
Framework switch rule ...... copy the oxide or carbon folder somewhere safe first
Date checked ............... ____________
```

## How the code works

There is no code, so walk through the plan instead.

- **Name and folder** keep this server apart from any live one. The installer's documentation says each server is its own folder with separate settings, world, backups, logs and scheduled tasks, and that you must never share a folder or a set of ports.
- **Who may connect** records your decision to stay on `127.0.0.1`. Everything dangerous that a plugin can do (kick players, change items, write files) stays inside your own computer.
- **World size and seed** are small so that start-up is short. A fast restart makes the edit, reload, check loop (lesson [Plugin directories and deployment](Academy-L025-Plugin-directories-and-deployment)) pleasant.
- **One framework** is the Oxide-or-Carbon rule from the compatibility section.
- **Owner Steam64 ID** is yours. Keeping the number out of the plan reminds you not to paste personal identifiers into files you may later put on a public site (lesson [Git and version control](Academy-L024-Git-and-version-control)).
- **Backup before first plugin** gives you a known good state. The installer's Windows guide says a stopped server can create a SHA-256 verified snapshot, and `verify` checks a snapshot by its timestamp. The Ubuntu guide uses `sudo rustctl backup`, `snapshots` and `verify ID`.
- **What I will NOT do** is the safety rail. It is easy to bend your own rules at midnight, so write them down in daylight.

## Expected behavior

If the sequence goes as the installer's guide describes:

- The manager's dashboard shows the server as Stopped, Starting or Ready, with players, framework, installed build, ports and free disk. Anything it cannot read says `unknown` or `unavailable`.
- After you add a framework, the dashboard framework field should name Oxide or Carbon, and the server console should print the framework's version when you ask.
- The `plugins` command should list no plugins on a fresh installation, because the plugin folder starts empty.
- A local Rust client on the same computer should connect with `client.connect 127.0.0.1:28015` once the server reports Ready.

Expect the first start of a new world to be slow, and expect a large download for the server and again for a framework switch (the installer's guides ask for 20 GiB free).

## Common mistakes

- **Developing on the live server.** One typo in a plugin can kick players, spam chat or delete data. Use a separate installation.
- **Reusing the live server's identity or ports.** The installer refuses a duplicate save folder name or port, but a hand-edited setup might not. Separate servers must have separate identities and ports.
- **Running both frameworks.** Oxide and Carbon do not coexist on one server. Switching with the installer's `framework` command keeps your plugin files, settings and data. On Windows it also copies them into the other framework's folders; on Ubuntu the `plugins migrate` command does the copying. Either way, not every plugin runs on both frameworks.
- **Adding framework files by hand.** The installer's documentation says that if you add a framework by hand, the manager refuses to change, update or roll back that server. Use the `framework` command.
- **Switching framework in rc.1 without copying folders.** For 2.0.0-rc.1 the installer's documentation says `framework` does not carry plugins, settings or data. Copy your `oxide` or `carbon` folder somewhere safe first, then check which release you actually have.
- **Believing the process starting means success.** A Rust server that is running may still have no framework loaded, or no open port.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| Setup stops part way | Run it again with the same folder name and confirm the resume phrase. If it refuses, keep the folder and choose a new name. |
| Windows blocks the scripts | A new PC may refuse scripts until a policy is chosen. The installer's launchers allow local scripts for their own window only. Do not turn off protections to get past it. |
| Package fingerprint does not match | Stop. Download again from the releases page and compare again. |
| Server does not become Ready | Wait for world generation, then read the log (the manager's `logs` command), check memory and free disk, and look for another program on the same UDP port. |
| `framework` is refused | The server must be stopped and on the stable build, and nothing may have been added by hand. |
| Client cannot join | Match the Rust client branch to the server branch, confirm the port, and try `127.0.0.1` first. |

## Security considerations

**Naive version.** Install the framework, then download several popular plugins you have not read, forward the game port so friends can try it, and use your real Steam account as owner on a world you also use for your community.

**Why that is unsafe.** The installer says it plainly: plugins are programs, and they run with full access to everything the server account can reach: the world, player data, the admin list and backups. A malicious plugin on a development server that holds a copy of your live world, or that shares an account with something valuable, can read or change that data. A forwarded port invites strangers to a machine where you are deliberately testing unfinished code.

**Safer version.**

- Keep the server local and the account ordinary. On Windows the installer asks you not to run its wizard as administrator; on Ubuntu the game runs as the locked `rustserver` account.
- Read every `.cs` file before you place it in a plugin folder. Your own code is the only code you can be sure of.
- Treat the framework installer's downloads with the checks the guide describes (official GitHub release, SHA-256 match) but remember the installer's own statement: the hash is not a publisher signature.
- Know the default behaviours of the framework. The installer's Ubuntu guide notes that Carbon sends usage analytics unless turned off in its config file and that Oxide downloads its plugin compiler from its own site when it first runs; the installer does not check that file.
- Keep logs private. The installer's `docs/QUALIFICATION.md` says the Windows `logs` view shows the game's log, which can hold player addresses. Do not paste raw logs into public chats.

## Performance considerations

A development server competes with your editor, a browser and the Rust client for memory. The installer warns below 12 GiB of RAM and uses smaller defaults, and Facepunch's wiki describes about 12 GB free memory for a server as a starting point. Choose a small world, a low player limit and stable build. Every framework switch and every update downloads the Rust server again and keeps older copies, so watch free disk space and use the installer's `cleanup` command only after reading what it will delete. Close the server window while you do not need it. A server left running unattended for days is also a server that has to be updated.

## Practice exercises

1. Fill in the plan above for your own computer. Choose Oxide or Carbon and write one sentence explaining why.
2. Write down which of these commands you would use to check the framework version on Oxide and on Carbon, and in which window you would type them.
3. List the four plugin-related folders for your chosen framework (plugins, settings, data, and the folder the installer moves disabled plugins into), using the correct Oxide or Carbon names.
4. Write a "bad day" paragraph: if a plugin corrupted your development world, which backup would you restore, and how would you check it first?
5. Explain in three sentences why the installer's guide asks you not to add a framework to a managed server by hand.

## Exercise solutions

<details>
<summary>Solution 1</summary>

A good plan names one framework only, a small world, `127.0.0.1` access only, and a backup that has been verified. The reason for the framework can be practical: Oxide has the larger body of existing plugins; Carbon documents `Carbon.targets` for IDE setup. Either answer is correct if you give a reason and the plan keeps one framework per server.

</details>


<details>
<summary>Solution 2</summary>

Oxide: `oxide.version`. Carbon: `c.version`. Type them in the server console window, or in the Rust client's <kbd>F1</kbd> console if your account is a server owner. Carbon does not recognise `o.` commands: all Carbon console commands use the `c.` prefix.

</details>


<details>
<summary>Solution 3</summary>

Oxide: `oxide/plugins`, `oxide/config`, `oxide/data`, and the installer's disabled-plugins folder beside `plugins` (named `disabled-plugins` on Windows and `plugins-disabled` on Ubuntu). Carbon: `carbon/plugins`, `carbon/configs` (note the extra s), `carbon/data` and the same disabled folder. The folders sit under the installer's `game` folder.

</details>


<details>
<summary>Solution 4</summary>

Stop the server, run the installer's snapshot listing, pick the newest backup you verified before you started experimenting, check it with the verify command, restore it while the server is stopped, then start the server and confirm the world loads. After a restore, re-check admin roles, because the restore replaces the whole identity.

</details>


<details>
<summary>Solution 5</summary>

The installer records which framework it installed and which files it owns. A hand-added framework looks like an unknown change, so the manager refuses to update or switch it rather than risk overwriting files it cannot account for. Using the `framework` command keeps the download checked, the previous installation available for rollback and your plugin files carried over.

</details>


## Knowledge check

**Question:** Why use a separate development server?

- Because plugins cannot run on a live server
- Because testing and mistakes should never affect real players or the live world
- Because Rust requires two servers to run plugins

<details>
<summary>Show the answer</summary>

**Answer:** Because testing and mistakes should never affect real players or the live world

A development server lets you reload, crash and repair plugins without consequences for players.

</details>


**Question:** Which statement about Oxide and Carbon on one server is correct?

- Both can run side by side if they use different plugin folders
- They cannot be installed on the same server
- Carbon is always installed inside the oxide folder

<details>
<summary>Show the answer</summary>

**Answer:** They cannot be installed on the same server

Carbon's documentation states that Oxide and Carbon cannot coexist, because Oxide ships patched game files while Carbon patches in memory.

</details>


**Question:** What did the installer's documentation say about the framework installation in 2.0.0-rc.1?

- It had been qualified on Windows and Ubuntu with many third-party plugins
- It had limited testing, on Windows only, with a small test plugin
- It did not exist

<details>
<summary>Show the answer</summary>

**Answer:** It had limited testing, on Windows only, with a small test plugin

docs/EXTENSIONS.md describes limited rc.1 testing. Later 2.0.0 test builds were tried on real servers, but not with real players.

</details>


**Question:** Where does an Oxide plugin file go on the installer's Ubuntu server?

- /opt/rustserver/oxide/plugins
- /opt/rustserver/game/oxide/plugins
- /etc/rust-dedicated/plugins

<details>
<summary>Show the answer</summary>

**Answer:** /opt/rustserver/game/oxide/plugins

The Ubuntu guide names /opt/rustserver/game/oxide/plugins and /opt/rustserver/game/carbon/plugins.

</details>


## Further reading

- [Facepunch wiki: Creating a server](https://wiki.facepunch.com/rust/Creating-a-server) for the game's own server requirements, startup arguments and the note that a framework must be reapplied after a server update.
- [Carbon: configuring Carbon](https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/owners/configuring-carbon.md) for the `config.json` keys such as `DeveloperMode` and `Watchers` that later lessons use.
- [Oxide docs: installing plugins](https://docs.oxidemod.com/guides/owners/install-plugins) for where plugin files go and how Oxide compiles a dropped `.cs` file.
- [Carbon: porting from Oxide](https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/owners/oxide-porting.md) for why the two frameworks cannot share a server and which folders differ.
- [Rust Server Installer releases](https://github.com/djacidfx/Rust-Server-Installer/releases) for the packages and the `SHA256SUMS` file the installer's own guide tells you to check.


---

← [L108 Writing readable code: naming, comments and structure](Academy-L108-Writing-readable-code-naming-comments-and-structure) | [L020 Windows development setup](Academy-L020-Windows-development-setup) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
