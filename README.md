# Rust Server Installer

**[Open the offline Administrator Handbook](Rust_Server_Administrator_Handbook.html)** · [Administrator Wiki](https://github.com/djacidfx/Rust-Server-Installer/wiki) · Save the HTML file and open it in a browser.

**[WildCat Studio](https://wildcatstudio.us/)** · [Quick start](docs/QUICK_START.md) · [Troubleshooting](docs/OPERATIONS.md) · [Issues](https://github.com/djacidfx/Rust-Server-Installer/issues) · [Support WildCat Studio](https://wildcatstudio.us/support/)

> [!IMPORTANT]
> **Active development — not yet release-ready.** The Windows and Ubuntu installers, automated server management, backups, wipe scheduling, and documentation are being actively developed and qualified. Features under development may be incomplete or change. Do not rely on development branches for production servers; use a verified backup and review the latest release notes before installing or upgrading.

[![License GPL v3](https://img.shields.io/badge/license-GPL_v3-blue)](LICENSE)
[![Development preview](https://img.shields.io/badge/status-development_preview-orange)](RELEASE_NOTES.md)
[![Windows](https://img.shields.io/badge/Windows-under_test-0078D4)](windows/README.md)
[![Ubuntu](https://img.shields.io/badge/Ubuntu-under_test-E95420)](ubuntu/README.md)

## 📚 Administrator Wiki

**New to hosting a Rust server?** Start with the [complete Administrator Wiki](https://github.com/djacidfx/Rust-Server-Installer/wiki) for guided Windows and Ubuntu documentation, server configuration, networking, administrator permissions, backups, wipes, maintenance, and troubleshooting. The Wiki includes a navigation sidebar and footer, with clear labels for functionality that is still under active development.

> **A quick warning from your future self:** Read the [backup and recovery guide](https://github.com/djacidfx/Rust-Server-Installer/wiki/Backups-and-Recovery) before touching the [wipe guide](https://github.com/djacidfx/Rust-Server-Installer/wiki/Wipes-and-Scheduling). Your players will appreciate not losing three weeks of progress because someone clicked the exciting button.


Set up a dedicated server for the multiplayer survival game Rust. The guided installer downloads the server through SteamCMD, helps you choose a world and gives you a menu for day-to-day administration.

**Free to use. Development preview for isolated testing.** Public hosting and recovery of valuable worlds still require qualification. The [release archive](https://github.com/djacidfx/Rust-Server-Installer/releases) contains an older standalone batch installer. It does not contain this preview. Keep existing servers separate and read the [migration guide](docs/MIGRATION.md).

## Get started

Use a complete preview checkout or verification package containing both platform folders. Extract it before running anything. For the first trial choose Quick Start and leave internet access to the game closed.

| Platform | Requirements for testing | Install | Manage |
|---|---|---|---|
| [Ubuntu](ubuntu/README.md) | 24.04 LTS x86-64, Python 3, sudo, systemd | Open Terminal here and run `sudo bash ubuntu-install.sh` | `sudo rustctl` |
| [Windows](windows/README.md) | Windows 11 x64, local NTFS, ordinary account, 64-bit PowerShell | Double-click the included Setup.bat | OpenServerManager.bat in the server folder |

Ubuntu has real server trial evidence. Windows 11 has partial native coverage. Windows 10 and Windows Server, full Windows setup, player connections and staging remain unqualified. No supported production matrix has been declared.

Allow at least 20 GiB free before installing and additional space for each retained backup, update and rollback. Start with a small world and light player load. A 14 GiB VM was used for Ubuntu testing. Actual memory needs vary. Both platforms require internet access, Steam terms review and a substantial download. The setup uses anonymous Steam access. Do not enter personal Steam passwords.

## What you can do

- Choose a name, description, player limit, terrain seed, map size and network settings. Try local play before sharing.
- Start, inspect, stop and restart the selected server. Windows shutdown requires console participation.
- Review owner and moderator access. Remote console login is unavailable in this preview. Do not expose RCON.
- Make verified offline copies, stage a restore, validate a new server build or return to the previous local version.
- Schedule offline backups and preview the exact files for a world or blueprint reset.

Keep copies on a separate private disk. A local snapshot shares the server's permissions and storage. Read [operations and recovery](docs/OPERATIONS.md) before altering an existing world and [security guidance](SECURITY.md) before sharing access. Ubuntu installs vanilla procedural maps only. Windows mod framework and custom map support is untested on real servers. See [frameworks and custom worlds](docs/EXTENSIONS.md).

## Community

Read the [contribution guide](CONTRIBUTING.md), [license](LICENSE) and [third-party notices](THIRD_PARTY.md). No Steam, Rust or mod binaries are included.

This is an independent community utility and is not affiliated with or endorsed by Facepunch Studios or Valve.

This software is completely free. Donations are voluntary and never change features. Visit [Support WildCat Studio](https://wildcatstudio.us/support/) to choose a contribution method on the website. The installer never processes payments or tracks whether you donate.
