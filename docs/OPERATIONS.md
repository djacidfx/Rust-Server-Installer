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

Before maintenance, disconnect players and use the manager's stop procedure. The Ubuntu manager waits for a new save record. On Ubuntu a reboot, shutdown or `systemctl stop` asks a running game to save, but can still end it without a save if none is confirmed within 150 seconds, so run `sudo rustctl stop` first when you can. (2.0.0-rc.1 does not save in these cases at all.) Windows requires server.save and quit in the game console, and a Windows restart or sign-out does not save for you, so play since the last automatic save can be lost. If save completion is uncertain, do not continue. A scheduled offline backup never kicks players or stops the game.

- **Backup** takes a private copy of one identity. Verify the timestamp you intend to use. Also copy the complete installation, global settings and verified snapshots to a separate private device. Restore a copy in isolation to prove recovery. A hash verifies consistency, not who created a backup.
- **Update** downloads and validates a replacement server. On Windows it reinstalls the framework you chose and carries its plugin folder; Ubuntu does the same. (With 2.0.0-rc.1, read its [known issues](PLATFORMS.md#known-issues-in-200-rc1) before changing framework.) Keep room for the previous version, safety snapshot and new server. Check compatibility before changing builds. A Rust protocol change may make existing saves unusable. Cancel if world preservation is uncertain.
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
| Power loss during maintenance | Leave the service stopped. Preserve all current, staged and previous folders. Follow the platform recovery steps. Verify a private copy before moving folders. The manager guides some of these recoveries. |
| Client cannot join | Match the client branch to the server, verify the game address and UDP port, then follow the local and LAN checks above. |

For upstream behavior see the [Facepunch server guide](https://wiki.facepunch.com/rust/Creating-a-server) and [Rust+ settings](https://wiki.facepunch.com/rust/Rust-Companion-Server).

## Updating the management software

The Update Center replaces the installer's own management scripts. It does not update the Rust game, SteamCMD, Oxide, Carbon or plugins, and it does not touch worlds, backups or schedules. Settings stay as they are unless a release needs to convert them to a newer format; a copy is kept, and rolling back such a release can discard settings you changed since, so it asks you first.

Open it with `update-center` in the Windows manager, or `sudo rustctl update-center` on Ubuntu.

**Until the first signed index is published.** `check` reads a signed index from the addresses in your copy's `update-trust.json`, the first and then, if that one fails, the second. If no signed index has been published at either address yet, no update can be found. On Ubuntu the manager says "No usable update index could be downloaded. Nothing was changed." and lists both addresses with the error each gave. On Windows it lists both addresses and their errors. Nothing is changed and your server is not at fault. You can still install from a downloaded archive with `from FILE.zip`. Once a signed index is published at either address, this no longer applies. I have not verified the Update Center against the real signed feed, and I tried it with disposable signing keys and a test feed.

| Command | What it does |
|---|---|
| `check`, `status` | Look for a newer version on your channel; show what is installed |
| `notes [VERSION]` | Read the release notes and compatibility information |
| `install [VERSION]` | Download, verify and install; without a version, the newest on your channel |
| `from FILE.zip` | Install from a downloaded archive, with `update-index.json` and `update-index.json.sig` beside it |
| `channel [NAME]` | `stable`, `recommended` (the default), `beta` or `alpha`. It never changes by itself |
| `schedule [HH:MM\|off]`, `auto [on\|off]` | Opt-in unattended installs. They never stop a server and they wait if a wipe is near |
| `schedule-restart VERSION HH:MM\|off` | Approve one release that needs a restart for one maintenance time. Servers are stopped with a save check |
| `notifications [on\|off]` | Opt-in notices through the webhook you already set up |
| `rollback` | Put the previous manager back. World data is never rolled back with it, and that version is not reinstalled automatically |
| `history`, `diagnose` | What was done, and what to include in a bug report |

### Coming from 2.0.0-rc.1 or rc.2

Those versions have no Update Center, so the first step up is one manual upgrade. You keep your server: do not uninstall or reinstall anything. It replaces the management scripts and leaves settings, worlds, player data, plugins, backups and schedules where they are.

On Windows:

1. Pick a quiet time. Open your server's manager and choose `stop`. This one upgrade needs the server stopped.
2. Choose `backup`, then `verify`.
3. Download the new Windows package from the releases page, check its SHA-256, and extract it to a new folder. Do not extract it over your server.
4. Double-click `Start-Installer.bat` in the new folder. Choose `2` (Manage a server) and type your server's folder name (`WildCatRustServer` unless you picked another). In the menu type `a` to show every option, choose `upgrade`, and type the confirmation it shows. Close other manager windows if it asks.
5. Open the manager again, check that `about` shows the new version and that `update-center` is in the menu, then `start`.

If you have more than one server, repeat steps 1 to 5 for each. The previous scripts are kept in a `management-previous-` folder inside the server folder.

On Ubuntu:

1. Pick a quiet time, then run `sudo rustctl stop` and `sudo rustctl backup`. This one upgrade needs the servers stopped; if you added servers, stop each of them.
2. Download the new Ubuntu package from the releases page, check its SHA-256, and extract it to a new folder.
3. In that folder run `sudo bash ubuntu-install.sh --upgrade` and type `UPGRADE`.
4. Check with `sudo rustctl about` and `sudo rustctl update-center status`, then `sudo rustctl start`.

One upgrade covers every server on the machine. The previous manager is kept as `/etc/rust-dedicated/rustctl-previous-*` and changed service files in `/etc/rust-dedicated/units-previous-*`.

If the upgrade stops with a message, read it and keep the folders it names; do not delete anything to get past it. An older package is refused when the installed manager is newer.

### When an update does not go to plan

| Message or symptom | What to do |
|---|---|
| "No usable update index could be downloaded" (Ubuntu), or the addresses and an error for each (Windows) | No signed index is reachable at either address in `update-trust.json`, or the internet is unavailable. Nothing was changed. Check the connection and try again later, or use `from FILE.zip` |
| A message that there is no update signing key | Nothing is wrong with your server. This copy cannot verify releases yet; use the manual upgrade from a package you downloaded and checked |
| The signature or checksum does not match | Stop. Do not extract or run the file. Download again from the releases page; if it repeats, report it |
| Not enough disk space | Free space and run `install` again. Nothing was changed |
| Another update is running | Wait for it to finish, then check `status` |
| The computer lost power or the window was closed mid-update | Run `update-center status`. An update that did not finish is undone before anything else happens |
| The new manager misbehaves | `update-center rollback` |
| Updated, but a server is stopped | Only possible after a release that needed a restart. Read the message, run `doctor`, then `start` |

## If the server reports a certificate error

First check where the message appeared.

- **Installer, SteamCMD or Update Center** — Stop if a download fails certificate verification. Do not run the downloaded file. Do not post the original error publicly, and retry only after resolving the cause.
- **Rust game log after launch** — `Curl error 60` with `UnityTls error code: 7` means the game rejected a certificate. The server may still start, answer local queries and save. Those checks cannot tell you whether the affected online feature works. A separate `Curl error 7` means a connection failed.

### Check the connection safely

1. Record the time, game build, operation and whether the message repeats. Check the date, time zone and synchronization on the server and its host. On Windows open **Settings → Time & language → Date & time**. On Ubuntu run `timedatectl status`.
2. Check for operating system updates to trusted certificates. If your network filters DNS or inspects HTTPS, ask its administrator to compare the error time with the filtering logs.
3. In my Windows and Ubuntu tests, a network filter returned a block-page certificate for two Unity services. The game messages did not identify an address, so I cannot attribute every warning to that filter. The error alone cannot identify a host on your network. Never disable verification, install an unknown certificate or bypass the network policy.
4. Repeat the affected operation on a clean, supported system on an approved network. Confirm the feature works before relying on it. If you need help, share only the sanitized error, time and affected hostname if known. Keep raw logs, console passwords and URLs containing credentials private.
