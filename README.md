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

Rust dedicated-server requirements depend on world size, entity count, player count, plugins, and operating system. Plan for sufficient memory, free disk space, CPU performance, and stable networking; **8 GB of RAM is a practical starting budget for a small server, not a guaranteed minimum or a sizing recommendation for large servers**.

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
