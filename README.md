# Rust Server Installer

**[Open the offline Administrator Handbook](Rust_Server_Administrator_Handbook.html)** · [Administrator Wiki](https://github.com/djacidfx/Rust-Server-Installer/wiki) · Save the HTML file and open it in a browser.

**[WildCat Studio](https://wildcatstudio.us/)** · [Quick start](docs/QUICK_START.md) · [Troubleshooting](docs/OPERATIONS.md) · [Issues](https://github.com/djacidfx/Rust-Server-Installer/issues) · [Support WildCat Studio](https://wildcatstudio.us/support/)

> [!IMPORTANT]
> **Active development — not yet release-ready.** The Windows and Ubuntu installers, automated server management, backups, wipe scheduling, and documentation are being actively developed and qualified. Features under development may be incomplete or change. Do not rely on development branches for production servers; use a verified backup and review the latest release notes before installing or upgrading.

[![License GPL v3](https://img.shields.io/badge/license-GPL_v3-blue)](LICENSE)
[![Development preview](https://img.shields.io/badge/status-development_preview-orange)](RELEASE_NOTES.md)
[![Windows](https://img.shields.io/badge/Windows-under_test-0078D4)](windows/README.md)
[![Ubuntu](https://img.shields.io/badge/Ubuntu-under_test-E95420)](ubuntu/README.md)
[![Issues](https://img.shields.io/github/issues/djacidfx/Rust-Server-Installer)](https://github.com/djacidfx/Rust-Server-Installer/issues)

## 📚 Administrator Wiki

**New to hosting a Rust server?** Start with the [complete Administrator Wiki](https://github.com/djacidfx/Rust-Server-Installer/wiki) for guided Windows and Ubuntu documentation, server configuration, networking, administrator permissions, backups, wipes, maintenance, and troubleshooting. The Wiki includes a navigation sidebar and footer, with clear labels for functionality that is still under active development.

> **A quick warning from your future self:** Read the [backup and recovery guide](https://github.com/djacidfx/Rust-Server-Installer/wiki/Backups-and-Recovery) before touching the [wipe guide](https://github.com/djacidfx/Rust-Server-Installer/wiki/Wipes-and-Scheduling). Your players will appreciate not losing three weeks of progress because someone clicked the exciting button.


**A guided dedicated-server setup utility for Rust, maintained by WildCat Studio.**

Set up a dedicated server for the multiplayer survival game Rust. The guided installer downloads the server through SteamCMD, helps you choose a world and gives you a menu for day-to-day administration.

**Free to use. Development preview for isolated testing.** Public hosting and recovery of valuable worlds still require qualification. The [release archive](https://github.com/djacidfx/Rust-Server-Installer/releases) contains an older standalone batch installer. It does not contain this preview. Keep existing servers separate and read the [migration guide](docs/MIGRATION.md).

## At a glance

| Topic | What to know |
|---|---|
| Product | Setup and management for **Rust Dedicated Server**, Steam app **258550** |
| Platforms | Windows 11 x64 and Ubuntu 24.04 LTS x86-64, both under test |
| Server types | Vanilla on both. Oxide/uMod, Carbon and custom maps on Windows only |
| Audience | First-time administrators, hobby communities and experienced self-hosters |
| Cost | Free software under GPLv3. No paid feature unlocks |
| Risk | Updates, restores and wipes change world data. **Verify a backup first** |

## Get started

Use a complete preview checkout or verification package containing both platform folders. Extract it before running anything. For the first trial choose Quick Start and leave internet access to the game closed.

| Platform | Requirements for testing | Install | Manage |
|---|---|---|---|
| [Ubuntu](ubuntu/README.md) | 24.04 LTS x86-64, Python 3, sudo, systemd | Open Terminal here and run `sudo bash ubuntu-install.sh` | `sudo rustctl` |
| [Windows](windows/README.md) | Windows 11 x64, local NTFS, ordinary account, 64-bit PowerShell | Double-click the included Setup.bat | OpenServerManager.bat in the server folder |

Windows 11 has been exercised with a real Rust server from first install through day-to-day maintenance, on one test virtual machine with the server set up for that computer only; no player has joined it. Ubuntu 24.04 has been exercised the same way with the server set up for that computer only, including two servers running together and a scheduled wipe. Windows 10 and Windows Server, standard (non-administrator) Windows accounts, player connections, internet hosting and staging remain unqualified. No supported production matrix has been declared.

Allow at least 20 GiB free before installing and additional space for each retained backup, update and rollback. Start with a small world and light player load. A 14 GiB VM was used for Ubuntu testing. Actual memory needs vary. Both platforms require internet access, Steam terms review and a substantial download. The setup uses anonymous Steam access. Do not enter personal Steam passwords.

New to hosting? Work through the [first-server walkthrough](https://github.com/djacidfx/Rust-Server-Installer/wiki/First-Server-Walkthrough) and the [preparation checklist](https://github.com/djacidfx/Rust-Server-Installer/wiki/Requirements-and-Preparation).

Facepunch [currently lists](https://wiki.facepunch.com/rust/Creating-a-server) 12 GB of free RAM and 15 GB of free disk for a dedicated server, with an SSD strongly preferred. Larger maps, more players and plugins need more.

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
- Review owner and moderator access. Remote console login is unavailable in this preview. Do not expose RCON.
- Make verified offline copies, stage a restore, validate a new server build or return to the previous local version.
- Schedule offline backups and preview the exact files for a world or blueprint reset.

- Run several separate servers on one computer, keep a chosen number of backups, and export copies to another disk.

Keep copies on a separate private disk. A local snapshot shares the server's permissions and storage. Read [operations and recovery](docs/OPERATIONS.md) before altering an existing world and [security guidance](SECURITY.md) before sharing access. Ubuntu installs vanilla procedural maps only. Windows mod framework and custom map support has had only limited testing on a real server: Oxide/uMod and Carbon with a small test plugin, and a direct link to a copy of a procedural map.

## Documentation

| Guide | What you will learn |
|---|---|
| [Windows](windows/README.md) / [Ubuntu](ubuntu/README.md) | Installing and managing on each platform |
| [Quick start](docs/QUICK_START.md) | A first private server |
| [Operations](docs/OPERATIONS.md) | Backups, updates, restores and networking |
| [Frameworks and custom maps](docs/EXTENSIONS.md) | Oxide/uMod, Carbon and `.map` files |
| [Administrator Handbook](Rust_Server_Administrator_Handbook.html) | Offline reference |
| [Wiki home](https://github.com/djacidfx/Rust-Server-Installer/wiki) | All Wiki chapters |
| [Configuration](https://github.com/djacidfx/Rust-Server-Installer/wiki/Server-Configuration) | Identity, world, ports and player limits |
| [Administrators and security](https://github.com/djacidfx/Rust-Server-Installer/wiki/Security-and-Administrators) | SteamID64, permissions and credentials |
| [Backups](https://github.com/djacidfx/Rust-Server-Installer/wiki/Backups-and-Recovery) / [Wipes](https://github.com/djacidfx/Rust-Server-Installer/wiki/Wipes-and-Scheduling) / [Updates](https://github.com/djacidfx/Rust-Server-Installer/wiki/Updates-and-Maintenance) | Safe maintenance |
| [Modded setup](https://github.com/djacidfx/Rust-Server-Installer/wiki/Modded-Server-Setup) / [Plugins](https://github.com/djacidfx/Rust-Server-Installer/wiki/Installing-and-Configuring-Plugins) | Frameworks and plugins |
| [Troubleshooting](https://github.com/djacidfx/Rust-Server-Installer/wiki/Troubleshooting) | Diagnostics and useful bug reports |

## Security checklist

- Do not expose RCON. It is not available in this preview.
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
| Friends cannot connect | Confirm the server is running, then check the address, game port, firewall and router. On Windows, run `diagnose` |
| Plugins fail after an update | Check that the framework supports the new build. Rolling back also returns saves to their earlier state |

When you [report a problem](https://github.com/djacidfx/Rust-Server-Installer/issues), include your operating system, the step that failed and whether you use Oxide or Carbon. Remove passwords, Steam details and IP addresses first.

## Before a release

Both platforms still need complete real-server qualification, player connection tests and recovery drills. The [issue tracker](https://github.com/djacidfx/Rust-Server-Installer/issues) shows what remains.

## Community

Read the [contribution guide](CONTRIBUTING.md), [license](LICENSE) and [third-party notices](THIRD_PARTY.md). No Steam, Rust or mod binaries are included.

This is an independent community utility and is not affiliated with or endorsed by Facepunch Studios or Valve.

This software is completely free. Donations are voluntary and never change features. Visit [Support WildCat Studio](https://wildcatstudio.us/support/) to choose a contribution method on the website. The installer never processes payments or tracks whether you donate.
