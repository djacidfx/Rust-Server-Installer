# WildCat Studio · Windows setup

> **This branch builds 2.1.0-alpha.2, a development version that has not been published or tried on a real system.** Where the text below describes 2.0.0 and its trials, those results belong to 2.0.0.

> I have not verified licensed gameplay, player connectivity over LAN or the internet, or player-visible behavior. I have deferred those checks and the first-time player walkthrough until after publication. A listening server or a successful local console query does not establish that a player can join.

> This guide describes 2.0.0, which adds the Update Center. For the published 2.0.0-rc.2 use its [own guide](https://github.com/djacidfx/Rust-Server-Installer/blob/v2.0.0-rc.2/windows/README.md), and for 2.0.0-rc.1 [its guide](https://github.com/djacidfx/Rust-Server-Installer/blob/v2.0.0-rc.1/windows/README.md). [Online Administrator Handbook](https://wildcatstudio.us/rust-server-installer/handbook/).

Free software. Start on a test PC. The [qualification summary](../docs/PLATFORMS.md) separates the Windows 11 trials of the 2.0.0 test builds from the remaining checks. I tried those builds on real servers in Windows 11 Pro x64 guests, in a standard (non-administrator) account, with Windows PowerShell 5.1 and with PowerShell 7.6.11. Windows 10, Windows Server, administrator accounts and player connections have not been qualified. The installer refuses an elevated PowerShell window. Use a local NTFS disk, at least 20 GiB free plus space for backups, internet and 64-bit PowerShell. Prefer PowerShell 7. The setup checks RAM and warns below 12 GiB.

The [test history](../docs/TEST_HISTORY.md) lists the trials and what was not verified.

## Menu and screens

The manager opens with a dashboard read from your server folder: state (Stopped, Starting or Ready), players, uptime, framework, installed build, last update check, world, ports, CPU and memory, free disk, last backup, next wipe and any warnings. Players come from the server's own query port, so no password is involved. Anything that cannot be read says `unknown` or `unavailable`.

The menu is grouped into SERVER, ADMIN, MAINTENANCE and INFORMATION. It starts in a beginner view; `a` shows every entry and `b` returns. Numbers are the same in both views, so a hidden entry still works if you type its number. Type `?` before a number for help on one entry, `?` alone for all, or `/word` to search.

`appearance` chooses, for your Windows account:

| Setting | Choices |
|---|---|
| Display mode | `auto` (default), `enhanced` (line borders and the full palette), `classic` (plain characters and console colors), `plain` (no artwork, rules or colors) |
| Menu view | `beginner` or `all` |
| Arrow-key menu | `off` (default) or `on`: arrows move, Enter selects, Esc leaves, typing a number still works |
| Humour on long waits | `on` or `off` |

Redirected output and `WILDCAT_PLAIN=1` are always plain. `NO_COLOR=1` removes colors only.

## Set up a local server

1. Before extracting, right-click the downloaded ZIP, choose Properties, tick **Unblock** if it is shown and select OK. Extract the whole Windows ZIP into a short, private path. Some Academy examples have deep folders. If extraction fails, keep the original ZIP and try a fresh folder closer to the drive root. Never run a partially extracted installer. Double-click the **included** Start-Installer.bat. Never run the wizard as administrator. A new Windows PC refuses scripts until a policy is chosen. When nobody has chosen one, Start-Installer.bat and the management launchers allow these local scripts for their own window only (`RemoteSigned`); no setting is saved. A policy set by you or your administrator is left in charge. If it blocks scripts, ask your administrator. Do not disable protections.
   Scheduled tasks record the same choice when you create them. If you later choose a policy of your own, remove and create the tasks again. A task refuses to run if you have since chosen Restricted or AllSigned.
2. Choose Install and press Enter to use WildCatRustServer under your private LocalAppData folder. A different name creates a separate installation. Never share a folder or set of ports. Existing managed folders open management. Keep partial or legacy directories intact.
3. Press Enter for Quick Start. World size and player limit are suggested from your memory: 3000 and 25 below 12 GiB, otherwise 3500 and 50. They are a starting point, not a guarantee. Give your server a short name and description. Leave owner blank or supply your own Steam64 ID. An owner has full control. For LAN play choose Advanced, select network play only on a protected network, and leave the stable build selected. Staging is experimental. World size and player limits increase memory use.
4. Review settings. Optional backups before each launch accumulate on disk. You can start immediately or later. SteamCMD goes into your private folder. Only the verified Microsoft runtime setup requests elevation if required. Check the displayed publisher. It then shows Microsoft's license terms in its own window, which may be behind the setup window. If cancelled, retry from a normal PowerShell window. If Windows asks for a restart, restart at a convenient time before continuing.
5. Setup shows five numbered stages. If it stops part way (network loss, a closed window), run it again with the same folder name and confirm the RESUME phrase; it reuses your answers and checks what was already downloaded. Expect a large download. The installer checks Steam's result and the executable header. It never opens firewall ports. The first launch may take minutes. Confirm joining separately. On the same PC press F1 in Rust and enter `client.connect 127.0.0.1:28015`. Substitute your game port. Steam query may listen on all interfaces. RCON is unavailable. Do not open administrative ports.
6. Successful interactive setup offers voluntary support. Enter skips this. No features require payment.

## Daily management

Open `./Manage-RustServer.ps1` for the menu. For a non-default folder, reopen setup, choose Manage and enter its name. For commands below, add `-InstallRoot "$env:LOCALAPPDATA\Your Folder"` when needed.

| Action | What to expect |
|---|---|
| start, status, logs | Start checks the server's actual executable and UDP listeners. From the menu, logs shows the last 100 lines, optionally filtered by a word. Run `./Manage-RustServer.ps1 logs` to follow the log until Ctrl+C. The last five earlier logs are kept as `server-DATE-TIME.log`. If startup times out, check status before retrying. |
| stop, restart | The server has its own window, titled with the path of RustDedicated.exe. In that window enter `server.save`, wait for `Saving complete`, then enter `quit`. Enter `quit` within 30 seconds of the save. Management reports success only when the log records a new save after your request and the world file was rewritten no more than 30 seconds before exit. An automatic save can satisfy this, even if something else then ended the server. It waits five minutes and never forces termination. |
| confirm | Use after a crash, a closed console window, a restart of Windows or a failed stop. Check the world first. Until you confirm, wipes, updates and rollback are blocked and start asks for confirmation, so sign-in startup does not relaunch. Backup and restore stay available. |
| config, presets, map | Settings, ready-made choices, saved maps and rotation. See Settings, presets and maps below. |
| admins, admin, remove | Review roles. While stopped, add a limited moderator with `./Manage-RustServer.ps1 admin -Role moderatorid -SteamId YOUR_STEAM64_ID`. Use ownerid only for trusted operators. Removing a role requires confirmation and backup. |
| backup, snapshots, verify | A stopped server can create a SHA-256 verified identity snapshot. Copy the timestamp from snapshots. Check with `./Manage-RustServer.ps1 verify -Snapshot TIMESTAMP`. Backups include private files. |
| restore | While stopped, select a timestamp. This verifies the snapshot, makes a safety copy, asks for confirmation, then replaces the whole identity including permissions in users.cfg. Global setup settings are separate. If a restore is cut off by a crash or power failure, the server refuses other commands and `status` says so. Run `restore undo` and type `UNDO RESTORE` and the save folder name to put back the files from before it; what the restore had put in place is set aside, never deleted. |
| plugins | Lists the `.cs` files of Oxide or Carbon, whether settings and data with the same name exist, and disables or enables one. See Plugins below. |
| check, update, rollback | Compare Steam build IDs. Stop first for changes. Update also repairs by staging a new validated server, with the framework you chose. Update needs 20 GiB free and keeps older copies of the game; `cleanup` lists them with their size and deletes them after a typed confirmation, keeping the rollback copy and your backups. It also lists the world copies that wipes and restores leave, and anything a stopped update left. Backups made before this version do not hold plugins, so those copies may be the only copy of some plugin data. Save what you need first. Rollback restores the previous version **and its saves**. Start manually and confirm the world before inviting players. |
| wipe | Choose map, blueprints or both. Review every file. Map resets the world save, retaining terrain and other player databases. Learned items are separate. The tool requires the exact phrase and a verified safety backup. |
| schedule, startup | Optional per-user Task Scheduler tasks run a daily offline backup at 04:00 or start the server on sign-in. They run only while signed in. A running server blocks offline backup. Choose the option again to remove the matching task. Review Last Run Result in Task Scheduler. Keep the trusted script folder at the same path. |

## Players, announcements, history, updates and notices

I have checked some of these commands on a real server. The local regression suite also uses stand-ins for the game, Steam, Task Scheduler and the webhook.

The only way into a running server is its own console window. The manager types one line into it and looks for a reply in `server.log`. I confirmed replies to `serverinfo` and `playerlist` in a Windows 11 test with PowerShell 7.6.11. When nothing can be read back, the manager says `sent, not confirmed`. Do not type in the server window at the same moment. RCON stays off.

Run these as `./Manage-RustServer.ps1 COMMAND`; all of them are also in the menu.

| Command | What it does |
|---|---|
| `players` | Shows the player count the server reports and, if the reply can be read, names, Steam64 IDs, ping and minutes. An empty list in the log is not taken as a reply. |
| `say MESSAGE` | An announcement to everyone. Double quotes, backslashes and semicolons are refused. |
| `kick ID [REASON]` | Disconnects a player, who can join again. Always `sent, not confirmed`. |
| `ban ID [REASON]`, `unban ID` | With the server running, confirmed only when the saved ban list (`cfg/bans.cfg`) shows the change. With the server stopped, edits that file; other lines are kept, and `unban` makes a backup first. An owner or moderator must be removed before a ban. |
| `console COMMAND` | One console command, then the new log lines. `quit`, `restart` and `rcon.` commands are refused. |
| `history`, `history on`, `off`, `clear` | Player count and server FPS every five minutes while the server runs, kept for 30 days of samples, with no names or IDs. A value that could not be read is left empty. For FPS it types `serverinfo` into the server window and gives up for that run after three unreadable replies. |
| `notify set`, `test`, `off` | Sends a short message to an https webhook that accepts Discord-style JSON when the server stops unexpectedly or stops answering, crash restart gives up, an update is done or fails, a backup fails, a wipe is done, a scheduled wipe does not happen or an automatic start such as at sign-in fails. You paste the address at a hidden prompt; it is stored protected for your Windows account and is not in logs, support reports or command lines. A message that cannot be sent never changes the operation. |
| `auto-update on`, `off`, `cancel` | See below. |

`history` and unexpected stop notices need the small minimized monitor window that starts with the server. Closing it turns them off for that run.

### Automatic updates

`auto-update on` adds a Task Scheduler task that runs once a day at your start time, only while you are signed in, and waits no later than your end time. It does something only when the server is running, a newer game build or framework release exists, and nobody is connected (you can allow updates with players connected, and choose 1 to 30 minutes of warning: they are told in the game when the countdown starts, at 5 minutes and at 1 minute, and `auto-update cancel` ends the countdown without stopping anything; the manager lock is held during it, so other management commands wait). An update is also postponed while a scheduled wipe is less than three hours away or was due in the last five minutes, and tried again until your end time. Plans made by earlier versions give no warning. Warnings are typed into the server window like the save, and that has not been confirmed on a real server. A player count that cannot be read counts as connected. It then types a save and quit, makes the verified backup, installs the update and starts the server. If the new version does not open its game ports, the previous one is rolled back and started, and that release is not tried again. A stopped server is never started. A server the update itself stopped is started again, also after a failed download or a stop that was not confirmed, including a typed quit that takes effect up to an hour late. A server you close yourself stays closed: while it is being saved, while a typed quit is still pending, or while the new version is starting (which is then neither rolled back nor marked as failed). During startup only closing the window or signing out counts; a new version that ends in any other way is rolled back. Restarting the PC or signing out while an update is still starting the server can count in the same way, so it may be left stopped and is then not started at your next sign-in. Check after a restart and start it yourself if needed. If the start that should bring the server back also fails, the server stays stopped, you get a notice if notices are on, and it is not tried again. The rollback only renames folders, so free space cannot refuse it. If power is lost or the task is ended part way, the next run, including one at your next sign-in, finishes the job within 12 hours. It does not if the server has run and ended again since, unless the PC has restarted.

Once you give the server a command that acts on it (such as `start`, `stop`, `confirm`, `wipe`, `config` or `say`), an unfinished update is left to you: nothing is started or rolled back. So is one that a scheduled wipe finds. It never runs while other maintenance holds the server. With a framework installed it waits for a framework release made after the new game build; plugins are not checked. Each update keeps the older game copy, so watch free space and use `cleanup`. The typed save and quit passed a real scheduled run on earlier 2.0.0 test builds (Windows PowerShell 5.1 and PowerShell 7). If the save is not proven, nothing is updated and the server keeps running. Results are in `auto-update`.

### A server that freezes

When you turn on `crash-restart` you can also allow it to close and restart a frozen server. Frozen means it answered before, then gave no reply to the status query and wrote nothing new to its log for about five minutes. If it cannot be closed at once (maintenance, or the limit), it is tried again each minute. Progress since the last save is lost. The same limit of three restarts in ten minutes applies. It is off unless you choose it.

## Settings, presets and maps

The settings editor, presets, history, saved configurations and repair were tried on real servers on earlier 2.0.0 test builds, with an earlier form of this feature code, and not repeated on the final archives. You do not need to edit any file. Every change is shown first, saved only after you type the phrase on screen, and recorded so it can be undone. Changes take effect at the next start. Stop the server to save one. A different map seed, size or link starts a new world: you type `NEW WORLD` and your save folder name, a verified backup is made first and earlier saves are kept.

`config` opens the editor: server name, description, website and header image links, player limit, game mode, PvE, map seed and size, who can join, ports, and backup settings. It explains each one and refuses values that are not allowed. `edit` and ConfigureServer.bat open the same editor. Ports used by another server are refused. The save folder name and stable or staging build cannot be changed. Game mode, PvE, website and header image are passed to the game only once you choose them; `-` returns them to the game's default. Whether the game accepts them has not been confirmed on a real server.

Run these as `./Manage-RustServer.ps1 COMMAND`. The menu opens `config`, `presets` and `map`.

| Command | What it does |
|---|---|
| `config show` | Lists the current settings. |
| `config set NAME VALUE` | Changes one, for example `config set maxplayers 20`. Put quotes around a value that contains commas. Names: hostname, description, website, headerimage, maxplayers, gamemode, pve, seed, worldsize, ip, port, queryport, rcon, backupkeep, backupbeforestart, radiation, stability, decayscale. In the editor, type `/` and a word, such as `/port`, to list the settings that match. |
| `config reset NAME` | Returns one to the default. Ports have no single default. |
| `config history` | Lists recorded changes, newest first. |
| `config restore ID` | Brings back the settings from before that change. |
| `config repair` | If the settings file is damaged or missing, restores the newest usable copy from the history or a backup, after showing every setting, and keeps the damaged file. From a backup you say which build it is. ConfigureServer.bat offers the same. |
| `config save NAME` | Keeps name, description, player limit, map and game settings under a name that any server of your Windows account can use. Ports and address are not included. |
| `config load NAME`, `config saved`, `config delete NAME` | Applies, lists or removes saved configurations. |
| `presets` or `presets NAME` | `small` (10 players, size 2500), `medium` (25, 3000), `standard` (50, 3500), `large` (100, 4250), `normal-rules`, `peaceful` (PvE), `softcore` and `hardcore`. |

Presets are starting points, not performance promises. Under 12 GiB of memory, sizes above 3000 or more than 25 players bring a warning.

### Saved maps and rotation

`map` shows the current map, saved maps and the worlds that have saves, and offers a numbered menu. `maps` and `seeds` do the same. Names are lowercase letters, digits and hyphens.

| Command | What it does |
|---|---|
| `map list` | Shows the same without the menu. |
| `map save NAME` | Saves the current map. `map save NAME SEED SIZE` or `map save NAME LINK` saves another one. |
| `map use NAME` | Switches to a saved map. |
| `map random [SIZE]` | Switches to a new random seed. |
| `map rotation NAME NAME ...` | Each wipe of the map, by hand or scheduled, then moves to the next one and round again. `map rotation off` stops this. |
| `map forget NAME` | Removes a saved name. World saves and backups stay. |

A rotation changes nothing until a wipe, and a blueprint-only wipe keeps the map. The wipe removes saves of the map you leave and of the map you enter, after a verified backup, so the next map starts fresh. Before a wipe moves to a different custom map in the rotation, its link is downloaded again; if that fails, nothing is wiped. A changed file is detected only when a SHA-256 was recorded for that saved map, as `map save NAME LINK` does. `map save NAME` without a link records none, so a changed file is not detected and the wipe goes ahead. A custom map file named `proceduralmap` is refused, because its saves could not be told from procedural worlds. An approved wipe schedule follows the rotation. Changing the map any other way means setting up the schedule again.

Switching to another custom map with `map use`, `config load` or `config restore` downloads its link first and refuses if the file differs from the one last accepted; set the link again with `map LINK` to accept a new file. If the link cannot be reached you are warned and can still go on. A copy of the three most recently checked maps is kept when at least 5 GiB is free: `map cache` lists them, so you can upload one again if its link stops working, and `map cache clear` deletes them. The game does not use these copies itself. New in 2.0.1 development and not tried on a real system.

The password for the remote console is not part of any of this and is never stored with settings.

## Oxide/uMod, Carbon and custom maps

Stop the server and choose `framework`, then `oxide`, `carbon` or `none`. The download comes from the project's official GitHub release and must match the SHA-256 that GitHub records for it. That detects a damaged or swapped file but is not a publisher signature. The switch builds a fresh server, keeps the world, and retains the previous installation for `rollback`. `update` reinstalls the current framework and carries its plugin folder. Stable build only. Plugins run with your account's access.

## Plugins, their data and moving between frameworks

Installing Oxide/uMod, managing an Oxide plugin, migrating to Carbon, returning to vanilla, and game updates and rollback with either framework were tried on real servers in the 2.0.0 trials. A direct custom map link was tried on Windows PowerShell 5.1 on an earlier test build. Third-party plugins and plugins with real players were not tried. Try them on a copy first.

`plugins` lists the plugins. It can disable one (`-Disable Name`) or enable it again (`-Enable Name`) while the server is stopped, after a typed confirmation. Disabling moves the one `.cs` file into `disabled-plugins` beside the plugin folder. Nothing is deleted, and settings and data stay where they are.

Changing `framework` carries plugins, settings, data, language files, `HarmonyMods` and `HarmonyConfig` into the new installation. Between Oxide and Carbon they are also copied into the other framework's folders, and the originals are kept. Files already there that differ, and plugins you have since removed or disabled, are moved into a `replaced-DATE-TIME` folder. Not every plugin works on both frameworks. Oxide extensions are set aside in `kept-extensions` and return with Oxide. After `framework none` the files stay but a vanilla server does not load them.

The manager switches Carbon's own self-update off in `carbon/config.json` before every start, because it would replace verified program files from an unverified source; update Carbon with `update`. A `config.json` that cannot be read stops the start. An installation made with an earlier package needs `upgrade` for this. If Carbon has already updated itself, run `update` to put the verified files back.

Backups, `export`, `archive` and `clone` include these files, and each backup says what it holds. Carbon's own program folders are left out. `restore` offers everything or, with `RESTORE WORLD`, the world and settings only. An `oxide` or `carbon` folder the backup does not hold is left as it is; Harmony mods and extensions added since are set aside. Replaced files are kept beside the safety backup. Plugin files made with one framework are not restored while the other is installed, or over a framework added by hand. If a restore is cut off, the next command says where the earlier files are and waits until you have dealt with them. A link inside a plugin folder makes a backup stop with an error, so remove links before relying on backups or backup before each start.

`map LINK` takes a direct https link to a `.map` file, and `map procedural` returns; both are also in the `map` menu. Either is a new world, previewed and backed up as above. The link is downloaded once to check it, optionally against the author's SHA-256. The game and players download it again, so keep it online and unchanged. The RustEdit extension is not provided.

## Other management commands

Crash restart, rename, clone, archive, Server Doctor and support report were tried on real servers (Windows PowerShell 5.1 and PowerShell 7) on earlier 2.0.0 test builds, with an earlier form of this feature code, and not repeated on the final archives.

| Command | What to expect |
|---|---|
| crash-restart | Off until you turn it on. If the server ends unexpectedly it starts again, at most three times in ten minutes, after 10, 30 and 90 seconds. Not after a manager stop, maintenance, a quit typed in the server window or closing that window. It works only while you stay signed in. A frozen server is restarted only if you also choose that, see above. `status` says whether it is watching. |
| rename -NewName FOLDER | Run it (and `uninstall`) from the installer folder through `Start-Installer.bat`, then Manage, not from the server folder's own manager. Renames the installation folder and keeps the world and backups. The server must be stopped and have no scheduled tasks, including automatic updates. |
| clone -NewName FOLDER [-WithWorld] | A separate server with its own ports, save folder name and password. If it is interrupted, run `uninstall` on the new folder. |
| archive -Destination FOLDER | A verified copy of the world, settings and plugin files outside the installation, then offers to uninstall. |
| doctor | Changes nothing. PASS, WARN or FAIL checks, each with what to do next. |
| support-report | A short file of selected facts to show when asking for help: no passwords, Steam IDs, public IP addresses, user names or raw logs. Nothing is sent anywhere. |
| network | Ports, listening state and firewall rules. `diagnose` still works. |

## Connection problems

`diagnose` reports whether the game and query ports are free or open, warns if administration is reachable from the network, lists local address types and firewall rules naming the server, and prints a narrow firewall command for an administrator. It changes nothing and contacts no outside service, so it cannot prove that players on the internet can reach you.

## More than one server

Each server is its own folder directly under LocalAppData, with separate settings, world, backups, logs and tasks. Run setup again and choose a new folder name. Setup lists existing servers, proposes unused ports and refuses a save folder name or port that another server holds, even while it is stopped. `list` shows every server and its state.

## Retention and off-machine copies

Choose `config` to keep the newest 3 to 999 backups, or 0 to keep all (the default). Old copies are removed only after a new explicit, scheduled or pre-start backup. Damaged and unfinished copies are never removed. `export -Snapshot TIMESTAMP -Destination FOLDER` writes a verified copy, for example to an external disk. `import -Destination EXPORTED_FOLDER` brings it back for `restore`. Exports contain private credentials.

## Upgrading the management scripts

Launchers and scheduled tasks run the copy kept in the server folder. After downloading a newer package, open it, choose Manage and run `upgrade` with the server stopped. It updates only the server folder it runs on, so run it once for each server. Until then the newer package refuses to start or change that server. The old scripts are kept beside the new ones.

From 2.0.0 the Update Center, below, can do the same for every server at once from a signed release. A manual `upgrade` is still needed to move up from 2.0.0-rc.1 or rc.2, which have no Update Center, and whenever the Update Center reports that it has no signing key. Step-by-step instructions are in [updating the management software](../docs/OPERATIONS.md#updating-the-management-software).

## Update Center: updating the installer itself

I tested the Update Center on earlier builds with disposable signing keys. It replaces this installer's own management scripts and launchers. It does not update the Rust game (that is `update`), SteamCMD, Oxide, Carbon or plugins, and it does not touch worlds, player data, backups or schedules. A release may convert the settings file to a newer format; a copy is kept for rollback.

Open it with `./Manage-RustServer.ps1 update-center`, or choose `update-center` in the MAINTENANCE group of the menu. Use an ordinary PowerShell window, not one run as administrator. One update covers every server of your Windows account. A server that cannot be changed safely at that moment, for example while a wipe, restore or game update of it is unfinished, is left unchanged and listed with the reason.

| Command | What happens |
|---|---|
| `update-center check`, `notes [VERSION]` | Looks for a newer version on your channel and shows what changed. Nothing is installed. |
| `update-center install [VERSION]` | Downloads the newest version on your channel, or the one you name, checks it and lists the servers it will change. Type `UPDATE VERSION` to go ahead. Game servers keep running unless the release needs a restart. |
| `update-center from FILE.zip` | The same from an archive you already have, for a PC without internet access. `update-index.json` and `update-index.json.sig` must be in the same folder. |
| `update-center status` | The version of each server's scripts, whether a rollback is available, and your choices. |
| `update-center channel [NAME]` | `stable`, `recommended` (the default), `beta` or `alpha`. It changes only when you change it. |
| `update-center schedule HH:MM`, `auto on`, `notifications on` | Daily checks and automatic installs. All off until you turn them on; see below. |
| `update-center schedule-restart VERSION HH:MM` | Approves a release that needs a restart for one time you choose; see below. |
| `update-center rollback` | Returns to the scripts from before the last update. Type `ROLLBACK`. |
| `update-center history`, `diagnose` | What the Update Center did, and details to include when asking for help. |

**Only signed releases are installed.** A download is trusted only through an update index signed with the publisher's key, and only if the file matches the size and SHA-256 listed in that index. A copy of the installer that holds no signing key says so and installs nothing, online or from a file; upgrade it from a package you downloaded and checked yourself, as described above.

In Windows PowerShell 5.1 the Update Center needs .NET Framework 4.7.2 or later, which Windows 10 version 1803 and later and Windows 11 include. On an older framework it says so before downloading anything. PowerShell 7 always works.

**Automatic installs.** `update-center schedule HH:MM` adds a daily Task Scheduler task that runs only while you are signed in. On its own it contacts nothing. With `notifications on` it sends a notice through each server's `notify` webhook when a newer version appears. With `auto on` it downloads, checks and installs that version without asking. An automatic install never stops a game server, skips a server whose scheduled wipe is due within the hour, and does not install again a version you rolled back. `schedule off`, `auto off` and `notifications off` turn them off.

**Releases that need a restart.** A release can be marked as needing the game servers to restart, with the reason shown. When you install it while a server runs, type `RESTART` to have each running server saved, stopped with the usual save check, updated and started again, or press Enter to update only the servers that are stopped. An automatic install leaves a running server for later. To approve the restart for a quiet time instead, run `update-center schedule-restart VERSION HH:MM` and type the phrase shown. Once, at that time and while you are signed in, the running servers are saved, stopped, updated and started again. A server whose save cannot be confirmed is left running. If the time is missed by more than an hour, nothing happens. `update-center schedule-restart off` cancels the approval, and so does a rollback.

**Rollback.** `update-center rollback` puts back the management scripts and launchers from before the last update, for every server whose scripts have not been changed since. Game servers keep running. If that update converted the settings and you have changed them since, it asks before replacing them. Worlds and player data are never rolled back with it.

**Interrupted updates.** If the PC loses power or the window is closed during an update, the next manager command, and every Update Center command, first finishes or undoes it, so a server is not left with a mix of two versions. `update-center status` shows the result and `update-center history` records it.

The trust model, file formats and maintainer procedures are in [Update Center design](../docs/UPDATER.md).

## Windows firewall question

The first time the server runs, Windows may ask whether to let rustdedicated through the firewall. For play on this PC only, choose Cancel. Choose Allow only if you have set up network play and reviewed the firewall rules. Cancel may leave a block rule. Before setting up network play, remove the inbound rules named rustdedicated that show Block.

## Typed console commands

`./Manage-RustServer.ps1 stop -UseConsole` types `server.save` into the server console, waits for proof of the save, then types `quit`. `restart` accepts the same switch. No password or network connection is used. Success is judged by the same save evidence as a manual stop, so if the typing has no effect the command fails and the server keeps running.

## Troubleshooting and recovery

Keep settings, private credentials, backups and logs off public sites. Back up the entire private folder separately. Nothing is deleted automatically unless you turn on backup retention; restore and update safety copies then count toward the number kept. Do not edit `server.cfg`: it must keep only the line setup generated, or every management action stops until you remove the addition. If an update or rollback loses power and the game folder is missing, run `rollback`: after checking the earlier installation against its record it offers to put it back. If a wipe loses power and the world folder is missing, run `wipe`: it offers to put back the world from before it. For an interrupted restore, preserve the previous subfolder in the operation directory and verify the safety backup before recovery. Never delete original data on a failed install.

For a download that fails during first setup, check internet and free space, then run setup again with the same folder name to resume. If setup refuses to resume, keep the folder and choose a new name. Archive changes require a maintainer to review the official distribution and refresh its pin. The Microsoft installer is checked against a pinned digest and Windows Authenticode. Valve's bootstrap ZIP has a reviewed digest and a single fixed output. Neither is bundled.

## Uninstall

`uninstall` was tried on real servers (Windows PowerShell 5.1 and PowerShell 7) on earlier 2.0.0 test builds, with an earlier form of this feature code, and not repeated on the final archives. Stop the server first. It makes a verified backup, asks for a typed phrase, then removes this server's own scheduled tasks, program files and notification address. The world, backups, logs and plugin files stay, and the folder is shown. Deleting them is a separate step that asks for a folder outside LocalAppData for a last verified copy and then a second phrase. To bring a world back you need the same save folder name, the same seed and size (or custom map link) and the same framework; then `import` a backup and `restore` it. No other server is touched. Firewall rules added by an administrator stay. The saved screen preference is `WildCatRustInterface.json` in LocalAppData.

To remove every server, run `.\Manage-RustServer.ps1 uninstall all` from the installer folder. It goes through each server in turn, with the same questions, and stops at the first one that is not uninstalled.

[WildCat Studio](https://wildcatstudio.us/) · [Voluntary support](https://wildcatstudio.us/support/)

## Direct launchers and recurring resets

In your installed private folder use StartServer.bat or OpenServerManager.bat. StopServer, RestartServer, BackupServer, RestoreServer, ConfigureServer, UpdateServer and WipeServer also have .bat launchers. They read the current installation settings through the local management copy. Choose launchers to regenerate missing files. Preserve the original installer package for repair. Open Administrator Handbook uses the local HTML file in a complete package.

Use **wipes** only on disposable test data. Select new, weekly, biweekly, monthly or a day interval, then enter the first date, local 24-hour time and scope. Confirm the exact phrase. Windows checks daily under your signed-in account. The game must already be stopped. A missing monthly day or missed time is skipped. A repeated hour cannot repeat a recorded attempt. No automatic restart occurs. Check next, history and Task Scheduler. Pause keeps the daily check dormant. Resume reauthorizes it. Disable before changing the plan, moving time zones or retiring the server. A time-zone change blocks execution. Stop and verify a separate backup before manual recovery.

## Scripts are blocked

Windows decides whether PowerShell scripts may run. A new PC has no setting, and Windows then refuses them. In that case the launchers say so and allow the installer's own scripts for their window only; nothing is saved.

If you see "A script setting on this PC blocks these scripts", someone chose `Restricted` or `AllSigned`, and the installer will not override it.

1. On a work or school PC, ask your administrator. Do not work around their setting.
2. On your own PC, open **PowerShell 7** if it is installed, otherwise **Windows PowerShell**, and run `Get-ExecutionPolicy -List` to see which line sets it. The installer uses PowerShell 7 when present, and the two keep separate settings.
3. If you chose it yourself and want to allow scripts written on your PC and unblocked downloads for your account only, run `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` and answer the prompt. This is a lasting change to your account; `Set-ExecutionPolicy -Scope CurrentUser Undefined` undoes it.

"Not digitally signed" means Windows still marks the files as downloaded. Right-click the ZIP, choose Properties, tick **Unblock**, and extract it again.
