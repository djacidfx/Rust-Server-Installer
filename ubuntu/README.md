# WildCat Studio · Ubuntu setup

Free development preview for vanilla Rust servers. Use an isolated Ubuntu 24.04 LTS x86-64 machine with systemd, sudo, Python 3 and a working internet connection. Allow 20 GiB free under /opt for setup, plus space for copies. A small world was exercised with 14 GiB of VM RAM. Player load and larger maps need their own capacity test.

**Menu and screens.** `sudo rustctl` shows a grouped menu and a short status summary read from the server. Type `?` before a number for help on that item. Use `sudo WILDCAT_PLAIN=1 rustctl` to remove the artwork, rules and colors, or `sudo NO_COLOR=1 rustctl` to remove only the colors. Service logs never contain color codes.

## First launch

1. Extract the complete package. Open its folder in Files, right-click inside and choose **Open in Terminal**. On a remote machine, change into the extracted folder using your SSH session.
2. Run `sudo bash ubuntu-install.sh`. Type your Linux password if asked. Nothing showing while typing a password is normal. Root access installs packages, a locked service account and systemd units. The server runs as **rustserver**.
3. Press Enter for Install, then Enter for Quick Start. Give the server a name. Leave owner blank unless you have the correct personal Steam64 ID. An owner has full control.
4. Quick Start binds the game to this computer. For a separate gaming PC choose Advanced and select 0.0.0.0 only on a protected network. Steam query can listen on all interfaces even in local mode. Keep inbound rules closed until needed. RCON remote administration is unavailable. Rust+ is disabled.
5. Read the preview and type INSTALL to proceed. The installer checks connectivity, enables i386 and adds Ubuntu multiverse if missing. Read the Steam license and decide whether to agree. SteamCMD uses anonymous login to download app 258550. This can take several minutes.
6. Select initial startup if desired. The first world takes time. Startup checks Rust's own completion message plus both UDP listeners. Confirm a real join separately. Press F1 in the game on the same PC and enter `client.connect 127.0.0.1:28015`. For network play use the server's LAN address and chosen game port.
7. Automatic backups before launch and startup at boot are optional. UFW rules are offered only with network play and an active firewall. They allow inbound game and query UDP from any source. Decline on untrusted networks. The final voluntary support screen defaults to skip and prints a link on headless systems.

## Operate the server

Run `sudo rustctl` to open the menu. Enter returns to the shell. Reopening setup on an installed server opens management. The first server lives in /opt/rustserver. See **Several servers on one host** to add more. Adopting folders that this installer did not create is unavailable.

| Task | Command and behavior |
|---|---|
| Inspect | `sudo rustctl status` shows process and resource information. `sudo rustctl logs` follows filtered output. Ctrl+C returns. |
| Lifecycle | `sudo rustctl start`, `sudo rustctl stop`, `sudo rustctl restart`. Have players disconnect first. Stop waits up to 150 seconds for a **new** automatic save before sending SIGINT. If it times out, the manager leaves Rust running. Direct systemctl shutdown lacks this save check. |
| Preferences | Stop first. `sudo rustctl edit` changes the name, description, limit or game address after confirmation. Old settings stay under /etc/rust-dedicated. Identity and terrain stay fixed. |
| Permissions | Stop first. Use `sudo rustctl admins`, `sudo rustctl admin moderatorid YOUR_STEAM64_ID` or `sudo rustctl remove YOUR_STEAM64_ID`. Substitute ownerid for full control. Removing a role requires confirmation and backup. |
| Timing | `sudo rustctl startup` controls boot launch. `sudo rustctl schedule` enables or disables daily 04:00 local snapshots. Running servers are skipped. Inspect `sudo journalctl -u rust-offline-backup.service`. Use `sudo rustctl wipes` for separately approved recurring resets. Updates remain manual. |
| Backup | Stop first. Run `sudo rustctl backup`, `sudo rustctl snapshots` and `sudo rustctl verify ID`. Substitute the printed timestamp and suffix. |
| Updates | Stop first. `sudo rustctl check` compares Steam build IDs. `sudo rustctl update` stages a fresh validated copy for repair or updating. Review the full path, then type the displayed confirmation. Start and verify before allowing players back. |
| Retention | `sudo rustctl retention`. Off by default. See **Snapshot retention**. |
| Copy elsewhere | Stop first. `sudo rustctl export ID /media/you/disk` and `sudo rustctl import /media/you/disk/ID`. See **Export and import**. |
| Rollback | Stop first. `sudo rustctl rollback` verifies the previous local installation and backs up current data. This returns saves to the earlier state too. Steam does not provide arbitrary historical versions here. |
| Restore | Stop first. `sudo rustctl restore ID` verifies the backup, takes a safety snapshot, asks for confirmation and atomically swaps the identity folder. This replaces all saves, admin roles and configuration **within that identity**. |
| Wipe | Stop first. `sudo rustctl wipe map` resets entities for the configured procedural map, keeping the same terrain. Use blueprints for learned items or both for both categories. Inspect exact files before typing the phrase. Other player databases are retained. |

## Snapshot retention

Every snapshot is kept unless you choose otherwise. `sudo rustctl retention` accepts the number of newest verified snapshots to keep, from 3 to 9999, or `off`. Confirm with `KEEP N IDENTITY`.

- Pruning runs only after a new backup has verified, and only for a manual backup, the daily timer or the before-launch backup. Restore, wipe, update, rollback and role removal make safety copies without removing anything.
- Only folders named like a snapshot ID that pass verification are counted or removed. Damaged, incomplete, renamed or unexpected folders are kept and reported, and you decide what to do with them.
- Nothing is pruned after a run that did not end cleanly. Every launch marks the run as unfinished, and only `rustctl stop` or `restart` (including a scheduled wipe's stop) clears it, after a new save is confirmed and the service exits successfully. A crash, automatic restart, host reboot, power loss or plain `systemctl stop` leaves it in place, so before-launch, manual and daily backups keep every snapshot and say why. They still use disk space.
- To resume sooner, check the world and snapshots, stop the server, run `sudo rustctl resume-pruning` and type `RESUME PRUNING IDENTITY`.
- The snapshot just made is never removed. Older safety copies and imported snapshots are ordinary snapshots and age out by the date in their name. Restore an imported snapshot before making further backups.
- Each pruning pass rereads every snapshot, so a large history slows backups and launches.

## Export and import

Stop the server first. `sudo rustctl export ID DIRECTORY` copies one verified snapshot to a new folder named ID inside an existing directory, such as an external disk. `sudo rustctl import FOLDER` brings such a folder back. It does not change live files until you run `restore`. Both ask for a typed confirmation and check the manifest before and after copying. Existing folders are never overwritten. Symbolic links, and destinations inside server or configuration folders, are refused.

**Snapshots contain the RCON password, administrator list and player data.** Exports are owned by root with private permissions. Disks formatted as FAT or exFAT cannot enforce them, and you are warned. Protect or encrypt the disk itself. Nothing is uploaded.

An export holds the identity folder, `manifest.json` and `settings.json`. To rebuild a lost host, install with the same save folder name (use `settings.json` as your reference for the other choices), stop, import, verify and restore. Settings are never applied automatically. A failed copy leaves a `.partial-` folder that may contain private data; delete it once you no longer need it.

## Several servers on one host

Install the first server, then from the complete package run `sudo bash ubuntu-install.sh --instance NAME`. Names use 1-24 lowercase letters, digits or inner hyphens and start with a letter. `default`, `rustserver` and Windows device names such as `con` or `com1` are reserved.

| Item | First server | Instance NAME |
|---|---|---|
| Account | rustserver | rust-NAME |
| Files and backups | /opt/rustserver | /opt/rustserver-instances/NAME |
| Settings, schedules, launchers | /etc/rust-dedicated | /etc/rust-dedicated/instances/NAME |
| Server unit | rust-dedicated.service | rust-dedicated@NAME.service |
| Timer units | rust-offline-backup, rust-wipe | rust-offline-backup@NAME, rust-wipe@NAME |

- Each instance has its own game download. Allow disk space and memory for every server you run at the same time.
- A save folder name or any of the three port numbers used by one instance is refused for every other, even while it is stopped. Setup proposes the instance name and the next free block of ports.
- `sudo rustctl instances` lists name, save folder, path and state. `sudo rustctl` asks which server to manage once there is more than one. Direct commands act on the first server unless you start them with `sudo rustctl --instance NAME`.
- Adding an instance updates the shared rustctl manager from the package and retains the previous copy in /etc/rust-dedicated. Use a package at least as new as the one already installed.
- If an added instance stops during download, run `sudo rustctl --instance NAME download`, then `start` and `finish` the same way. If it stopped before the account existed, review the files it lists before rerunning. There is no automated removal. To retire an instance, disable its schedules and startup, stop it and preserve its folders; its name, save folder and ports stay reserved.

## Recovery

- Download interrupted? Check /opt/rustserver/install.log privately. If the manager and service were installed but there is no identity yet, use `sudo rustctl download`, then start and finish. Never point a new install at partial files. If apt failed before registration, resolve package or license errors first.
- Server offline? Check logs for Steam initialization, disk space, busy UDP ports and memory. A Unity TLS certificate error was observed during item definition checks. Do not disable verification. Confirm system time and trusted certificates. Startup and Steam connection alone cannot confirm client access.
- Preserve the entire /opt/rustserver folder and /etc/rust-dedicated in private, separately verified storage. Identity snapshots exclude binaries. A copy of the non-secret settings file sits beside the identity folder in each snapshot. Copies contain private data. Nothing is pruned unless you enable retention. Previous versions, .retained-*, .restore-* and .wipe-* folders consume space. Every wipe, including a scheduled one, leaves a full identity copy in a .wipe-* folder under the game folder; retention does not remove it. Review and delete old ones yourself after checking the server and a separate backup. Do not delete anything under `previous`: rollback checks that folder and refuses if it changed. After interruption stop, verify backups and keep all versions until recovery is confirmed.
- Rust crashed repeatedly or a stop timed out? The service shows as failed, and backup, restore and update refuse to run. Read `sudo rustctl logs` and check the world first. A stop that timed out can leave the game running: `pgrep -u rustserver RustDedicated` must show nothing. Then run `sudo systemctl reset-failed rust-dedicated`. For an added instance use `sudo rustctl --instance NAME logs`, the account `rust-NAME` and the unit `rust-dedicated@NAME`.
- To retire, disable the backup timer and boot startup using the menu, then stop. Preserve all files. Remove only firewall rules you previously authorized.

## Qualification

Run `python3 -B -m unittest discover -s tests -v` and `shellcheck ubuntu-install.sh tests/vm/*.sh` in a source checkout. The [disposable VM test](../tests/vm/README.md) simulates game processes. Separately test a clean real install with Steam consent, stable and staging, LAN join, admin access, save/restart, update and recovery on disposable data. Rust build 27241826 ignored the private server.cfg RCON password at startup. No secret is passed as a process argument. Treat remote administration as disabled.

[WildCat Studio](https://wildcatstudio.us/) · [Voluntary support](https://wildcatstudio.us/support/)

## Commands and maintenance

Use /etc/rust-dedicated/commands/StartServer.sh to launch, or OpenServerManager.sh for the menu. StopServer, RestartServer, UpdateServer, WipeServer, BackupServer, RestoreServer and ConfigureServer also have .sh wrappers. Each invokes the same installed manager through sudo. Use `sudo rustctl launchers` to recreate missing commands. Open Administrator Handbook requires the complete package.

Wipes are off by default. In **wipes**, choose new, then weekly, biweekly, monthly or a day interval. The first date sets the weekday or day of month. Enter a time, zone and scope. Review the next occurrence and approve the exact recurring action. A single systemd timer checks each minute. Missing dates, missed minutes and repeated times never trigger catch-up. Warn players yourself. The job records its attempt before stopping, requires a fresh save for a running game, verifies a backup before reset and optionally restarts a previously running game. A failure may leave the game stopped. Check history, status and snapshots before intervening. Pause before offline maintenance, resume to reapprove, or disable to remove the plan. Disable the wipe timer through this menu before retirement.
