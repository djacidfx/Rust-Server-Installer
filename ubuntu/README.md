# Try the Ubuntu vanilla installer

Development build for a disposable Ubuntu Server 24.04 LTS x86-64 VM with systemd, Python 3, sudo, internet access and at least 20 GiB free under /opt. Leave additional space for saves and backups. Allow several minutes for downloads and world generation. This build has no live qualification yet. Ignore the old Windows instructions in the root README.

1. Open Terminal in the trusted checkout containing both ubuntu-install.sh and the ubuntu folder.
2. Run `sudo bash ubuntu-install.sh`. Press Enter for Quick Start. Leave the owner blank unless you know the trusted player's Steam64 ID. Owners have full administrative control.
3. Review the summary. Type INSTALL only if the account, service, packages and storage changes are acceptable. Read the Steam license in the package prompt. The installer leaves existing installations alone.
4. The installer checks that Rust owns both UDP sockets and the loopback RCON listener. You can opt into a verified identity snapshot before each future launch. If a backup fails, startup stops. These backups accumulate on disk. Boot startup and firewall changes are optional. For LAN play, press F1 in Rust and enter `client.connect 192.168.1.10:28015` with the VM's actual LAN address and game port. A listening socket alone does not prove a player can join.
5. For public play allow only the selected game and query UDP ports (defaults 28015 and 28017) through the firewall and router. Keep TCP 28016 local. Never disable the firewall. If LAN works but outside players cannot join, check your router's public address with your ISP. Shared carrier NAT can prevent inbound connections. See the [Facepunch server guide](https://wiki.facepunch.com/rust/Creating-a-server).

## Daily commands

Run `sudo rustctl status`, `sudo rustctl logs` (Ctrl+C to exit), `sudo rustctl stop`, `sudo rustctl start` or `sudo rustctl restart`. Status reports process state. Confirm saves in the game console before stopping. The service sends SIGINT and avoids automatic forced kills on timeout. If stop hangs, inspect the journal and use the game console to save and quit. Never start the binary by hand.

With the service stopped, run `sudo rustctl admin ownerid YOUR_STEAM64_ID` or use moderatorid for limited access. Existing roles are preserved. Use `sudo rustctl backup`, record the snapshot ID, then run `sudo rustctl verify ID`. Snapshots cover the identity directory only. They include private credentials, saves, blueprints and admin records. Keep them private. They share the server account and disk, so they cannot protect against disk loss or a compromised account.

To recover on this same install, stop the service, run `sudo rustctl restore ID`, check the printed destination and type the requested phrase. This verifies the selected snapshot, makes a verified safety copy and stages a second verified copy before changing directories. Old data stays in game/.restore-*/previous. After interruption, leave the server stopped and preserve these directories. The directory switch uses Linux atomic exchange. If interrupted, inspect both the identity and the .restore-*/new or previous directory before resuming. Check disk usage regularly. No automatic pruning.

## Problems and qualification

- Steam failed? Check /opt/rustserver/install.log privately. After resolving network or disk issues, use `sudo rustctl download` only on a partial first download, then `sudo rustctl start` and `sudo rustctl finish`. A configured server refuses downloads. Other partial installations need manual inspection.
- Server offline? Check the journal, available memory, port conflicts and /etc/rust-dedicated/settings.json. Keep game/server/IDENTITY/cfg/server.cfg private and unchanged. Local RCON initialization from this file needs a live test. Never post raw logs or snapshots.
- To retire the service, stop it and run `sudo systemctl disable rust-dedicated.service`. Preserve /opt/rustserver and /etc/rust-dedicated. Remove only firewall rules added for this server.
- Before acceptance test fresh stable and staging downloads, rejection of existing paths, credential permissions and log privacy, real client join, authenticated local administration, boot, save persistence after stop/restart, crash limits, and a disposable restore. Wipes, scheduled backups, mods and custom maps are outside this build.


## Update and rollback

Use only on a managed vanilla installation with a single identity. Confirm a save and run `sudo rustctl stop`. Run `sudo rustctl update` and review the full directory change before typing the exact phrase. This verifies an identity backup, downloads a fresh server, checks the copied saves and swaps directories without deleting the old version. It needs space for a complete second server plus backups. Run `sudo rustctl start` and test joining before reopening to players.

If the new version fails, stop it and run `sudo rustctl rollback`. It verifies the previous installation, backs up current saves and requires confirmation. Rollback also returns the world to its previous state. Start and check again. Each switch retains additional data under /opt/rustserver, including previous and .retained-* folders. Preserve them after interruptions. Do not prune until separately backed up.

## Local verification

Run `shellcheck ubuntu-install.sh tests/vm/*.sh` and `python3 -B -m unittest discover -s tests -v`. The [VM runner](../tests/vm/README.md) exercises real package installation, systemd and offline maintenance with simulated SteamCMD and Rust. A real SteamCMD installation requires the operator to review and accept the license in an interactive disposable VM. After a real join, save, restart, verify the saved world, then repeat update and rollback on test data. Neither simulated sockets nor a successful process exit qualify a real server.
