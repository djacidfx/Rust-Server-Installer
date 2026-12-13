# WildCat Studio · Ubuntu setup

Free development preview for one vanilla Rust server. Use an isolated Ubuntu 24.04 LTS x86-64 machine with systemd, sudo, Python 3 and a working internet connection. Allow 20 GiB free under /opt for setup, plus space for copies. A small world was exercised with 14 GiB of VM RAM. Player load and larger maps need their own capacity test.

## First launch

1. Extract the complete package. Open its folder in Files, right-click inside and choose **Open in Terminal**. On a remote machine, change into the extracted folder using your SSH session.
2. Run `sudo bash ubuntu-install.sh`. Type your Linux password if asked. Nothing showing while typing a password is normal. Root access installs packages, a locked service account and systemd units. The server runs as **rustserver**.
3. Press Enter for Install, then Enter for Quick Start. Give the server a name. Leave owner blank unless you have the correct personal Steam64 ID. An owner has full control.
4. Quick Start binds the game to this computer. For a separate gaming PC choose Advanced and select 0.0.0.0 only on a protected network. Steam query can listen on all interfaces even in local mode. Keep inbound rules closed until needed. RCON remote administration is unavailable. Rust+ is disabled.
5. Read the preview and type INSTALL to proceed. The installer checks connectivity, enables i386 and adds Ubuntu multiverse if missing. Read the Steam license and decide whether to agree. SteamCMD uses anonymous login to download app 258550. This can take several minutes.
6. Select initial startup if desired. The first world takes time. Startup checks Rust's own completion message plus both UDP listeners. Confirm a real join separately. Press F1 in the game on the same PC and enter `client.connect 127.0.0.1:28015`. For network play use the server's LAN address and chosen game port.
7. Automatic backups before launch and startup at boot are optional. UFW rules are offered only with network play and an active firewall. They allow inbound game and query UDP from any source. Decline on untrusted networks. The final voluntary support screen defaults to skip and prints a link on headless systems.

## Operate the server

Run `sudo rustctl` to open the menu. Enter returns to the shell. Reopening setup on an installed server opens management. The controller serves one installation in /opt/rustserver. Extra instances and importing other folders are unavailable.

| Task | Command and behavior |
|---|---|
| Inspect | `sudo rustctl status` shows process and resource information. `sudo rustctl logs` follows filtered output. Ctrl+C returns. |
| Lifecycle | `sudo rustctl start`, `sudo rustctl stop`, `sudo rustctl restart`. Have players disconnect first. Stop waits up to 150 seconds for a **new** automatic save before sending SIGINT. If it times out, the manager leaves Rust running. Direct systemctl shutdown lacks this save check. |
| Preferences | Stop first. `sudo rustctl edit` changes the name, description, limit or game address after confirmation. Old settings stay under /etc/rust-dedicated. Identity and terrain stay fixed. |
| Permissions | Stop first. Use `sudo rustctl admins`, `sudo rustctl admin moderatorid YOUR_STEAM64_ID` or `sudo rustctl remove YOUR_STEAM64_ID`. Substitute ownerid for full control. Removing a role requires confirmation and backup. |
| Timing | `sudo rustctl startup` controls boot launch. `sudo rustctl schedule` enables or disables daily 04:00 local snapshots. Running servers are skipped. Inspect `sudo journalctl -u rust-offline-backup.service`. Use `sudo rustctl wipes` for separately approved recurring resets. Updates remain manual. |
| Backup | Stop first. Run `sudo rustctl backup`, `sudo rustctl snapshots` and `sudo rustctl verify ID`. Substitute the printed timestamp and suffix. |
| Updates | Stop first. `sudo rustctl check` compares Steam build IDs. `sudo rustctl update` stages a fresh validated copy for repair or updating. Review the full path, then type the displayed confirmation. Start and verify before allowing players back. |
| Rollback | Stop first. `sudo rustctl rollback` verifies the previous local installation and backs up current data. This returns saves to the earlier state too. Steam does not provide arbitrary historical versions here. |
| Restore | Stop first. `sudo rustctl restore ID` verifies the backup, takes a safety snapshot, asks for confirmation and atomically swaps the identity folder. This replaces all saves, admin roles and configuration **within that identity**. |
| Wipe | Stop first. `sudo rustctl wipe map` resets entities for the configured procedural map, keeping the same terrain. Use blueprints for learned items or both for both categories. Inspect exact files before typing the phrase. Other player databases are retained. |

## Recovery

- Download interrupted? Check /opt/rustserver/install.log privately. If the manager and service were installed but there is no identity yet, use `sudo rustctl download`, then start and finish. Never point a new install at partial files. If apt failed before registration, resolve package or license errors first.
- Server offline? Check logs for Steam initialization, disk space, busy UDP ports and memory. A Unity TLS certificate error was observed during item definition checks. Do not disable verification. Confirm system time and trusted certificates. Startup and Steam connection alone cannot confirm client access.
- Preserve the entire /opt/rustserver folder and /etc/rust-dedicated in private, separately verified storage. Identity snapshots exclude global settings and binaries. Copies contain private data. No automatic pruning occurs. Previous versions, .retained-* and .restore-* folders consume space. After interruption stop, verify backups and keep all versions until recovery is confirmed.
- To retire, disable the backup timer and boot startup using the menu, then stop. Preserve all files. Remove only firewall rules you previously authorized.

## Qualification

Run `python3 -B -m unittest discover -s tests -v` and `shellcheck ubuntu-install.sh tests/vm/*.sh` in a source checkout. The [disposable VM test](../tests/vm/README.md) simulates game processes. Separately test a clean real install with Steam consent, stable and staging, LAN join, admin access, save/restart, update and recovery on disposable data. Rust build 27241826 ignored the private server.cfg RCON password at startup. No secret is passed as a process argument. Treat remote administration as disabled.

[WildCat Studio](https://wildcatstudio.us/) · [Voluntary support](https://wildcatstudio.us/support/)

## Commands and maintenance

Use /etc/rust-dedicated/commands/StartServer.sh to launch, or OpenServerManager.sh for the menu. StopServer, RestartServer, UpdateServer, WipeServer, BackupServer, RestoreServer and ConfigureServer also have .sh wrappers. Each invokes the same installed manager through sudo. Use `sudo rustctl launchers` to recreate missing commands. Open Administrator Handbook requires the complete package.

Wipes are off by default. In **wipes**, choose new, then weekly, biweekly, monthly or a day interval. The first date sets the weekday or day of month. Enter a time, zone and scope. Review the next occurrence and approve the exact recurring action. A single systemd timer checks each minute. Missing dates, missed minutes and repeated times never trigger catch-up. Warn players yourself. The job records its attempt before stopping, requires a fresh save for a running game, verifies a backup before reset and optionally restarts a previously running game. A failure may leave the game stopped. Check history, status and snapshots before intervening. Pause before offline maintenance, resume to reapprove, or disable to remove the plan. Disable the wipe timer through this menu before retirement.
