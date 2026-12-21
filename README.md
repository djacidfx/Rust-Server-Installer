# Rust Server Installer

![WildCat Studio — Engineering. Innovation. Imagination.](img/wildcat-studio-hero.webp)

**[Product page](https://wildcatstudio.us/rust-server-installer/)** · **[Online Administrator Handbook](https://wildcatstudio.us/rust-server-installer/handbook/)** · **[Download 2.0.0-rc.2 (recommended)](https://github.com/djacidfx/Rust-Server-Installer/releases/tag/v2.0.0-rc.2)** · **[Administrator Wiki](https://github.com/djacidfx/Rust-Server-Installer/wiki)**

**[System requirements & preflight checks](docs/SYSTEM_REQUIREMENTS.md)** · [RC3 qualification status (development only)](docs/RC3_QUALIFICATION_STATUS.md) · [Quick start](docs/QUICK_START.md) · [Troubleshooting](docs/OPERATIONS.md) · [Offline handbook](Rust_Server_Administrator_Handbook.html) (included in each download) · [Issues](https://github.com/djacidfx/Rust-Server-Installer/issues) · [WildCat Studio](https://wildcatstudio.us/) · [Support WildCat Studio](https://wildcatstudio.us/support/)

> [!NOTE]
> **This branch is the 2.0.0-rc.3 candidate, which adds the Update Center. It has not been published.** The recommended download is still 2.0.0-rc.2, described below.

> [!IMPORTANT]
> **Recommended download: 2.0.0-rc.2** — [Windows](https://github.com/djacidfx/Rust-Server-Installer/releases/download/v2.0.0-rc.2/WildCat-Rust-Server-Installer-2.0.0-rc.2-windows.zip) · [Ubuntu](https://github.com/djacidfx/Rust-Server-Installer/releases/download/v2.0.0-rc.2/WildCat-Rust-Server-Installer-2.0.0-rc.2-ubuntu.zip) · [checksums](https://github.com/djacidfx/Rust-Server-Installer/releases/download/v2.0.0-rc.2/SHA256SUMS) · [release page](https://github.com/djacidfx/Rust-Server-Installer/releases/tag/v2.0.0-rc.2)
>
> **Full real-system qualification is still outstanding.** RC2 passed automated tests. I also used it on real Rust servers in isolated Windows and Ubuntu upgrade trials. Those results are provisional. RC2 remains a prerelease. Try it on a disposable server first, keep verified backups and read the [platforms and limitations](docs/PLATFORMS.md).
>
> 2.0.0-rc.2 is recommended over 2.0.0-rc.1 because it fixes known data-loss and security defects in rc.1.
>
> | Version | Status |
> |---|---|
> | [2.0.0-rc.2](https://github.com/djacidfx/Rust-Server-Installer/releases/tag/v2.0.0-rc.2) | Recommended prerelease |
> | [2.0.0-rc.1](https://github.com/djacidfx/Rust-Server-Installer/releases/tag/v2.0.0-rc.1) | Superseded, with known defects |
> | [2.0.1-beta.1](https://github.com/djacidfx/Rust-Server-Installer/releases/tag/v2.0.1-beta.1) | Development preview |
> | [2.1.0-alpha.1](https://github.com/djacidfx/Rust-Server-Installer/releases/tag/v2.1.0-alpha.1) | Experimental remote administration preview |

[![License GPL v3](https://img.shields.io/badge/license-GPL_v3-blue)](LICENSE)
[![Release candidate](https://img.shields.io/badge/status-release_candidate-orange)](RELEASE_NOTES.md)
[![Windows](https://img.shields.io/badge/Windows-11_x64-0078D4)](windows/README.md)
[![Ubuntu](https://img.shields.io/badge/Ubuntu-24.04_LTS-E95420)](ubuntu/README.md)
[![Issues](https://img.shields.io/github/issues/djacidfx/Rust-Server-Installer)](https://github.com/djacidfx/Rust-Server-Installer/issues)

**A guided dedicated-server setup utility for Rust, maintained by WildCat Studio.**

Set up a dedicated server for the multiplayer survival game Rust. The guided installer downloads the server through SteamCMD, helps you choose a world and gives you a menu for day-to-day administration.

**Free to use.** Download the Windows or Ubuntu archive from the [recommended 2.0.0-rc.2 pre-release](https://github.com/djacidfx/Rust-Server-Installer/releases/tag/v2.0.0-rc.2) and read the guide inside it. PowerShell is the supported installer on Windows and Bash on Ubuntu. `Start-Installer.bat` in the Windows package only checks the folder and starts the PowerShell installer. Keep existing servers separate and read the [migration guide](docs/MIGRATION.md).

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
> **Before installing:** Review the [system requirements and read-only preflight checks](docs/SYSTEM_REQUIREMENTS.md). Optional [Windows PowerShell](windows/Test-Prerequisites.ps1) and [Ubuntu Bash](ubuntu/check-prerequisites.sh) diagnostic scripts are available in the repository. These checks do not install dependencies or change system settings and are **not included in the published RC2 archives**. The [machine-readable prerequisites inventory](config/prerequisites.json) is informational and is not yet integrated into the installer.


Download the archive for your platform, check it against `SHA256SUMS`, and extract it before running anything. `READ-ME-FIRST.txt` gives the first steps. For the first run choose Quick Start and leave internet access to the game closed.

| Platform | Requirements | Install | Manage |
|---|---|---|---|
| [Ubuntu](ubuntu/README.md) | 24.04 LTS x86-64, Python 3, sudo, systemd | Open Terminal here and run `sudo bash ubuntu-install.sh` | `sudo rustctl` |
| [Windows](windows/README.md) | Windows 11 x64, local NTFS, ordinary account, 64-bit PowerShell | Double-click the included Start-Installer.bat | OpenServerManager.bat in the server folder |

The manager shows a dashboard and a grouped menu. `appearance` chooses enhanced, classic or plain screens. What has and has not been tested is listed in [platforms and known limitations](docs/PLATFORMS.md). The platform guides linked above describe 2.0.0-rc.3. For the recommended 2.0.0-rc.2 use the [Windows 2.0.0-rc.2](https://github.com/djacidfx/Rust-Server-Installer/blob/v2.0.0-rc.2/windows/README.md) or [Ubuntu 2.0.0-rc.2](https://github.com/djacidfx/Rust-Server-Installer/blob/v2.0.0-rc.2/ubuntu/README.md) guide, and for the earlier candidate the [Windows 2.0.0-rc.1](https://github.com/djacidfx/Rust-Server-Installer/blob/v2.0.0-rc.1/windows/README.md) or [Ubuntu 2.0.0-rc.1](https://github.com/djacidfx/Rust-Server-Installer/blob/v2.0.0-rc.1/ubuntu/README.md) guide.

Allow at least 20 GiB free before installing and additional space for each retained backup, update and rollback. Start with a small world and light player load. With 2.0.0-rc.1 a 14 GiB VM was used for Ubuntu testing. Actual memory needs vary. Both platforms require internet access, Steam terms review and a substantial download. The setup uses anonymous Steam access. Do not enter personal Steam passwords.

> **A quick warning from your future self:** Read the [backup and recovery guide](https://github.com/djacidfx/Rust-Server-Installer/wiki/Backups-and-Recovery) before touching the [wipe guide](https://github.com/djacidfx/Rust-Server-Installer/wiki/Wipes-and-Scheduling). Your players will appreciate not losing three weeks of progress because someone clicked the exciting button.

New to hosting? Work through the [first-server walkthrough](https://github.com/djacidfx/Rust-Server-Installer/wiki/First-Server-Walkthrough) and the [preparation checklist](https://github.com/djacidfx/Rust-Server-Installer/wiki/Requirements-and-Preparation).

Facepunch [currently lists](https://wiki.facepunch.com/rust/Creating-a-server) 12 GB of free RAM and 15 GB of free disk for a dedicated server, with an SSD strongly preferred. Larger maps, more players and plugins need more.

## Known issues in 2.0.0-rc.1

- **Ubuntu: a reboot, shutdown or `systemctl stop` does not save the world.** You can lose the play since the last automatic save, up to about a minute. Run `sudo rustctl stop` first.
- **Windows: switching or removing a framework leaves plugins behind.** `framework` does not carry plugins, settings or data to the new installation, and its confirmation does not say so. The old copy stays in `previous` only until a later update or switch sets it aside, and `cleanup` then deletes it. Copy `game\oxide` or `game\carbon` (and `game\HarmonyMods` and `game\HarmonyConfig`, if you use them) somewhere safe first. `HarmonyMods` and `HarmonyConfig` are not carried by `update` either.
- **Windows: Carbon updates itself.** Carbon's own updater is left switched on, so a server start can replace Carbon's files with downloads that no checksum has checked.

All three are addressed in 2.0.0-rc.2. The [release notes](RELEASE_NOTES.md) give the limits.

## Modding on Ubuntu and Linux

Rust dedicated servers on Linux, Ubuntu included, run Oxide/uMod and Carbon. 2.0.0-rc.2 installs and manages them on Ubuntu as well as on Windows; this has not yet been qualified on a real system. 2.0.0-rc.1 automates them on Windows only, and if you add a framework by hand to a server it manages, it then refuses to update or roll back that server. See the [modding guide](https://wildcatstudio.us/rust-server-installer/#modding) and [first-plugin walkthrough](https://wildcatstudio.us/rust-server-installer/handbook/#mod-start).

## New in 2.0.0-rc.2

**Also in 2.0.0-rc.1:** guided install, the manager, verified backups and restore, updates and rollback, wipes and schedules, several servers, and on Windows Oxide/uMod, Carbon, custom map links and a network report.

**New since 2.0.0-rc.1, not yet qualified on a real system:**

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

The [platform notes](docs/PLATFORMS.md#new-in-200-rc2) say how each works. Remote console (RCON) is not offered; a safe design is planned for consideration in 2.1.0. Other deferred work is listed in the [roadmap issue](https://github.com/djacidfx/Rust-Server-Installer/issues/65), and progress toward 2.0.0 in the [readiness issue](https://github.com/djacidfx/Rust-Server-Installer/issues/66). No dates are promised.

## Updating the installer

From 2.0.0-rc.3 the manager has an **Update Center** for its own scripts. It is separate from `update`, which updates the Rust game.

| You want to | Windows manager | Ubuntu |
|---|---|---|
| See whether a newer version exists | `update-center check` | `sudo rustctl update-center check` |
| Install it | `update-center install` | `sudo rustctl update-center install` |
| Install without internet access | `update-center from FILE.zip` | `sudo rustctl update-center from FILE.zip` |
| Go back to the previous manager | `update-center rollback` | `sudo rustctl update-center rollback` |

Running servers keep running unless a release says it needs a restart, and then you are asked first. Automatic installs and update notifications are off until you turn them on. An update is installed only if it is signed by a key this copy trusts. See [updating the management software](docs/OPERATIONS.md#updating-the-management-software).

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

Keep copies on a separate private disk. A local snapshot shares the server's permissions and storage. Read [operations and recovery](docs/OPERATIONS.md) before altering an existing world and [security guidance](SECURITY.md) before sharing access. Mod frameworks and custom maps have had only limited testing on a real server, in 2.0.0-rc.1 on Windows.

## Documentation

| Guide | What you will learn |
|---|---|
| [Product page](https://wildcatstudio.us/rust-server-installer/) | Downloads, screenshots and what is tested |
| [Online Administrator Handbook](https://wildcatstudio.us/rust-server-installer/handbook/) | The whole journey with pictures, searchable |
| [Windows](windows/README.md) / [Ubuntu](ubuntu/README.md) | Installing and managing on each platform |
| [Quick start](docs/QUICK_START.md) | A first private server |
| [Operations](docs/OPERATIONS.md) | Backups, updates, restores and networking |
| [Platforms and limitations](docs/PLATFORMS.md) | What is tested, what is not |
| [Frameworks and custom maps](docs/EXTENSIONS.md) | Oxide/uMod, Carbon and `.map` files |
| [Offline handbook](Rust_Server_Administrator_Handbook.html) | The copy in each download; also as [one file](https://wildcatstudio.us/rust-server-installer/handbook/Rust_Server_Administrator_Handbook_2.0.0-rc.1.htm) (2.0.0-rc.1) |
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

Read the [contribution guide](CONTRIBUTING.md), [license](LICENSE) and [third-party notices](THIRD_PARTY.md). No Steam, Rust or mod binaries are included.

This is an independent community utility and is not affiliated with or endorsed by Facepunch Studios or Valve.

## Acknowledgments and Support

WildCat Studio develops and maintains this project. If you find it useful or build upon our work, I would appreciate acknowledgment of WildCat Studio as the original project creator.

If you would like to support continued development, voluntary donations are always appreciated but never required. The installer never processes payments or tracks whether you donate.

Support: <https://wildcatstudio.us/support/>

These requests are voluntary and do not impose additional conditions on the applicable software licenses. All existing copyright notices and third-party licensing obligations remain applicable.
