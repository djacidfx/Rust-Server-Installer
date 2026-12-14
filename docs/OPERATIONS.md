# Networking, administration and recovery

## Who can reach the server?

A **local** connection stays on the same machine. The loopback address 127.0.0.1 always means the device you are using. In a VM it means the guest, not the host. A **LAN** connection comes from another computer on the same network. A **public** connection enters from the internet. A running process or a bound socket cannot prove a client can join.

| Default | Purpose | Guidance |
|---|---|---|
| UDP 28015 | Game traffic | Clients connect here. |
| UDP 28017 | Server listing queries | May bind to all interfaces even with a loopback game address. Restrict inbound traffic. |
| TCP 28016 | Reserved remote administration | Keep closed. The installer does not provide RCON. |

UDP and TCP are different transport protocols. Selecting TCP for a UDP game rule will not work. Rust+ companion access is disabled by default. Never turn off the firewall or put the machine in a router's exposed-host mode.

1. Check game startup in Status and Logs. Try a client on the host when available.
2. For private LAN testing, select network play, bind to 0.0.0.0 and restrict the firewall to the trusted subnet. This address listens on all interfaces. It is not the address players should type. Find the LAN address with ipconfig on Windows or hostname -I on Ubuntu. Try `client.connect 192.168.1.10:28015` using the server's actual address.
3. Public hosting has not been tested with this installer. A router using network address translation (NAT) normally needs manually configured game and query UDP forwarding to a fixed LAN address. Never forward administration. Your internet provider may share a public IP between customers using carrier-grade NAT. Ask the provider about inbound availability if LAN works but public access fails.
4. A dynamic public address can change. Only a test from a different network confirms external connectivity. Testing your router's public address from inside the same LAN can fail even when forwarding works.

## Roles and routine care

Use your account's own Steam64 number from Steam account details. Owners have full power. Give helpers moderator access only if necessary. Stop, list authorized roles, add or remove the exact ID and check the resulting list before starting again. Keep untrusted users away from the service account. There is no RCON password to rotate, because RCON is not offered. Never paste a secret into launch options. If a previous installation leaked credentials, disable remote access and retire them.

Before maintenance, disconnect players and use the manager's stop procedure. The Ubuntu manager waits for a new save record. In 2.0.0-rc.1 a reboot, shutdown or `systemctl stop` on Ubuntu does not save the world, so run `sudo rustctl stop` first (2.0.0, not yet released, asks a running game to save in all of these cases; a shutdown or `systemctl stop` can still end it without a save if none is confirmed within 150 seconds). Windows requires server.save and quit in the game console. If save completion is uncertain, do not continue. A scheduled offline backup never kicks players or stops the game.

- **Backup** takes a private copy of one identity. Verify the timestamp you intend to use. Also copy the complete installation, global settings and verified snapshots to a separate private device. Restore a copy in isolation to prove recovery. A hash verifies consistency, not who created a backup.
- **Update** downloads and validates a replacement server. On Windows it reinstalls the framework you chose and carries its plugin folder; in 2.0.0-rc.1 Ubuntu installs vanilla. Read the [known issues](PLATFORMS.md#known-issues-in-200-rc1) before changing framework. Keep room for the previous version, safety snapshot and new server. Check compatibility before changing builds. A Rust protocol change may make existing saves unusable. Cancel if world preservation is uncertain.
- **Rollback** returns the local prior game folder and its earlier saves. Preserve any later work separately. It cannot fetch every historical release.
- **Restore** returns one identity including its admin list. Recheck permissions before launch. It does not recreate the operating system or global preferences.
- **Wipe** deliberately resets matching saves or learned blueprints, or both. Terrain settings and unrelated player files remain. Check the printed identity, filenames and backup before proceeding. Cancel by declining the exact phrase. No full reset is offered.

## When something goes wrong

| Symptom | First steps |
|---|---|
| Download stopped | Check disk space, DNS, internet and system time. Read install.log privately. Keep partial files separate from working installations. |
| Package checksum or signature rejected | Stop. Obtain a reviewed package or report the version change. Never turn verification off. |
| Server exits or starts slowly | Check memory, logs, duplicate processes, ports and Steam runtime files. Use the managed launcher. Wait for world initialization. |
| Another operation is active | Allow the running job to finish. Do not remove lock files or start Rust manually. |
| Backup failed | Keep originals. Check disk space, permissions and unexpected links. Never restore a partial folder. |
| Power loss during maintenance | Leave the service stopped. Preserve all current, staged and previous folders. Follow the platform recovery steps. Verify a private copy before moving folders. In 2.0.0, not yet released, the manager guides some of these recoveries. |
| Client cannot join | Match the client branch to the server, verify the game address and UDP port, then follow the local and LAN checks above. |

For upstream behavior see the [Facepunch server guide](https://wiki.facepunch.com/rust/Creating-a-server) and [Rust+ settings](https://wiki.facepunch.com/rust/Rust-Companion-Server).
