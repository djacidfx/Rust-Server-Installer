# Rust Server Installer

**A guided dedicated-server setup utility for Rust, maintained by WildCat Studio.**

> [!IMPORTANT]
> **Active development — not yet release-ready.** The Windows and Ubuntu installers, automated server management, backups, wipe scheduling, and documentation are being actively developed and qualified. Features under development may be incomplete or change. Do not rely on development branches for production servers; use a verified backup and review the latest release notes before installing or upgrading.


[![Windows](https://img.shields.io/badge/Windows-Batch%20Installer-0078D4?logo=windows&logoColor=white)](Setup.bat)
[![Linux](https://img.shields.io/badge/Linux-Planned-555555?logo=linux&logoColor=white)](#project-roadmap)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![Latest Release](https://img.shields.io/github/v/release/djacidfx/Rust-Server-Installer?display_name=tag)](https://github.com/djacidfx/Rust-Server-Installer/releases)
[![Issues](https://img.shields.io/github/issues/djacidfx/Rust-Server-Installer)](https://github.com/djacidfx/Rust-Server-Installer/issues)
[![Stars](https://img.shields.io/github/stars/djacidfx/Rust-Server-Installer?style=flat)](https://github.com/djacidfx/Rust-Server-Installer/stargazers)

**[📚 Administrator Wiki](https://github.com/djacidfx/Rust-Server-Installer/wiki)** · **[Website](https://wildcatstudio.us/)** · **[Download](https://github.com/djacidfx/Rust-Server-Installer/releases)** · **[Report an issue](https://github.com/djacidfx/Rust-Server-Installer/issues)** · **[Support WildCat Studio](https://buymeacoffee.com/wildcatstudio)**

---

## 🚧 Active development — the server is not finished cooking

> **Development status:** The current published installer is the original Windows batch utility. A next-generation **Windows + Ubuntu** guided installer, reusable management interface, safer start/stop/update/wipe launchers, scheduled backups, optional scheduled wipes, and a complete administrator handbook are **being implemented and tested**. These are not all released features. Check [releases](https://github.com/djacidfx/Rust-Server-Installer/releases) before treating your production server as a test subject.

**The goal:** Download → run the installer → answer plain-English questions → start your Rust server. Later, reopen the same tool to manage settings and maintenance. No ceremonial sacrifice to the command-line gods required.

### At a glance

| Topic | What to know |
| --- | --- |
| Product | Guided installer and management tooling for **Rust Dedicated Server**, Steam app **258550** |
| Publisher | **WildCat Studio** — independent community project |
| Cost | **Free software (GPLv3)**; donations are voluntary, with no paid feature unlocks |
| Available today | Original Windows `Setup.bat` and generated start/update/wipe launchers |
| In active development | Modernized Windows and Ubuntu installers, shared management engine, safe maintenance, scheduling, and documentation |
| Audience | First-time admins, hobby communities, and experienced self-hosters |
| Server types | Vanilla, with optional framework/custom-map paths subject to actual version compatibility |
| Risk level | Updates and wipes can affect world data; **verify backups first** |
| Support | [Issues](https://github.com/djacidfx/Rust-Server-Installer/issues) · [WildCat Studio](https://wildcatstudio.us/) |

### Start here

1. **New to server hosting?** Read the [Administrator Wiki home](wiki/Home.md) and [preparation checklist](wiki/Requirements-and-Preparation.md).
2. **Installing on Windows?** Follow the [current Windows walkthrough](wiki/Windows-Installation.md).
3. **Waiting for Ubuntu?** Read the [Ubuntu development and verification guide](wiki/Ubuntu-Installation.md); don't mistake a development branch for a release.
4. **Opening your server to friends?** Use [networking guidance](wiki/Networking-and-Connections.md) and [security basics](wiki/Security-and-Administrators.md).
5. **Planning maintenance?** Read [backups](wiki/Backups-and-Recovery.md), [wipes](wiki/Wipes-and-Scheduling.md), and [updates](wiki/Updates-and-Maintenance.md) before experimenting on real player data.

### Documentation library

| Guide | You'll learn |
| --- | --- |
| [Wiki home](wiki/Home.md) | Navigation and project status |
| [Requirements](wiki/Requirements-and-Preparation.md) | Hardware, disk, network, and preflight checks |
| [Windows](wiki/Windows-Installation.md) / [Ubuntu](wiki/Ubuntu-Installation.md) | Platform-specific installation and qualification |
| [Configuration](wiki/Server-Configuration.md) | Identity, world, ports, player limits, RCON |
| [Networking](wiki/Networking-and-Connections.md) | Local, LAN, internet, NAT/CGNAT, query ports |
| [Administrators & security](wiki/Security-and-Administrators.md) | SteamID64, permissions, credential hygiene |
| [Backups & recovery](wiki/Backups-and-Recovery.md) | Safe copies, verification, restore testing |
| [Wipes & scheduling](wiki/Wipes-and-Scheduling.md) | Map/blueprint wipes, safe procedures, automation roadmap |
| [Updates & maintenance](wiki/Updates-and-Maintenance.md) | SteamCMD updates, compatibility, rollback |
| [Troubleshooting](wiki/Troubleshooting.md) | Diagnostics and useful bug reports |

> **Reality check:** A server that starts once is a demo. A server that starts again after an update, restores its backups, and survives a scheduled wipe is a product.

### Roadmap priorities

**Now:** First-time Windows/Ubuntu setup; real SteamCMD/Rust qualification; safe credentials and world-save handling; modern standalone management scripts.  
**Next:** Re-runnable management, multiple-server isolation, automatic backup/restore, opt-in wipe schedules, diagnostics, and mod/map workflows.  
**Before release:** End-to-end platform qualification, security review, documentation accuracy, recovery drills, and release packaging.

Follow the [issue tracker](https://github.com/djacidfx/Rust-Server-Installer/issues) for actual progress. **Roadmap ≠ shipped functionality.**

### A note on support

WildCat Studio keeps the installer free. If it saves you time, you can [buy the developer a coffee](https://buymeacoffee.com/wildcatstudio). If it doesn't, [file a useful bug report](https://github.com/djacidfx/Rust-Server-Installer/issues). Both help; only one contains caffeine.

---

## 📖 Standalone Rust Server Administrator Handbook

The [GitHub Wiki](https://github.com/djacidfx/Rust-Server-Installer/wiki) is intended to work as a **complete Rust administration reference even without this installer**: first-time hosting, vanilla/modded setup, Oxide/uMod and Carbon, free/paid plugins, ports and DNS, RCON, Rust+, maps, browser tags, backups, wipe timers, automation, performance, migration, community management, and incident recovery. Start with the [first-server walkthrough](https://github.com/djacidfx/Rust-Server-Installer/wiki/First-Server-Walkthrough) or browse the Wiki sidebar.

Installer-specific commands are clearly marked; **unreleased automation is not represented as working functionality**.

## 🏁 First-time server administrator?

Start with the [complete first-server walkthrough](https://github.com/djacidfx/Rust-Server-Installer/wiki/First-Server-Walkthrough). The handbook also covers [Community vs Modded rules](https://github.com/djacidfx/Rust-Server-Installer/wiki/Community-vs-Modded-Servers), [secure RCON](https://github.com/djacidfx/Rust-Server-Installer/wiki/RCON-and-Remote-Administration), [custom maps](https://github.com/djacidfx/Rust-Server-Installer/wiki/Custom-Maps-and-Monuments), [console commands](https://github.com/djacidfx/Rust-Server-Installer/wiki/Server-Console-Reference), and [performance monitoring](https://github.com/djacidfx/Rust-Server-Installer/wiki/Performance-and-Monitoring).

**Official baseline:** Facepunch currently specifies **12 GB free RAM and 15 GB free disk**, with SSD/NVMe preferred. Modded servers and larger maps need more capacity. [Source](https://wiki.facepunch.com/rust/Creating-a-server).

## 🧩 Modded Rust servers: plugins, frameworks, and guides

Want to run a modded server? The [modded server setup guide](https://github.com/djacidfx/Rust-Server-Installer/wiki/Modded-Server-Setup) covers choosing Oxide/uMod or Carbon during installation, checking framework compatibility, and verifying the first plugin. Browse [free and paid plugin sources](https://github.com/djacidfx/Rust-Server-Installer/wiki/Plugin-Marketplaces), follow the [plugin installation walkthrough](https://github.com/djacidfx/Rust-Server-Installer/wiki/Installing-and-Configuring-Plugins), and learn [permissions and commands](https://github.com/djacidfx/Rust-Server-Installer/wiki/Plugin-Permissions-and-Commands).

**Important:** Framework compatibility and installer automation are version-dependent. The original Windows installer has framework selection; the modern Windows/Ubuntu wizard remains under development. A paid plugin is not an immunity charm against Rust updates.

## 📚 Administrator Wiki

**New to hosting a Rust server?** Start with the [complete Administrator Wiki](https://github.com/djacidfx/Rust-Server-Installer/wiki) for guided Windows and Ubuntu documentation, server configuration, networking, administrator permissions, backups, wipes, maintenance, and troubleshooting. The Wiki includes a navigation sidebar and footer, with clear labels for functionality that is still under active development.

> **A quick warning from your future self:** Read the [backup and recovery guide](https://github.com/djacidfx/Rust-Server-Installer/wiki/Backups-and-Recovery) before touching the [wipe guide](https://github.com/djacidfx/Rust-Server-Installer/wiki/Wipes-and-Scheduling). Your players will appreciate not losing three weeks of progress because someone clicked the exciting button.

## Overview

Rust Server Installer helps you set up and configure a dedicated server for **Rust**, the multiplayer survival game from Facepunch Studios. The existing Windows batch installer guides you through downloading SteamCMD, installing Rust Dedicated Server, selecting server options, and generating management scripts.

**Current availability:** The repository currently ships a Windows batch installer (`Setup.bat`). A beginner-oriented Linux installer and further automation are planned, but are **not included in the current release**.

> **Before you begin:** Review the script before running it. The existing installer downloads and executes third-party components, writes server configuration files, and can generate destructive wipe scripts. Run it only on a machine you control, and back up any existing server data.

## Features in the current Windows script

- Guided SteamCMD installation and Rust Dedicated Server download (Steam app ID `258550`).
- Main or staging server branch selection.
- Vanilla, Oxide/uMod, or Carbon installation options, subject to branch compatibility.
- Procedural or custom-map configuration, with optional RustEdit extension download.
- Prompts for ports, server identity, map settings, player limits, hostname, description, and RCON settings.
- Optional owner SteamID configuration.
- Generates `StartServer.bat`, `UpdateServer.bat`, and `WipeServer.bat`.

**Important:** These are capabilities present in the source script, not a guarantee that every download endpoint, mod framework, or configuration path works with the latest Rust release. Test on a non-production server first.

## Quick start — Windows

1. Download the current [`Setup.bat`](Setup.bat) or obtain the published [release asset](https://github.com/djacidfx/Rust-Server-Installer/releases).
2. Read the script and back up any existing Rust server files.
3. On a Windows machine, run `Setup.bat` from Command Prompt with the permissions needed for your chosen installation directory.
4. Follow the prompts to choose SteamCMD and server locations, the Rust branch, optional mod framework, and server configuration.
5. Review the generated files before starting the server. Replace the example RCON password with a **unique, strong password**.
6. Start the server using the generated `StartServer.bat`. Allow time for the first world generation.

The script uses Windows Command Prompt, PowerShell archive extraction, and `curl` downloads. It does **not** currently perform a comprehensive prerequisite check or install every missing Windows dependency.

### Files created by the installer

| File | Purpose |
| --- | --- |
| `StartServer.bat` | Launches the configured Rust server. |
| `UpdateServer.bat` | Updates Rust and, for supported selections, offers mod-framework update steps. |
| `WipeServer.bat` | Removes selected world/player data and can also remove blueprint data. **Back up first.** |
| `server/<identity>/cfg/server.cfg` | Basic server configuration generated by the script. |
| `server/<identity>/cfg/users.cfg` | Optional server-owner entry. |

The default script locations are `C:\SteamCMD` and `C:\RustServer` (or `C:\RustStagingServer` for staging), unless you choose other paths.

## Connect to your server

Once the server has fully started, launch Rust, open the in-game console with **F1**, and connect using your configured game port. For a server on the same computer, the default example is:

```text
client.connect localhost:28015
```

For a server on another computer, replace `localhost` with that computer's reachable IP address or hostname. Internet access may require router port forwarding and firewall rules; the correct protocol and ports depend on your configuration. **Do not expose RCON publicly unless you have secured and restricted access to it.**

## Server administration

To grant ownership using the server console, use your own 17-digit SteamID64:

```text
ownerid 12345678901234567 "Admin Name"
writecfg
```

For a moderator:

```text
moderatorid 12345678901234567 "Moderator Name"
writecfg
```

Replace the example ID with a real SteamID64. Reconnect if necessary for permissions to take effect.

### Security and backup checklist

- Use a long, unique RCON password; never publish it in issues, screenshots, or committed configuration files.
- Keep the operating system, Rust server, and installed frameworks updated.
- Restrict inbound firewall rules to ports and networks you actually need.
- Back up the entire server identity directory before updating, modifying plugins, or wiping a world.
- Treat `WipeServer.bat` as destructive: inspect its deletion commands before use.
- Download plugins and frameworks only from sources you trust.
- Avoid installing over an existing server without a verified backup.

## Requirements and compatibility

Rust dedicated-server requirements depend on world size, entity count, player count, plugins, and operating system. Plan for sufficient memory, free disk space, CPU performance, and stable networking; **Facepunch currently lists 12 GB of free RAM and 15 GB of free disk as requirements; SSD/NVMe is strongly preferred. Larger maps and modded servers need additional headroom**.

The current installer is **Windows-only**. It expects a Windows environment capable of running batch scripts, PowerShell, and `curl`. The SteamCMD and Rust downloads also require an internet connection.

For official server guidance, consult [Facepunch's Rust server documentation](https://wiki.facepunch.com/rust/Creating-a-server) and [Valve's SteamCMD documentation](https://developer.valvesoftware.com/wiki/SteamCMD).

## Project roadmap

Planned improvements include:

- A guided Linux installer, including Ubuntu support.
- First-run prerequisite detection and installation where safe and supported.
- More robust validation of download failures, ports, disk space, and configuration values.
- Safer updates, backups, and explicit confirmations before destructive operations.
- Improved Windows/Linux parity, logging, diagnostics, and recovery guidance.
- Clearer handling of vanilla servers and optional mod frameworks.

Roadmap items are **proposed work**, not features of the current published installer. Follow the [issue tracker](https://github.com/djacidfx/Rust-Server-Installer/issues) for implementation and progress.

## Troubleshooting

**SteamCMD or Rust fails to download:** Check internet access, available disk space, folder permissions, and any error messages. Verify that SteamCMD's download source is reachable.

**Server will not start:** Review the console output and log file, confirm the installation completed, and check for conflicts with another process using the same ports.

**Friends cannot connect:** Confirm the server is running, use the correct public address and game port, and check host firewall and router configuration.

**Plugins fail after an update:** Verify framework compatibility with the installed Rust build and review the relevant framework logs. Restore a known-good backup if needed.

When [opening an issue](https://github.com/djacidfx/Rust-Server-Installer/issues), include your Windows version, the installer step that failed, relevant sanitized logs, and whether you selected vanilla, Oxide, or Carbon. **Remove passwords, tokens, personal IP addresses, and other sensitive details first.**

## License

This repository includes the [GNU General Public License, version 3](LICENSE). Rust, SteamCMD, Oxide/uMod, Carbon, and other third-party software remain subject to their respective owners' terms and licenses.

This is an independent community utility and is **not affiliated with or endorsed by Facepunch Studios or Valve**.

## WildCat Studio

Developed and maintained by **WildCat Studio**.

**Website:** [wildcatstudio.us](https://wildcatstudio.us/)  
**Support development:** [Buy Me a Coffee](https://buymeacoffee.com/wildcatstudio)  
**Source code and contributions:** [GitHub repository](https://github.com/djacidfx/Rust-Server-Installer)

Contributions, reproducible bug reports, and documentation improvements are welcome.
