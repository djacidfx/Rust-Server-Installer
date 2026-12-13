# WildCat Studio Rust Server Installer — Administrator Wiki

> **Active development.** This documentation distinguishes the existing Windows `Setup.bat` from the next-generation Windows/Ubuntu tooling under qualification. A feature described as *planned* is not a promise that it works today. The server does not care about your optimism.

Welcome! This is the operations manual for installing, configuring, securing, updating, backing up, and eventually automating a Rust dedicated server without having to become a part-time archaeologist of forum posts.

## Start here

1. **New administrator?** Follow the complete [first-server walkthrough](First-Server-Walkthrough), then review [requirements and preparation](Requirements-and-Preparation).
2. Follow [Windows installation](Windows-Installation) for the current published batch installer. [Ubuntu installation](Ubuntu-Installation) documents the development track and what to verify before using it.
3. Review [Server configuration](Server-Configuration), then [Networking and connections](Networking-and-Connections).
4. Set up [Security and administrators](Security-and-Administrators) and [Backups and recovery](Backups-and-Recovery) **before** making destructive changes.
5. Read [Wipes and scheduling](Wipes-and-Scheduling) before trusting a schedule with your players' bases.
6. Keep [Updates and maintenance](Updates-and-Maintenance) and [Troubleshooting](Troubleshooting) handy.

## Build your first modded Rust server

**Want plugins? Start here:** [Modded server setup](Modded-Server-Setup) walks through framework selection during Windows installation, Ubuntu considerations, verification, and converting an existing vanilla server. Then use [free and paid plugin marketplaces](Plugin-Marketplaces), [plugin installation and configuration](Installing-and-Configuring-Plugins), [permissions and commands](Plugin-Permissions-and-Commands), and [modded server operations](Modded-Server-Operations).

> Free plugins can be excellent. Paid plugins can be excellent. Neither is a substitute for reading the installation instructions, unfortunately.

## Essential reference chapters

- [Community versus Modded server rules](Community-vs-Modded-Servers): choose the correct category before installing gameplay-changing plugins.
- [Secure RCON](RCON-and-Remote-Administration), [server console commands](Server-Console-Reference), and [networking](Networking-and-Connections).
- [Custom maps](Custom-Maps-and-Monuments), [server files](Server-Files-and-Identity), and [branding](Server-Branding-and-Discovery).
- [Performance](Performance-and-Monitoring), [migration](Server-Migration), [hosting choices](Hosting-Options-and-Costs), and [daily operations](Daily-Operations-Checklist).
- [Community management](Community-Management): moderation, rules, and responsible donations.

## Additional standalone references

- [Rust+ companion](Rust-Plus-and-Companion) — pairing, connectivity, and preserving `companion.id`.
- [DNS and custom domains](DNS-and-Player-Connections) — A/SRV records and connection testing.
- [Browser tags and wipe timer](Server-Tags-and-Wipe-Timer) — accurate listings; **a wipe timer does not delete files**.
- [Automation and services](Server-Automation-and-Services) — systemd, Windows tasks, safe shutdown and scheduling.
- [Logs and incident response](Logs-and-Incident-Response) — diagnosing failures and preserving evidence.
- [Glossary and FAQ](Glossary-and-FAQ) — beginner terminology and common questions.

## What ships today?

The default-branch README documents the original Windows `Setup.bat`, which guides SteamCMD installation, server installation, configuration, and generation of `StartServer.bat`, `UpdateServer.bat`, and `WipeServer.bat`. The new cross-platform manager, unattended maintenance, backup automation, and polished handbook are **in development**; do not assume a feature is released because it has an open PR.

## Common questions

**Can I host from home?** Possibly. You need adequate hardware, bandwidth, inbound connectivity, and router/firewall configuration. CGNAT can prevent ordinary port forwarding.

**Does the installer configure my router?** No. Router access is outside the machine and must not be silently modified.

**Can I wipe automatically?** Scheduled wipes are a development objective. The original Windows launcher supports manual destructive wipe choices; review and back up before running it.

**Is this an official Rust product?** No. This is an independent community utility, not endorsed by Facepunch Studios or Valve.

**What does it cost?** The installer is free software under GPLv3. [Support WildCat Studio](https://buymeacoffee.com/wildcatstudio) is optional; donations do not unlock features.

## Getting help

Check [Troubleshooting](Troubleshooting), then [open an issue](https://github.com/djacidfx/Rust-Server-Installer/issues) with OS version, installer version/commit, selected server branch, sanitized logs, and reproducible steps. **Never post RCON passwords, tokens, Steam credentials, or private addresses.**

---

**WildCat Studio** · [Project README](https://github.com/djacidfx/Rust-Server-Installer#readme) · [Issues](https://github.com/djacidfx/Rust-Server-Installer/issues) · [Support](https://wildcatstudio.us/support/)  
*Your server. Your rules. Your responsibility to keep a backup.*
