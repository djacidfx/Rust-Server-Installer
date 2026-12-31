# Rust Server Installer

![WildCat Studio — Engineering. Innovation. Imagination.](img/wildcat-studio-hero.webp)

**[Product page](https://wildcatstudio.us/rust-server-installer/)** · **[Online Administrator Handbook](https://wildcatstudio.us/rust-server-installer/handbook/)** · **[Downloads](https://github.com/djacidfx/Rust-Server-Installer/releases)** · **[Administrator Wiki](https://github.com/djacidfx/Rust-Server-Installer/wiki)**

> [!NOTE]
> **This branch is 2.1.0-alpha.2: 2.1.0-alpha.1, the experimental remote administration preview, with the Update Center added. It has not been published.** The recommended download is 2.0.0, described below.

**[System requirements & preflight checks](docs/SYSTEM_REQUIREMENTS.md)** · [Test history](docs/TEST_HISTORY.md) · [Quick start](docs/QUICK_START.md) · [Troubleshooting](docs/OPERATIONS.md) · [Offline handbook](Rust_Server_Administrator_Handbook.html) (included in each download) · [Issues](https://github.com/djacidfx/Rust-Server-Installer/issues) · [WildCat Studio](https://wildcatstudio.us/) · [Support WildCat Studio](https://wildcatstudio.us/support/)

## Version 2.0.0

**2.0.0 is the current stable release.** Download it from the [release list](https://github.com/djacidfx/Rust-Server-Installer/releases). RC2 and RC1 are superseded pre-releases, and RC1 has known security and data-loss defects, so do not use it. 2.0.1-beta.1 (a development preview) and 2.1.0-alpha.1 (an experimental remote administration preview) remain published as separate previews. They are not part of 2.0.0 and I do not recommend them for a server you care about. Remote administration in the alpha is experimental.

> [!IMPORTANT]
> I have not verified licensed gameplay, player connectivity over LAN or the internet, or player-visible behavior. I have deferred those checks and the first-time player walkthrough until after publication. A listening server or a successful local console query does not establish that a player can join.
>
> I also have not verified the Update Center against the real signed update feed, whether a second update source is independent of the first, or Windows Authenticode signing. See [known limits](#known-limits).

Keep a verified backup before upgrading. See the [release notes and change history](RELEASE_NOTES.md) for manual upgrades from RC1 and RC2.

[![License GPL v3](https://img.shields.io/badge/license-GPL_v3-blue)](LICENSE)
[![Version](https://img.shields.io/badge/version-2.0.0-blue)](RELEASE_NOTES.md)
[![Windows](https://img.shields.io/badge/Windows-11_x64-0078D4)](windows/README.md)
[![Ubuntu](https://img.shields.io/badge/Ubuntu-24.04_LTS-E95420)](ubuntu/README.md)
[![Issues](https://img.shields.io/github/issues/djacidfx/Rust-Server-Installer)](https://github.com/djacidfx/Rust-Server-Installer/issues)

**A guided dedicated-server setup utility for Rust, maintained by WildCat Studio.**

Set up a dedicated server for the multiplayer survival game Rust. The guided installer downloads the server through SteamCMD, helps you choose a world and gives you a menu for day-to-day administration.

**Free to use.** Download the Windows or Ubuntu archive from the [release list](https://github.com/djacidfx/Rust-Server-Installer/releases) and read the guide inside it. PowerShell is the supported installer on Windows and Bash on Ubuntu. `Start-Installer.bat` in the Windows package only checks the folder and starts the PowerShell installer. Keep existing servers separate and read the [migration guide](docs/MIGRATION.md).

## Screenshots

Real screens from version 2.0.0-rc.1 running real Rust servers in test virtual machines. The online handbook shows [the whole walkthrough](https://wildcatstudio.us/rust-server-installer/handbook/).

| Windows 11 | Ubuntu 24.04 LTS |
|---|---|
| ![Windows server manager with a dashboard reading Ready and a numbered menu](img/windows-dashboard-menu.webp) | ![Ubuntu server manager with a dashboard reading Ready and a numbered menu](img/ubuntu-dashboard-menu.webp) |
| Manager dashboard and menu | Manager dashboard and menu |
| ![Windows review screen listing the server settings before anything is downloaded](img/windows-install-review.webp) | ![Ubuntu review screen for adding a second server, asking to type INSTALL](img/ubuntu-install-review.webp) |
| Review before anything is installed | Review before adding a second server |

## At a glance

| Topic | What to know |
|---|---|
| Product | Setup and management for **Rust Dedicated Server**, Steam app **258550** |
| Platforms | Windows 11 x64 and Ubuntu 24.04 LTS x86-64. See [what is tested](docs/PLATFORMS.md) |
| Server types | Vanilla, Oxide/uMod and Carbon on both ([about Linux](#modding-on-ubuntu-and-linux)) |
| Audience | First-time administrators, hobby communities and experienced self-hosters |
| Cost | Free software under GPLv3. No paid feature unlocks |
| Risk | Updates, restores and wipes change world data. **Verify a backup first** |

## Get started

> [!TIP]
> **Before installing:** Review the [system requirements and read-only preflight checks](docs/SYSTEM_REQUIREMENTS.md). The optional diagnostic scripts are included in the 2.0.0 downloads: `windows/Test-Prerequisites.ps1` in the Windows archive and `ubuntu/check-prerequisites.sh` in the Ubuntu archive ([Windows PowerShell](windows/Test-Prerequisites.ps1) and [Ubuntu Bash](ubuntu/check-prerequisites.sh) in the repository). They do not install dependencies or change system settings. The [machine-readable prerequisites inventory](config/prerequisites.json) is informational and is not used by the installer.


Download the archive for your platform, check it against `SHA256SUMS`, and extract it before running anything. `READ-ME-FIRST.txt` gives the first steps. For the first run choose Quick Start and leave internet access to the game closed.

| Platform | Requirements | Install | Manage |
|---|---|---|---|
| [Ubuntu](ubuntu/README.md) | 24.04 LTS x86-64, Python 3, sudo, systemd | Open Terminal here and run `sudo bash ubuntu-install.sh` | `sudo rustctl` |
| [Windows](windows/README.md) | Windows 11 x64, local NTFS, ordinary account, 64-bit PowerShell | Double-click the included Start-Installer.bat | OpenServerManager.bat in the server folder |

The manager shows a dashboard and a grouped menu. `appearance` chooses enhanced, classic or plain screens. What has and has not been tested is listed in [platforms and known limitations](docs/PLATFORMS.md). The platform guides linked above are those of this development version. For 2.0.0-rc.2 use the [Windows 2.0.0-rc.2](https://github.com/djacidfx/Rust-Server-Installer/blob/v2.0.0-rc.2/windows/README.md) or [Ubuntu 2.0.0-rc.2](https://github.com/djacidfx/Rust-Server-Installer/blob/v2.0.0-rc.2/ubuntu/README.md) guide, and for the earlier candidate the [Windows 2.0.0-rc.1](https://github.com/djacidfx/Rust-Server-Installer/blob/v2.0.0-rc.1/windows/README.md) or [Ubuntu 2.0.0-rc.1](https://github.com/djacidfx/Rust-Server-Installer/blob/v2.0.0-rc.1/ubuntu/README.md) guide.

Allow at least 20 GiB free before installing and additional space for each retained backup, update and rollback. Start with a small world and light player load. With 2.0.0-rc.1 a 14 GiB VM was used for Ubuntu testing. Actual memory needs vary. Both platforms require internet access, Steam terms review and a substantial download. The setup uses anonymous Steam access. Do not enter personal Steam passwords.

> **A quick warning from your future self:** Read the [backup and recovery guide](https://github.com/djacidfx/Rust-Server-Installer/wiki/Backups-and-Recovery) before touching the [wipe guide](https://github.com/djacidfx/Rust-Server-Installer/wiki/Wipes-and-Scheduling). Your players will appreciate not losing three weeks of progress because someone clicked the exciting button.

New to hosting? Work through the [first-server walkthrough](https://github.com/djacidfx/Rust-Server-Installer/wiki/First-Server-Walkthrough) and the [preparation checklist](https://github.com/djacidfx/Rust-Server-Installer/wiki/Requirements-and-Preparation).

Facepunch [currently lists](https://wiki.facepunch.com/rust/Creating-a-server) 12 GB of free RAM and 15 GB of free disk for a dedicated server, with an SSD strongly preferred. Larger maps, more players and plugins need more.

## Coming from RC1

2.0.0-rc.1 has known defects: on Ubuntu a reboot or shutdown did not save the world, on Windows `framework` did not carry plugins, settings or data, and Carbon's own updater stayed switched on. They are fixed in 2.0.0, as they were in RC2. If you still run RC1, copy `game\oxide` or `game\carbon` somewhere safe before using `framework`, keep a verified backup and do one manual upgrade from the 2.0.0 package. The [release notes](RELEASE_NOTES.md) and [platform notes](docs/PLATFORMS.md#known-issues-in-200-rc1) give the details.

## Modding on Ubuntu and Linux

Rust dedicated servers on Linux, Ubuntu included, run Oxide/uMod and Carbon. Installing and switching Oxide/uMod and Carbon, managing an Oxide plugin and game updates and rollback with either framework were tried on real Windows and Ubuntu servers in disposable virtual machines. See the [build-specific evidence](docs/TEST_HISTORY.md). Plugin behavior with real players and third-party plugins were not verified. 2.0.0-rc.1 automated frameworks on Windows only. If you add a framework by hand to a server the manager controls, it refuses to update or roll back that server. See the [modding guide](https://wildcatstudio.us/rust-server-installer/#modding) and [first-plugin walkthrough](https://wildcatstudio.us/rust-server-installer/handbook/#mod-start).

## New in 2.1.0-alpha.1

Experimental. Tested with stand-ins only; nothing here has been tried against a real host or panel.

- Remote maintenance from your own computer: Linux and Windows servers over SSH, Pterodactyl panels, servers run by AMP, and hosts that only offer SFTP. Start with `python3 remote/rustremote.py menu`, or option 6 of the Windows installer menu. Read [remote maintenance](docs/REMOTE.md) first.
- Windows automatic updates wait when a scheduled wipe is less than three hours away, and can warn players with a countdown. `auto-update cancel` ends it.
- New guides: [configuration reference](docs/CONFIGURATION.md), [backups and disaster recovery](docs/BACKUP_RECOVERY.md) and [troubleshooting](docs/TROUBLESHOOTING.md).

## New in 2.0.1-beta.1

Not yet tried on a real system.

- The settings editor also offers radiation, building stability and decay speed, and finds a setting with `/word`.
- Switching to a custom map checks its fingerprint against the one you last accepted, and keeps a copy of the three most recently checked maps when at least 5 GiB of disk space is free.
- Change history stays in order when the computer's clock changes.
- `uninstall all` removes the servers one at a time, each with its own typed phrase.
- `restore undo` finishes undoing a restore that was cut off, on Windows as well as on Ubuntu.

## New since 2.0.0-rc.1

**Also in 2.0.0-rc.1:** guided install, the manager, verified backups and restore, updates and rollback, wipes and schedules, several servers, and on Windows Oxide/uMod, Carbon, custom map links and a network report.

**Added after 2.0.0-rc.1:**

| Area | Windows | Ubuntu |
|---|---|---|
| Settings editor, presets, saved configurations, saved maps and map rotation | Yes | Yes |
| Who is online, announcements, kick, ban, unban and one-line console commands | Yes | Yes |
| Player and server FPS history, automatic updates, webhook notifications | Yes | Yes |
| Restart of a server that stops answering (opt in) | Yes, with crash restart | Yes, with history |
| Plugin management, plugin files in backups | Yes | Yes |
| Server Doctor, support report, uninstall, rename, clone, archive | Yes | Yes |
| Oxide/uMod, Carbon, custom maps, network report | As in rc.1 | New |
| Crash restart with limits | New | Now three restarts, with limits on backups |
| Asks the game to save on shutdown and reboot (not guaranteed) | Not included | New |
| Guided recovery of interrupted work | Wipe, update and rollback | Restore |

The [platform notes](docs/PLATFORMS.md#new-in-200-rc2) say how each works. Most of them were tried on real servers on earlier 2.0.0 test builds, with an earlier form of this feature code, and not repeated on this version; the [test history](docs/TEST_HISTORY.md) says which, and anything not listed there has automated tests only. Remote console (RCON) is not offered; a safe design is planned for consideration in 2.1.0. Other deferred work is listed in the [roadmap issue](https://github.com/djacidfx/Rust-Server-Installer/issues/65), and progress toward 2.0.0 in the [readiness issue](https://github.com/djacidfx/Rust-Server-Installer/issues/66). No dates are promised.

## Updating the installer

From 2.0.0 the manager has an **Update Center** for its own scripts. It is separate from `update`, which updates the Rust game.

| You want to | Windows manager | Ubuntu |
|---|---|---|
| See whether a newer version exists | `update-center check` | `sudo rustctl update-center check` |
| Install it | `update-center install` | `sudo rustctl update-center install` |
| Install without internet access | `update-center from FILE.zip` | `sudo rustctl update-center from FILE.zip` |
| Go back to the previous manager | `update-center rollback` | `sudo rustctl update-center rollback` |

Running servers keep running unless a release says it needs a restart, and then you are asked first. Automatic installs and update notifications are off until you turn them on. An update is installed only if it is signed by a key this copy trusts. See [updating the management software](docs/OPERATIONS.md#updating-the-management-software).

**What you see until the first signed index is published.** `update-center check` reads a signed index from the addresses in the installed trust file (`update-trust.json`): the first one, then the second if the first has none or fails. If no signed index has been published at either, the check cannot continue. On Ubuntu it says "No usable update index could be downloaded. Nothing was changed." and lists both addresses with the error for each. On Windows it lists both addresses with their errors. Nothing on your server is changed, and your installation is not at fault. `update-center from FILE.zip` still works with a downloaded archive and the `update-index.json` and `update-index.json.sig` files beside it. Once a signed index is published at either address, this no longer applies.

## Connect to your server

Wait until the server reports that it has started. On the same computer, open Rust, press **F1** and enter the following, changing the number if you chose another game port:

```text
client.connect 127.0.0.1:28015
```

From another computer on your network, choose network play during setup and use the server's local address. Internet players also need router changes, which the installer does not make. On Ubuntu, setup can add UFW rules for the game and query ports if you agree. See [networking](https://github.com/djacidfx/Rust-Server-Installer/wiki/Networking-and-Connections).

## Owners and moderators

Stop the server, then add your own 17-digit Steam64 ID. An owner has full control, so use a moderator role for helpers.

| Platform | Add a moderator | Review roles |
|---|---|---|
| Windows | Open `OpenServerManager.bat` in the server folder, choose `admin`, then answer `moderatorid` and the ID | Choose `admins` |
| Ubuntu | `sudo rustctl admin moderatorid YOUR_STEAM64_ID` | `sudo rustctl admins` |

Use `ownerid` instead of `moderatorid` only for people you fully trust.

## What you can do

- Choose a name, description, player limit, terrain seed, map size and network settings. Try local play before sharing.
- Start, inspect, stop and restart the selected server. Windows shutdown requires console participation.
- Review owner and moderator access. Remote console login is not available. Do not expose RCON.
- Make verified offline copies, stage a restore, validate a new server build or return to the previous local version.
- Schedule offline backups and preview the exact files for a world or blueprint reset.

- Run several separate servers on one computer, keep a chosen number of backups, and export copies to another disk.

Keep copies on a separate private disk. A local snapshot shares the server's permissions and storage. Read [operations and recovery](docs/OPERATIONS.md) before altering an existing world and [security guidance](SECURITY.md) before sharing access. Framework installation, plugin management and game update and rollback with Oxide/uMod and Carbon were tried on real servers on both platforms. A custom map link was tried on a real server on an earlier 2.0.0 test build. Plugins with real players were not tried.

## Known limits

- **Ubuntu: saving on shutdown is not guaranteed.** A reboot, shutdown or `systemctl stop` asks the game to save, but if no save is confirmed within 150 seconds the game ends without saving. Run `sudo rustctl stop` first when you can.
- **Windows: restarting the PC or signing out does not save the world.** The Windows manager does not ask the game to save on restart or sign-out, so the play since the last automatic save (the installer sets a 60-second interval) can be lost. Stop the server with the manager first. Restarting or signing out while an automatic update is still starting the server may also leave it stopped.
- **Windows PowerShell 5.1 with two servers.** My strict comparison of both complete worlds during an Update Center install passed on a four-core test guest after four earlier runs on a slower profile failed it. Those runs failed because normal 60-second autosaves overlapped the comparison. I saw no sign of corruption, but I cannot show that every write was observed. The slower profile still overlaps autosaves. See the [test history](docs/TEST_HISTORY.md).
- **Not verified:** licensed gameplay and real client connections, the first-time player walkthrough, a trial against the real signed update feed, whether a second update source is independent of the first, and Windows Authenticode signing. The Update Center was tried with disposable signing keys and a test feed.
- **Remote console (RCON) is not offered.** 2.1.0-alpha.1 is an experimental remote administration preview. It is not part of 2.0.0 and is not supported for production.

## Documentation

| Guide | What you will learn |
|---|---|
| [Product page](https://wildcatstudio.us/rust-server-installer/) | Downloads, screenshots and what is tested |
| [Online Administrator Handbook](https://wildcatstudio.us/rust-server-installer/handbook/) | The whole journey with pictures, searchable |
| [Windows](windows/README.md) / [Ubuntu](ubuntu/README.md) | Installing and managing on each platform |
| [Quick start](docs/QUICK_START.md) | A first private server |
| [Operations](docs/OPERATIONS.md) | Backups, updates, restores and networking |
| [Configuration reference](docs/CONFIGURATION.md) | Every setting, its allowed values and the commands that change them |
| [Backups and disaster recovery](docs/BACKUP_RECOVERY.md) | What a backup holds, how to move and restore one, and what to do after a crash |
| [Troubleshooting guide](docs/TROUBLESHOOTING.md) | Start, connection, download and remote problems |
| [Remote maintenance](docs/REMOTE.md) | Rented servers over SSH, Pterodactyl and AMP panels, and SFTP-only hosts (2.1.0 development) |
| [Platforms and limitations](docs/PLATFORMS.md) | What is tested, what is not |
| [Frameworks and custom maps](docs/EXTENSIONS.md) | Oxide/uMod, Carbon and `.map` files |
| [Offline handbook](Rust_Server_Administrator_Handbook.html) | The copy in each download; also as [one file](https://wildcatstudio.us/rust-server-installer/handbook/Rust_Server_Administrator_Handbook_2.0.0-rc.1.htm) (the 2.0.0-rc.1 edition) |
| [Wiki home](https://github.com/djacidfx/Rust-Server-Installer/wiki) | All Wiki chapters, with [release status and known issues](https://github.com/djacidfx/Rust-Server-Installer/wiki/Release-Status) |
| [Configuration](https://github.com/djacidfx/Rust-Server-Installer/wiki/Server-Configuration) | Identity, world, ports and player limits |
| [Administrators and security](https://github.com/djacidfx/Rust-Server-Installer/wiki/Security-and-Administrators) | SteamID64, permissions and credentials |
| [Backups](https://github.com/djacidfx/Rust-Server-Installer/wiki/Backups-and-Recovery) / [Wipes](https://github.com/djacidfx/Rust-Server-Installer/wiki/Wipes-and-Scheduling) / [Updates](https://github.com/djacidfx/Rust-Server-Installer/wiki/Updates-and-Maintenance) | Safe maintenance |
| [Modded setup](https://github.com/djacidfx/Rust-Server-Installer/wiki/Modded-Server-Setup) / [Plugins](https://github.com/djacidfx/Rust-Server-Installer/wiki/Installing-and-Configuring-Plugins) | Frameworks and plugins |
| [Troubleshooting](https://github.com/djacidfx/Rust-Server-Installer/wiki/Troubleshooting) | Diagnostics and useful bug reports |

## Security checklist

- Do not expose RCON. The installer does not offer it.
- Keep the operating system, Rust server and frameworks updated.
- Open only the game and query ports you need, and only to the networks you intend.
- Treat backups and exports as private. They contain credentials, administrator lists and player data.
- Install plugins and maps only from sources you trust. Plugins run with your server account's access.
- Verify a backup and test a restore before you rely on it.

## Troubleshooting

| Symptom | Try |
|---|---|
| SteamCMD or Rust does not download | Check the internet connection and free disk space, then read the platform guide's recovery section |
| Server does not start | Check status and logs. Look for busy ports and low memory |
| Setup stopped part way | Run setup again the same way; it offers to finish the same installation |
| Friends cannot connect | Confirm the server is running, then check the address, game port, firewall and router. On Windows, run `diagnose` |
| Plugins fail after an update | Check that the framework supports the new build. Rolling back also returns saves to their earlier state |

When you [report a problem](https://github.com/djacidfx/Rust-Server-Installer/issues), include your operating system, the step that failed and whether you use Oxide or Carbon. Remove passwords, Steam details and IP addresses first.

## Community

Read the [contribution guide](CONTRIBUTING.md), [license](LICENSE), [attribution](ATTRIBUTION.md) and [third-party notices](THIRD_PARTY.md). No Steam, Rust or mod binaries are included.

This is an independent community utility and is not affiliated with or endorsed by Facepunch Studios or Valve.

## Acknowledgments and Support

WildCat Studio develops and maintains this project. If you find it useful or build upon our work, I would appreciate acknowledgment of WildCat Studio as the original project creator.

If you would like to support continued development, voluntary donations are always appreciated but never required. The installer never processes payments or tracks whether you donate.

Support: <https://wildcatstudio.us/support/>

These requests are voluntary and do not impose additional conditions on the applicable software licenses. All existing copyright notices and third-party licensing obligations remain applicable.
