# WildCat Studio · Ubuntu setup

> **This branch builds 2.1.0-alpha.2, a development version that has not been published or tried on a real system.** Where the text below describes 2.0.0 and its trials, those results belong to 2.0.0.

> I have not verified licensed gameplay, player connectivity over LAN or the internet, or player-visible behavior. I have deferred those checks and the first-time player walkthrough until after publication. A listening server or a successful local console query does not establish that a player can join.

> This guide describes 2.0.0, which adds the Update Center. See the [qualification summary](../docs/PLATFORMS.md) for what was tested. For the published 2.0.0-rc.2 use its [own guide](https://github.com/djacidfx/Rust-Server-Installer/blob/v2.0.0-rc.2/ubuntu/README.md), and for 2.0.0-rc.1 [its guide](https://github.com/djacidfx/Rust-Server-Installer/blob/v2.0.0-rc.1/ubuntu/README.md). [Online Administrator Handbook](https://wildcatstudio.us/rust-server-installer/handbook/).

The [test history](../docs/TEST_HISTORY.md) lists the trials and what was not verified. I tried the 2.0.0 test builds on real servers in disposable Ubuntu 24.04.5 guests.

Free software for Rust servers, vanilla by default. Use an isolated Ubuntu 24.04 LTS x86-64 machine with systemd, sudo, Python 3 and a working internet connection. Allow 20 GiB free under /opt for setup, plus space for copies. With 2.0.0-rc.1 a small world was exercised with 14 GiB of VM RAM. Player load and larger maps need their own capacity test.

**Menu and screens.** `sudo rustctl` shows a status summary read from the server and a grouped menu. See **Menu, status and appearance**.

## First launch

1. Extract the complete package. Open its folder in Files, right-click inside and choose **Open in Terminal**. On a remote machine, change into the extracted folder using your SSH session.
2. Run `sudo bash ubuntu-install.sh`. Type your Linux password if asked. Nothing showing while typing a password is normal. Root access installs packages, a locked service account and systemd units. The server runs as **rustserver**.
3. Press Enter for Install, then Enter for Quick Start. Setup prints the measured RAM and its starting point: under 12 GiB, world size 3000 and 25 players, otherwise 3500 and 50. It is not a performance guarantee, and values you enter under Advanced win. Give the server a name. Leave owner blank unless you have the correct personal Steam64 ID. An owner has full control.
4. Quick Start binds the game to this computer. For a separate gaming PC choose Advanced and select 0.0.0.0 only on a protected network. Steam query can listen on all interfaces even in local mode. Keep inbound rules closed until needed. The manager uses a local console. A response to `sudo rustctl players` confirms that the game answered locally. It does not verify a remote RCON login. Keep the administration port private. Rust+ is disabled.
5. Read the preview and type INSTALL to proceed. The installer checks connectivity, enables i386 and adds Ubuntu multiverse if missing. Read the Steam license and decide whether to agree. SteamCMD uses anonymous login to download app 258550. This can take several minutes. Setup reports numbered stages as done or failed with the time each took.
6. Select initial startup if desired. The first world takes time. Startup checks Rust's own completion message plus both UDP listeners. Confirm a real join separately. Press F1 in the game on the same PC and enter `client.connect 127.0.0.1:28015`. For network play use the server's LAN address and chosen game port.
7. Automatic backups before launch and startup at boot are optional. UFW rules are offered only with network play and an active firewall. They allow inbound game and query UDP from any source. Decline on untrusted networks. The final voluntary support screen defaults to skip and prints a link on headless systems.

## Menu, status and appearance

The menu has four groups: SERVER, ADMIN, MAINTENANCE and INFORMATION. Item numbers never change. The beginner view lists the common items; the numbers of the others still work. Type `a` to show all, `b` to go back, `?N` for help on one item, `?` for help on all, `/word` to list items whose name or help contains the word, and `0`, `q` or Enter to leave. With arrow keys on, Up and Down move the `>` marker, Enter selects, typed numbers still work and Esc leaves. **logs** in the menu shows the last 100 lines, optionally only those containing a word, and returns to the menu.

The summary and `sudo rustctl status` only read, so they work while another operation runs. State is **Stopped**, **Starting** (process running, game port not yet open) or **Ready** (game port open). Player counts come from the server's local Steam query. A value that cannot be read shows as unknown. **Update** shows the result of the last `sudo rustctl check`.

`sudo rustctl appearance` saves the display mode (auto, enhanced, classic or plain), menu view, arrow keys and remarks in /etc/rust-dedicated/interface.json for every server on the computer. A missing or damaged file means the defaults. Output that is redirected, a service log or `TERM=dumb` is always plain, without color codes. If boxes or lines show as odd characters, choose classic.

`sudo` normally drops `NO_COLOR` and `WILDCAT_PLAIN`, and the command shortcuts do not pass them on. To keep the plain appearance, run `sudo rustctl appearance` and choose plain. For one run, set the variable after `sudo`: `sudo WILDCAT_PLAIN=1 rustctl` removes artwork, boxes and color, and `sudo NO_COLOR=1 rustctl` removes only the color.

`sudo rustctl about` shows the version, licence and where LICENSE and THIRD_PARTY.md are.

## Operate the server

Run `sudo rustctl` to open the menu. Enter returns to the shell. Reopening setup on an installed server opens management. The first server lives in /opt/rustserver. See **Several servers on one host** to add more. Adopting folders that this installer did not create is unavailable.

| Task | Command and behavior |
|---|---|
| Inspect | `sudo rustctl status` shows state, players, resources, backups and warnings. `sudo rustctl logs` follows filtered output. Ctrl+C returns to the shell. |
| Lifecycle | `sudo rustctl start`, `sudo rustctl stop`, `sudo rustctl restart`. Have players disconnect first. Stop asks the game to save, waits for it to confirm, then has it quit. Without a confirmed save the server is left running. A server without the console, for example before the service files were upgraded, is stopped by waiting up to 150 seconds for a **new** automatic save and then sending SIGINT. A plain `systemctl stop` or a reboot also asks the game to save and quit; if no save is confirmed within 150 seconds the game is signalled and ends without one. A game that is still starting is then ended without a save. This needs the current service files (`sudo bash ubuntu-install.sh --upgrade`). |
| Console | While the server runs: `sudo rustctl players`, `kick ID [REASON]`, `ban ID [REASON]`, `unban ID`, `say MESSAGE` and `console COMMAND`. `say`, `kick`, `ban` and `unban` ask first and are reported as sent, not confirmed; `console` runs what you type, but refuses commands that would end the server and `rcon.` commands. `ban` refuses an owner or moderator, and `ban` and `unban` also work while the server is stopped, by editing bans.cfg. The console is local and only root can use it. Player IP addresses are left out of the service log. These are new and have not yet been qualified on a real system. |
| Settings | `sudo rustctl config`, `sudo rustctl presets` and `sudo rustctl map`. Stop the server to save a change. `sudo rustctl edit` opens the same editor as `config`. See **Settings, presets and maps**. |
| Permissions | Stop first. Use `sudo rustctl admins`, `sudo rustctl admin moderatorid YOUR_STEAM64_ID` or `sudo rustctl remove YOUR_STEAM64_ID`. Substitute ownerid for full control. Removing a role requires confirmation and backup. |
| Timing | `sudo rustctl startup` controls boot launch. `sudo rustctl schedule` enables or disables daily 04:00 local snapshots. Running servers are skipped. Inspect `sudo journalctl -u rust-offline-backup.service`. Use `sudo rustctl wipes` for separately approved recurring resets. Updates are manual unless you turn on **Automatic updates**. |
| Backup | Stop first. Run `sudo rustctl backup`, `sudo rustctl snapshots` and `sudo rustctl verify ID`. Substitute the printed timestamp and suffix. |
| Updates | Stop first. `sudo rustctl check` compares Steam build IDs. `sudo rustctl update` stages a fresh validated copy for repair or updating, and reinstalls the plugin framework you chose at its current release. Review the full path, then type the displayed confirmation. Start and verify before allowing players back. |
| Retention | `sudo rustctl retention`. Off by default. See **Snapshot retention**. |
| Copy elsewhere | Stop first. `sudo rustctl export ID /media/you/disk` and `sudo rustctl import /media/you/disk/ID`. See **Export and import**. |
| Rollback | Stop first. `sudo rustctl rollback` verifies the previous local installation and backs up current data. This returns saves, the framework, plugins and plugin data to the earlier state too. Steam does not provide arbitrary historical versions here. |
| Restore | Stop first. `sudo rustctl restore ID` verifies the backup, takes a safety snapshot, asks for confirmation and atomically swaps the identity folder. This replaces the saves, player data, admin roles and server.cfg **within that identity**. Server name, map settings and ports are kept in /etc/rust-dedicated and do not change. A backup that holds plugin files asks whether to restore those too; the ones replaced are kept in the .restore-* folder. If the backup was made with the other plugin framework, the installed framework's plugins and data are left as they are. |
| Cleanup | Stop first. Every update and rollback keeps an earlier copy of the installation. `sudo rustctl cleanup` lists the `.retained-*` copies with their sizes and, after you type `CLEANUP IDENTITY`, deletes them permanently, together with `.version-*` folders left by an unfinished update, and the `.wipe-*` and `.restore-*` folders in `game` that wipes and restores leave. `previous`, which rollback uses, and your backups are kept; if `previous` is missing while `.retained-*` copies exist, nothing is deleted. It also refuses while a restore is unfinished. |
| Wipe | Stop first. `sudo rustctl wipe map` resets entities for the configured procedural map, keeping the same terrain. Use blueprints for learned items or both for both categories. With a map rotation on, a map or both wipe then switches to the next map. Inspect exact files before typing the phrase. Other player databases are retained. |

## Check a server and ask for help

These three only read. Add `--instance NAME` for an added server.

- `sudo rustctl doctor` lists PASS, WARN and FAIL lines and says what to do next.
- `sudo rustctl network` shows who can connect and what a firewall or router needs. It contacts no outside service.
- `sudo rustctl support-report` writes a text file to share when asking for help, in the current folder or one you name. It is built from a fixed list of facts and leaves out passwords, Steam IDs, user names, public addresses and logs. Read it before you share it.

## Settings, presets and maps

The settings editor, presets, history, saved configurations and repair were tried on real servers on earlier 2.0.0 test builds, with an earlier form of this feature code, and not repeated on the final archives. You do not need to edit any file. Every change is shown first, saved only after you type the phrase on screen, and recorded so it can be undone. Changes take effect at the next start. A different map seed, size or link starts a new world: you type `NEW WORLD IDENTITY`, a checked backup is made first and earlier saves are kept.

`sudo rustctl config` opens the editor: server name, description, website and header image links, player limit, game mode, PvE, map seed and size, who can join, and ports. It explains each one and refuses values that are not allowed. Ports used by another server are refused. The save folder name and stable or staging build cannot be changed. Game mode, PvE, website and header image are passed to the game only once you choose them; `-` returns them to the game's default. Whether the game accepts them has not been confirmed on a real server.

| Command | What it does |
|---|---|
| `sudo rustctl config show` | Lists the current settings. |
| `sudo rustctl config set NAME VALUE` | Changes one, for example `config set maxplayers 20`. `config reset NAME` returns it to the default. Besides the usual ones, the names include radiation, stability and decayscale. In the editor (`edit`), type `/` and a word, such as `/port`, to list the settings that match. |
| `sudo rustctl config history` | Lists recorded changes, newest first. |
| `sudo rustctl config restore ID` | Brings back the settings from before that change. |
| `sudo rustctl config repair` | If the settings file is damaged or missing, restores the newest usable copy from the history or a backup, after showing every setting. From a backup, which the server account can write, the owner is not taken and you say which build it is. |
| `sudo rustctl config save NAME` | Keeps name, description, player limit, map and game settings under a name that any server on this computer can use. Ports, address and owner are not included. |
| `sudo rustctl config load NAME` | Applies it. `config saved` lists them and `config delete NAME` removes one. |
| `sudo rustctl presets` | Ready-made choices: `small` (10 players, size 2500), `medium` (25, 3000), `standard` (50, 3500), `large` (100, 4250), `normal-rules`, `peaceful` (PvE), `softcore` and `hardcore`. |

Presets are starting points, not performance promises. Under 12 GiB of memory, sizes above 3000 or more than 25 players bring a warning.

### Saved maps and rotation

`sudo rustctl map` shows the current map, saved maps and the worlds that have saves, and offers a numbered menu.

| Command | What it does |
|---|---|
| `sudo rustctl map save NAME` | Saves the current map. `map save NAME SEED SIZE` or `map save NAME LINK` saves another one. |
| `sudo rustctl map use NAME` | Switches to a saved map. |
| `sudo rustctl map random [SIZE]` | Switches to a new random seed. |
| `sudo rustctl map rotation NAME NAME ...` | Each wipe of the map, by hand or scheduled, then moves to the next one and round again. `map rotation off` stops this. |
| `sudo rustctl map forget NAME` | Removes a saved name. World saves and backups stay. |

Saving a map link records its SHA-256. Before a rotation wipe removes anything, the next link is downloaded again; if it cannot be downloaded or has changed, nothing is wiped and the server keeps its map. A current map saved without giving its link has no recorded SHA-256, so only the download is checked. A rotation changes nothing until a wipe, and a blueprint-only wipe keeps the map. The wipe removes saves of the map you leave and of the map you enter, after a checked backup, so the next map starts fresh. A custom map file named `proceduralmap` is refused, because its saves could not be told from procedural worlds. An approved wipe schedule follows the rotation. Changing the map any other way means setting up the schedule again.

Switching to another custom map with `map use`, `config load` or `config restore` downloads its link first and refuses if the file differs from the one last accepted; set the link again with `map LINK` to accept a new file. If the link cannot be reached you are warned and can still go on. A copy of the three most recently checked maps is kept when at least 5 GiB is free: `map cache` lists them, so you can upload one again if its link stops working, and `map cache clear` deletes them. The game does not use these copies itself. New in 2.0.1 development and not tried on a real system.

## Manage whole servers

Rename, clone, archive and uninstall were tried on real servers on earlier 2.0.0 test builds, with an earlier form of this feature code, and not repeated on the final archives. Make your own copy of anything you cannot afford to lose.

Each asks you to type a confirmation and makes a checked backup before changing a world. With more than one server, say which one with `--instance NAME`; the first server is named `default`. If one is interrupted, run the same command again to finish it. Until then other changes to that server are refused, while status and stop keep working.

| Task | Command and behavior |
|---|---|
| Rename | Stop first. `sudo rustctl --instance NAME rename NEW`. The world, backups, ports and save folder name stay the same. The folder, account, service and command shortcuts take the new name. The first server cannot be renamed. |
| Copy | `sudo rustctl --instance NAME clone NEW`. Makes a new server with its own account, download, password and ports from these settings. It asks whether to copy the world too, which needs the source stopped. The source is not changed, and it cannot be renamed or uninstalled until the copy is finished or removed. |
| Archive | Stop first. `sudo rustctl archive /media/you/disk` saves a checked copy of the world, admin list, settings and any plugin files, then offers to uninstall. Framework program files are not included. The copy contains private data. |

## Plugin frameworks, plugins and custom maps

Installing Oxide/uMod, managing an Oxide plugin, migrating to Carbon, returning to vanilla, and game updates and rollback with either framework were tried on real servers in the 2.0.0 trials. A custom map link was tried on an earlier test build. Third-party plugins and plugins with real players were not tried. Stop the server first. Each change makes a checked backup and asks you to type a confirmation.

**Plugins are programs.** They run with full access to everything the server account can reach: the world, player data, the admin list and backups. Install only plugins you trust.

### Oxide/uMod and Carbon

`sudo rustctl framework` shows what is installed and asks for `oxide`, `carbon` or `vanilla`; you can also name it on the command line. The stable build only.

- The file comes from the official GitHub release over https: `Oxide.Rust-linux.zip` from OxideMod/Oxide.Rust, or `Carbon.Linux.Release.tar.gz` from the production release of CarbonCommunity/Carbon. The version, address and SHA-256 are shown before you confirm, and a download that does not match is refused. The SHA-256 is the one GitHub records; it is not a publisher signature.
- Installing, updating and removing all download the current Rust server again and switch to it, so allow 20 GiB free. `sudo rustctl rollback` returns to the earlier installation.
- Plugins, settings and data are kept when you update, switch or remove. After `vanilla` they stay in the oxide or carbon folder, unused.
- Carbon updates itself and downloads hook files at each start without a published checksum. The manager switches both off in carbon/config.json before each start. Update Carbon with `sudo rustctl update`. Carbon also sends usage analytics unless you turn them off in that file.
- Oxide downloads its plugin compiler from its own site when it first runs. This installer does not check that file.
- A framework can lag behind a new Rust build. RustEdit is not provided, and no framework is installed automatically.

### Plugins

Put a plugin's `.cs` or `.cszip` file in /opt/rustserver/game/oxide/plugins or /opt/rustserver/game/carbon/plugins (for an added server, under /opt/rustserver-instances/NAME), owned by the server account: `sudo install -o rustserver -g rustserver -m 600 Name.cs /opt/rustserver/game/oxide/plugins/`.

| Command | What it does |
|---|---|
| `sudo rustctl plugins` | Lists plugins, whether each is on, and whether it has settings and data. |
| `sudo rustctl plugins disable NAME` | Moves the plugin to plugins-disabled. Nothing is deleted. |
| `sudo rustctl plugins enable NAME` | Moves it back. |
| `sudo rustctl plugins migrate` | After switching framework, copies plugins, settings, data and language files from the other framework's folder. Existing files are not overwritten. Not every plugin or data file works with both, and permissions may not carry over. |

Backups, export, archive and copies include the oxide and carbon plugins, settings and data, and Harmony mod folders, and say so. Oxide extensions you added (`Oxide.Ext.*.dll`) are included; while another framework or none is installed they are kept in the game's kept-extensions folder and return with Oxide. Framework program files and logs are not included. Links, special files and files the server account cannot read are not followed: they are left out with a warning, so check the output. Update and rollback still refuse a game folder that holds links.

### Custom maps

`sudo rustctl map LINK` takes a direct https link to a `.map` file, and `sudo rustctl map procedural` goes back; both are also in the `sudo rustctl map` menu. The file is downloaded once to check it, against the author's SHA-256 if you give one. The server and every player download the link again, and those downloads are not checked, so keep the file online and unchanged. A different map starts a new world; earlier saves are kept. Map wipes then remove only saves named after the current map. Set up any wipe schedule again after changing the map.

## History, automatic updates and notifications

Player and FPS history, the restart of a frozen server, delivery to a webhook and the automatic game update were tried on real servers on earlier 2.0.0 test builds, with an earlier form of this feature code, and not repeated on the final archives. The update check lowered the recorded build number to simulate a newer build, and I did not observe two different Steam builds. All of them are off until you turn them on. All are in the menu. Add `--instance NAME` for an added server.

### Player and FPS history

`sudo rustctl history` shows whether recording is on, the numbers right now, the peak and average players and server FPS of each of the last seven days, and a text chart of the last 24 hours. Type `on` or `off` there, or run `history on` and `history off`.

A timer asks the running game through the local console every 5 minutes and keeps player count and server FPS for 30 days. No player names or Steam IDs are stored. While the server is stopped or does not answer, nothing is recorded and the chart says `no data`. The figures describe those samples, not every moment between them.

With recording on, a server that answered before and then misses three checks in a row is reported as not responding. Restarting it is a separate choice: `history health on`. The server is then ended and started again by its service, at most three times in 24 hours; after that it is left alone and the restart limit is reported. Progress since the last automatic save is lost. A server that never finishes starting is not detected this way.

### Automatic updates

`sudo rustctl auto-update` shows the schedule and the last result. Choose `on` to set the start time, window length, time zone and what to do about players, then type `AUTOMATIC UPDATES IDENTITY`. `auto-update off` turns it off.

- Inside the window the server is checked every 10 minutes. It is updated only when Steam has a newer build and, with Oxide/uMod or Carbon installed, a framework release newer than that build. A framework release alone does not trigger an update.
- A server you stopped is left alone. Nothing runs while a wipe, backup or other management operation is running, or when a scheduled wipe is less than three hours away.
- With players connected, **wait** (the default) announces the update once and installs it only when everyone has left, or in a later window. **warn** announces a countdown of 1 to 30 minutes and then updates. `stop` cancels the countdown, and `auto-update off` cancels it within a minute. Other management is refused until it ends.
- The world is saved, the server quits, a checked backup is made, the update is installed and the start is verified, allowing up to 30 minutes for a new world. If the new version does not start, the previous installation changes places with it, which needs no free space, and is started; that build is not tried again. Files of the failed version, its world included, stay in `previous`. A failed download leaves the earlier version running and is tried again in a later window. An update cut off by a power cut or a stopped service is finished or undone at the next check, within 10 minutes; with start at boot on, the new version may already be running and is then checked there. If you run a command that starts, stops or changes the server first, or turn automatic updates on or off, nothing is started or undone for that update; the message says when `rollback` is the way back. `systemctl` commands typed directly do not count, so use `rustctl`.
- A monthly Rust update can start a new world, as with `update`. Each update keeps an earlier copy of the installation and a backup: watch free disk space and use `cleanup` and `retention`. With less than 20 GiB free nothing is updated.

### Notifications

`sudo rustctl notify set` asks for an https webhook address at a hidden prompt, for example one from Discord. `notify test` sends a test message and `notify off` deletes the address. The message is `{"content": "..."}`, the form Discord accepts; other services may need a different form.

Messages are sent for: a server that stopped unexpectedly, a reached restart limit, a server that stopped answering, an automatic update done or failed, a failed daily, before-start or maintenance backup, a finished scheduled wipe, and a scheduled wipe skipped because the next rotation map could not be checked (after three tries a minute apart; the next chance is the next scheduled wipe), and a scheduled wipe that did not finish for any other reason. Noticing a server that stopped answering needs history recording on. Manual commands you run yourself send nothing. A message carries the instance name, the server name and what happened. A message that cannot be sent never changes what the server or a maintenance task does.

The address is a password for posting to your channel. It is kept in a file only root can read, is never shown, and is not in backups, exports, copies or support reports. Uninstall deletes it. A rename keeps history, schedule and notifications; a copy made with `clone` starts with all of them off.

## Snapshot retention

Every snapshot is kept unless you choose otherwise. `sudo rustctl retention` accepts the number of newest verified snapshots to keep, from 3 to 9999, or `off`. Confirm with `KEEP N IDENTITY`.

- Pruning runs only after a new backup has verified, and only for a manual backup, the daily timer or the before-launch backup. Restore, wipe, update, rollback and role removal make safety copies without removing anything.
- Only folders named like a snapshot ID that pass verification are counted or removed. Damaged, incomplete, renamed or unexpected folders are kept and reported, and you decide what to do with them.
- Nothing is pruned after a run that did not end cleanly. Every launch marks the run as unfinished, and only `rustctl stop` or `restart` (including a scheduled wipe's stop) clears it, after a new save is confirmed and the service exits successfully. A shutdown or `systemctl stop` clears it too when its save is confirmed. A crash, automatic restart, power loss or a shutdown without a confirmed save leaves it in place, so before-launch, manual and daily backups keep every snapshot and say why. They still use disk space.
- To resume sooner, check the world and snapshots, stop the server, run `sudo rustctl resume-pruning` and type `RESUME PRUNING IDENTITY`.
- The snapshot just made is never removed. Older safety copies and imported snapshots are ordinary snapshots and age out by the date in their name. Restore an imported snapshot before making further backups.
- Each pruning pass rereads every snapshot, so a large history slows backups and launches.

## Export and import

Stop the server first. `sudo rustctl export ID DIRECTORY` copies one verified snapshot to a new folder named ID inside an existing directory, such as an external disk. `sudo rustctl import FOLDER` brings such a folder back. It does not change live files until you run `restore`. Both ask for a typed confirmation and check the manifest before and after copying. Existing folders are never overwritten. Symbolic links, and destinations inside server or configuration folders, are refused.

**Snapshots contain the RCON password, administrator list and player data.** Exports are owned by root with private permissions. Disks formatted as FAT or exFAT cannot enforce them, and you are warned. Protect or encrypt the disk itself. Nothing is uploaded.

An export holds the identity folder, `manifest.json`, `settings.json` and, when there are any, the plugin files (`plugins.d` and `plugins.json`). To rebuild a lost host, install with the same save folder name (use `settings.json` as your reference for the other choices), stop, import, verify and restore. Settings are never applied automatically. A failed copy leaves a `.partial-` folder that may contain private data; delete it once you no longer need it.

## Upgrading from an earlier package

Extract the newer package, stop every server (`sudo rustctl stop`, and `--instance NAME` for others), then run `sudo bash ubuntu-install.sh --upgrade` from the new folder and type `UPGRADE`. It shows the installed and packaged versions, then installs the package's manager, service files and documents. Game files, saves, backups and settings are not touched. Service files added by a newer version are installed, and nothing new is turned on. The replaced manager and service files are kept in /etc/rust-dedicated; documents are simply replaced. Running it from an older package installs the older manager, so check the versions before typing UPGRADE. Update the game itself with `sudo rustctl update`.

From 2.0.0 the Update Center, below, can update the manager from a signed release without a new package. This manual upgrade is still needed to move up from 2.0.0-rc.1 or rc.2, which have no Update Center, and whenever the Update Center reports that it has no signing key. Step-by-step instructions are in [updating the management software](../docs/OPERATIONS.md#updating-the-management-software).

## Update Center: updating the installer itself

I tested the Update Center on earlier builds with disposable signing keys. It replaces this installer's own manager (`rustctl`), its service and timer files and the documents installed with it. It does not update the Rust game (that is `sudo rustctl update`), SteamCMD, Oxide, Carbon or plugins, and it does not touch worlds, player data, backups or schedules. A release may convert the settings files to a newer format; a copy is kept for rollback.

Open it with `sudo rustctl update-center`, or choose **Update Center** in the MAINTENANCE group of the menu. One manager serves every server on the computer, so one update covers them all.

| Command | What happens |
|---|---|
| `sudo rustctl update-center check`, `notes [VERSION]` | Looks for a newer version on your channel and shows what changed. Nothing is installed. |
| `sudo rustctl update-center install [VERSION]` | Downloads the newest version on your channel, or the one you name, and shows it. Type `INSTALL VERSION` to go ahead. Game servers keep running unless the release needs a restart. |
| `sudo rustctl update-center from FILE.zip` | The same from an archive you already have, for a machine without internet access. `update-index.json` and `update-index.json.sig` must be in the same folder. |
| `sudo rustctl update-center status` | The installed version, your choices and whether a rollback is available. |
| `sudo rustctl update-center channel [NAME]` | `stable`, `recommended` (the default), `beta` or `alpha`. It changes only when you change it. |
| `sudo rustctl update-center schedule HH:MM`, `auto on`, `notifications on` | Daily checks and automatic installs. All off until you turn them on; see below. |
| `sudo rustctl update-center schedule-restart VERSION HH:MM` | Approves a release that needs a restart for one time you choose; see below. |
| `sudo rustctl update-center rollback` | Returns to the manager from before the last update. Type the `ROLLBACK VERSION` phrase shown. |
| `sudo rustctl update-center history`, `diagnose` | What the Update Center did, and details to include when asking for help. |

**Only signed releases are installed.** A download is trusted only through an update index signed with the publisher's key, and only if the file matches the size and SHA-256 listed in that index. A copy of the installer that holds no signing key says so and installs nothing, online or from a file; upgrade it from a package you downloaded and checked yourself, as described above.

**Automatic installs.** `sudo rustctl update-center schedule HH:MM` turns on a daily check by the `rust-manager-update` timer, which looks for a newer version on your channel. With `notifications on` you get a message through each server's `notify` webhook when one appears, and when an update is installed or fails. With `auto on` the version is downloaded, checked and installed without asking. An automatic install never stops a game server, waits while a scheduled wipe is less than three hours away, and does not install again by itself a version you rolled back or one that failed here before. `schedule off`, `auto off` and `notifications off` turn them off. If the timer is missing, run `sudo bash ubuntu-install.sh --upgrade` from the package first.

**Releases that need a restart.** A release can be marked as needing the game servers to restart, with the reason shown. When you install it while servers run, you are asked to type `RESTART SERVERS`: each running server is then stopped with the usual save check, the update is installed and the servers are started again. A server that does not stop normally means nothing is changed. An automatic install waits until no server is running. To approve the restart for a quiet time instead, run `sudo rustctl update-center schedule-restart VERSION HH:MM` and type the phrase shown. At that time one attempt is made to install it without asking again: running servers are stopped after a confirmed save and started again afterwards. If it cannot go ahead, nothing is changed and you choose a new time. If the time is missed by more than an hour, nothing happens; with notifications on you get a message. `schedule-restart off` cancels the approval, and so does a rollback.

**Rollback.** `sudo rustctl update-center rollback` puts back the manager and files from before the last update. It refuses if those files were changed since, for example by a manual upgrade. If the update needed a restart, rolling it back asks to restart the running servers too. If that update converted the settings and they have been edited since, it asks before reversing them. Worlds and player data are never rolled back with it.

**Interrupted updates.** If the machine loses power or is reset during an update, `rust-manager-recover.service` finishes or undoes it at the next boot, before the game servers start, and every Update Center command does the same first. Servers that were stopped for the update are started again only if this happens within an hour and without a reboot; otherwise you are told to check them with `sudo rustctl instances`. `sudo rustctl update-center status` and `history` show what happened.

The trust model, file formats and maintainer procedures are in [Update Center design](../docs/UPDATER.md).

## Several servers on one host

Install the first server, then either copy it with `clone` (see **Manage whole servers**) or, from the complete package, run `sudo bash ubuntu-install.sh --instance NAME`. Names use 1-24 lowercase letters, digits or inner hyphens and start with a letter. `default`, `rustserver` and Windows device names such as `con` or `com1` are reserved.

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
- If an added instance stops during download, run `sudo rustctl --instance NAME download`, then `start` and `finish` the same way. If it stopped before the account existed, review the files it lists before rerunning. To remove an instance, use `sudo rustctl --instance NAME uninstall`.

## Recovery

- First installation interrupted during the download? Check /opt/rustserver/install.log privately, then run `sudo bash ubuntu-install.sh` again from the same package and type FINISH. It is offered only while the saved settings, manager, account and unit are those of this installer and no save folder exists yet. It repeats the package, manager, service file and download steps and keeps your settings. Otherwise setup refuses and preserves what is there. If it stopped during the final questions, after the download, run `sudo rustctl finish`. If apt failed before the settings were written, resolve package or license errors first.
- Server offline? Check logs for Steam initialization, disk space, busy UDP ports and memory. A Unity TLS certificate error was observed during item definition checks. Do not disable verification. Confirm system time and trusted certificates. Startup and Steam connection alone cannot confirm client access.
- Preserve the entire /opt/rustserver folder and /etc/rust-dedicated in private, separately verified storage. Backups exclude game and framework program files. A copy of the non-secret settings file sits beside the identity folder in each snapshot. Copies contain private data. Nothing is pruned unless you enable retention. Previous versions, .retained-*, .restore-* and .wipe-* folders consume space; `sudo rustctl cleanup` lists and deletes all of them, so copy anything you want to keep first, such as the world from before a wipe or plugins replaced by a restore. Every wipe, including a scheduled one, leaves a full identity copy in a .wipe-* folder under the game folder; retention does not remove it. Do not delete anything under `previous`: rollback checks that folder and refuses if it changed. After interruption stop, verify backups and keep all versions until recovery is confirmed.
- Rust crashed repeatedly or a stop timed out? The service shows as failed, and backup, restore and update refuse to run. Read `sudo rustctl logs` and check the world first. A stop that timed out can leave the game running: `pgrep -u rustserver RustDedicated` must show nothing. Then run `sudo systemctl reset-failed rust-dedicated`. For an added instance use `sudo rustctl --instance NAME logs`, the account `rust-NAME` and the unit `rust-dedicated@NAME`.
- A restore cut off by a crash or power failure can leave plugin files half moved. The server then refuses to start or change, and `status` and `doctor` say so. Run `sudo rustctl restore undo` and type `UNDO RESTORE IDENTITY` to put back the files from before that restore, then restore again if you still want to.
- The backup before each start is chosen during setup and changed later with `sudo rustctl config set backupbeforestart true` or `false`.
- After a failure the server is started again up to three times in ten minutes. Before an automatic restart, the backup before start (if on) is made at most once an hour, and not at all when less than 20 GiB would stay free. A backup that is still owed because an earlier start failed is made first, whatever these limits say. That limit of three restarts is for crashes. `rustctl start` and `restart` reset the count, so your own stops and starts do not use it up. `systemctl` commands typed directly still count.
- To remove a server, see **Uninstall**.

## Uninstall

Stop the server, then run `sudo rustctl uninstall`, adding `--instance NAME` for an added server. Remove added servers before the first one, because they use its manager.

To remove everything at once, run `sudo rustctl uninstall all`. It goes through every server, the first one last. Each still asks for its own phrase and keeps its world and backups unless you choose to delete them.

- After you type `UNINSTALL NAME`, a checked backup is made. The services, timers, server account and game program are removed. Removing the first server also removes the rustctl command and /etc/rust-dedicated.
- The world, player data, admin list, backups, settings and anything else you added are moved to a folder under /opt/rustserver-kept. The screen names it, and its READ-ME.txt explains how to get the world back. The other servers are not touched.
- Deleting that data is a separate, optional step. Press Enter to keep it. To delete it, first give a folder, such as a USB disk, for one last checked copy of the latest world, then type `DELETE DATA NAME`. Older backups and earlier worlds are not in that copy.
- If a checked backup cannot be made, for example because the disk is full or files are damaged, nothing happens unless you type `NO BACKUP NAME`. The world files are then moved as they are, and no delete step is offered.
- SteamCMD, system packages and firewall rules stay. Remove only firewall rules you added.

## Commands and maintenance

Use /etc/rust-dedicated/commands/StartServer.sh to launch, or OpenServerManager.sh for the menu. StopServer, RestartServer, UpdateServer, WipeServer, BackupServer, RestoreServer and ConfigureServer also have .sh wrappers. Each invokes the same installed manager through sudo. Use `sudo rustctl launchers` to recreate missing commands. Open Administrator Handbook requires the complete package.

Wipes are off by default. In **wipes**, choose new, then weekly, biweekly, monthly or a day interval. The first date sets the weekday or day of month. Enter a time, zone (such as Europe/London or UTC; an unknown name is asked again) and scope. Review the next occurrence and approve the exact recurring action. A single systemd timer checks each minute. Missing dates, missed minutes and repeated times never trigger catch-up. Warn players yourself. The job records its attempt before stopping, requires a fresh save for a running game, verifies a backup before reset and optionally restarts a previously running game. A failure may leave the game stopped. Check history, status and snapshots before intervening. Pause before offline maintenance, resume to reapprove, or disable to remove the plan.

[WildCat Studio](https://wildcatstudio.us/) · [Voluntary support](https://wildcatstudio.us/support/)
