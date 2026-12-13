# Your first Rust server — beginner walkthrough

[Home](Home) · [Windows](Windows-Installation) · [Ubuntu](Ubuntu-Installation) · [Modded setup](Modded-Server-Setup)

**Goal:** Go from an empty machine to a running Rust server that you can join, administer, and back up. This chapter works for people who have never hosted a game server before. The original Windows installer is the currently published implementation; the new Windows/Ubuntu wizard is under development.

## 0. Decide where the server will run

**Same PC as the game:** simplest test; resources are shared. **Spare PC on your LAN:** better isolation, router configuration required for internet players. **VPS/dedicated host:** always-on but requires remote-access and provider firewall knowledge. **Managed game host:** provider handles much of the OS; may not allow this installer.

[Facepunch's official requirements](https://wiki.facepunch.com/rust/Creating-a-server) currently state **12 GB free RAM and 15 GB free disk**, with SSD/NVMe strongly preferred. Large maps, plugins, logs, and backups need additional capacity. Do not confuse free RAM with total installed RAM.

## 1. Prepare

1. Update Windows or Ubuntu, check disk space, and create a new empty installation folder.
2. Write down a short server identity, player-facing hostname, map seed/size, and intended player count.
3. Choose game UDP port **28015** and query UDP port **28017** as an *example*; keep them distinct and free. Query defaults may depend on RCON settings; set it explicitly.
4. Choose **vanilla** for the first smoke test, or follow [modded server setup](Modded-Server-Setup) for Oxide/uMod or Carbon.
5. Decide whether this is LAN-only or public. A public server may need router forwarding and cloud firewall changes.
6. Prepare a backup location outside the game directory.

## 2. Install

**Windows (current published):** Download and inspect [Setup.bat](https://github.com/djacidfx/Rust-Server-Installer/blob/main/Setup.bat), run it in Command Prompt, select SteamCMD and an empty Rust directory, main branch, framework, map, hostname, identity, ports, and admin ID. See [Windows installation](Windows-Installation). The current script is **not** a fully tested prerequisite installer.

**Ubuntu (development):** Use the published Ubuntu installer only after a qualified release exists. Until then, use the official [SteamCMD Linux procedure](https://wiki.facepunch.com/rust/Creating-a-server) with a dedicated non-root account. Do not assume an unreleased wizard's command names. See [Ubuntu installation](Ubuntu-Installation).

SteamCMD installs Rust Dedicated Server using app **258550**, anonymously. You need a Rust-owning Steam account to join as a player, not to download the dedicated server.

## 3. First start and success check

1. Inspect generated configuration and launch scripts. Never leave a sample RCON password.
2. Start the server and allow several minutes for initial world generation.
3. Look for a successful startup message, confirm a world save exists, and inspect logs for fatal errors.
4. On the **same computer** launch Rust, press **F1**, and enter `client.connect localhost:28015` (replace port if changed).
5. On a second LAN computer, use the server's LAN IP. Test external connectivity separately.
6. If a client cannot connect, follow [network troubleshooting](Networking-and-Connections) before buying more hardware.

## 4. Become the owner

From the trusted server console or protected RCON:

```text
ownerid 7656119XXXXXXXXXX "YourName"
writecfg
```

Use your **real 17-digit SteamID64**, reconnect, and verify permissions. See [console commands](Server-Console-Reference) and [RCON](RCON-and-Remote-Administration).

## 5. Save, back up, and test restore

Gracefully save and stop the server; copy the entire identity directory plus framework configuration/data if modded. Store it separately and restore a copy into a disposable installation. See [backups](Backups-and-Recovery). A backup that nobody has restored is a theory.

## 6. Make it public — optional

Give the host a stable LAN IP or DHCP reservation. Forward the **game and query UDP ports** to that host; restrict RCON TCP to trusted administrators only. Test from outside the LAN. If the ISP uses CGNAT, ordinary router forwarding may not work. See [networking](Networking-and-Connections).

## 7. Add plugins only after baseline works

For a modded server, confirm the framework loaded, install one compatible plugin, inspect its logs, configure permissions, and test with a non-admin account. Then add plugins gradually. [Full modded tutorial](Modded-Server-Setup).

## 8. Before inviting players

- [ ] Game client connects.
- [ ] Server identity and map match your plan.
- [ ] Owner account works and RCON is restricted/disabled.
- [ ] Backup and test restore succeeded.
- [ ] Ports and public/private listing match your intention.
- [ ] Rules, wipe schedule, and contact information are published.
- [ ] You know how to stop, update, and recover the server.

**Next:** [daily operations](Daily-Operations-Checklist). Welcome to server administration. The players will immediately ask for more plugins.
