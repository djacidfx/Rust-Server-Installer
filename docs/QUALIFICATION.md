# Real-system qualification

I record earlier build results in the [test history](TEST_HISTORY.md). For 2.0.0, licensed gameplay, LAN and internet player connectivity, player-visible behavior and the first-time player walkthrough remain unverified. I have deferred these checks until after publication. Keep the server-side parts of every scenario in scope, including listener, authorization, save, rollback, recovery and data integrity checks. Record any known critical defect as a release blocker regardless of when the test is scheduled.

The automated tests use stand-in programs. **Nothing here counts as done until it has been run on a real Rust server from the release archive.** A mocked or simulated result is never recorded in this list. The same procedure serves every release candidate; results for one candidate do not carry over to the next.

## Before starting

- A computer that can run a real Rust server: Facepunch lists about 12 GB of free memory. Allow 100 GiB of free disk for the test systems.
- Ubuntu 24.04 LTS x86-64 and Windows 11, each a disposable test system. A Linux host with KVM for the automated runners.
- For post-release player checks only, a licensed Rust client on a separate supported Windows machine. For internet tests also use an authorized test network and a second connection.
- The owner's acceptance of the Steam Subscriber Agreement (and Windows licence terms) for the test systems.
- Both archives built from the release commit, with their checksums recorded:

```sh
python3 tools/package.py OUTPUT_DIRECTORY FULL_COMMIT_SHA
cd OUTPUT_DIRECTORY && sha256sum -c SHA256SUMS
```

## How to record a result

For every item give: date, commit SHA, archive SHA-256, operating system and version, PowerShell version on Windows, the commands typed, what was expected, what happened, and pass or fail. Put the record on the release issue. A failure gets its own issue and the item stays open until it passes on a build that holds the fix.

Commands below are written as on Ubuntu: `sudo rustctl COMMAND`. On Windows use the menu, or `.\Manage-RustServer.ps1 COMMAND`. Words after `config`, `map`, `history`, `notify`, `auto-update`, `ban`, `unban` and `update-center` work as written. For `verify`, `restore`, `wipe` and `framework`, leave the word out and answer the prompt, or pass `-Snapshot`, `-Scope` or `-Framework`. For `admin` and `remove`, use the menu or pass `-Role` and `-SteamId`. Run the Windows items twice, in Windows PowerShell 5.1 and PowerShell 7.

## 1. Installation

| # | Do | Expect |
|---|---|---|
| 1.1 | Windows: extract the ZIP and double-click `Start-Installer.bat`. Ubuntu: `sudo bash ubuntu-install.sh`. Accept Quick Start. | Every stage completes; the server starts; `status` shows it running. Paths are fixed on Ubuntu (`/opt/rustserver`); on Windows the folder sits under LocalAppData. |
| 1.2 | Repeat with advanced settings, including a mistyped port and seed. | The wrong answer is asked again; the other answers are kept. |
| 1.3 | Install again on the same computer. | The existing server is detected and nothing is overwritten. |
| 1.4 | Disconnect the network during the game download, then run setup again. | A plain failure; the second run resumes and finishes. |
| 1.5 | Install with too little free disk space. On Windows, use a folder name with spaces and non-English letters under an account whose profile path is long. | Refused or completed cleanly; no half server is left that starts. |
| 1.6 | Windows: install as a standard account. As a second user, try to read the server folder. | Installation works; the second user is denied. |
| 1.7 | Install 2.0.0-rc.1, make a world, then upgrade from the new package: Windows `upgrade`, Ubuntu `sudo bash ubuntu-install.sh --upgrade`. | The world, roles and settings remain; `about` shows the new version. |
| 1.8 | Repeat 1.2 choosing the staging branch in advanced settings. | The staging build installs and starts. |

## 2. Running and stopping

| # | Do | Expect |
|---|---|---|
| 2.1 | `start`, build something in game, `stop`, `start`. | The building is still there; `stop` reports a confirmed save. |
| 2.2 | `restart`. | Saved, stopped and started once. |
| 2.3 | `startup` on, then reboot (Windows: sign in). | The server starts. Ubuntu saves on shutdown. |
| 2.4 | Windows: end the server window without saving, then sign out and in with startup on and a notification set. | The start is refused, and a "could not be started automatically" message arrives. |
| 2.5 | `crash-restart` (Ubuntu: automatic). Kill the game process repeatedly. | At most three restarts in ten minutes, then a "no longer restarted" message. |
| 2.6 | With `history on`, freeze the game process. | A "stopped answering" message, and a restart if that was chosen. |
| 2.7 | Cut the power of the test system while running, then start it. | The server starts from the last save; no data beyond that save is lost. |

## 3. Backups and restore

| # | Do | Expect |
|---|---|---|
| 3.1 | `backup`, `snapshots`, `verify` the ID. | A verified snapshot is listed. |
| 3.2 | Change the world, `restore` the ID, start. | The earlier building, inventory and plugin data are back. |
| 3.3 | Set retention to 3 (Ubuntu `retention`, Windows `config set backupkeep 3`) and make five backups. | The newest three remain. |
| 3.4 | `export` to a second drive, delete the local copy, `import`. | The imported snapshot verifies and restores. |
| 3.5 | Fill the disk, then `backup`; interrupt a `restore` by cutting power. | A clear failure; `restore undo` on Ubuntu and on Windows brings the earlier files back. |
| 3.6 | Daily schedule on; move the clock across a daylight-saving change and past a missed time. | One run per day; no double run. |
| 3.7 | Ubuntu: `config set backupbeforestart false`, then `true`; start each time. | No backup, then one backup. |

## 4. Updates, wipes and disk space

| # | Do | Expect |
|---|---|---|
| 4.1 | `check`, `update`, then `rollback`. | The new build runs; rollback returns the old build and its saves. |
| 4.2 | Disconnect the network during `update`; then fill the disk during `update`. | The old version still runs. Windows removes its partial copy; on Ubuntu `cleanup` lists it and removes it. |
| 4.3 | `auto-update` on, on a day with a game update. | The update is applied and a message sent. On Ubuntu in `warn` mode players are warned first. |
| 4.4 | `wipe` with map, blueprints and both. | Map resets buildings and keeps blueprints; blueprints removes learned recipes only. |
| 4.5 | `wipes`: schedule one two minutes ahead. Repeat while a backup is running. | It runs and reports; a lost or failed one sends a message. |
| 4.6 | `cleanup` after updates, a wipe and a restore. | Each copy is listed with what it is; after the phrase they are gone; `previous` and backups remain. |

## 5. Plugins and maps

| # | Do | Expect |
|---|---|---|
| 5.1 | `framework` oxide; add a visible plugin; join. | The plugin works; `plugins` lists it. |
| 5.2 | `framework` carbon; then back to none. | Plugins, settings and data are carried as the screen said. |
| 5.3 | `plugins`: disable and enable one. | The game reflects each after a restart. |
| 5.4 | `map` with a direct link to a custom map; join. | The custom map loads for the player. |
| 5.5 | `map save`, set a `map rotation` of two maps, `wipe` map. | The next map loads; the previous saves of both are removed after a backup. |
| 5.6 | Put behind a link: a RustEdit map, a web page, and a map file with a wrong SHA-256 typed. | The web page and the wrong SHA-256 are refused; the RustEdit limitation behaves as documented. A damaged file without a SHA-256 is not detected. |

## 6. Settings, players and monitoring

| # | Do | Expect |
|---|---|---|
| 6.1 | `config`, `presets` (peaceful, softcore, hardcore), `config history`, `config restore`. | Each takes effect in game; restore returns the earlier values. |
| 6.2 | Add an owner and a moderator; join as each; remove them. | Exactly those rights, and none after removal. |
| 6.3 | `players`, `say`, `kick`, `ban`, `unban`, running and stopped. On Windows note whether replies are read back. | As described on screen; staff cannot be banned. |
| 6.4 | `history` on for a day; `notify set` and `notify test`. | Counts and FPS match the server; messages arrive. |
| 6.5 | `doctor`, `network`, `support-report`, `logs`. | Truthful results. No password or token in any of them, and no player address in the support report or the Ubuntu service log. The Windows `logs` view shows the game's log, which can hold player addresses. |

## 7. Several servers and removal

| # | Do | Expect |
|---|---|---|
| 7.1 | Install a second server. Record the files of the first, then run maintenance, a wipe and an update on the second. | The first server's files and backups are unchanged; ports never clash. |
| 7.2 | `clone`, `rename`, `archive`. | Each result starts; the source is unchanged except as described. |
| 7.3 | `uninstall`, also interrupted half way. | Program files go; world, backups and logs stay where shown. |

## 8. Joining from outside and using the screens

| # | Do | Expect |
|---|---|---|
| 8.1 | Join from the same computer, the home network and the internet after following `network`. | All three join; the server is listed with its name, description and picture. |
| 8.2 | Use every launcher, arrow keys, numbers, `?` and `/`; each display mode, Windows Terminal, the old console, SSH. | Readable and usable everywhere; no stray control characters. |
| 8.3 | Use the plain display with Narrator or Orca; open the handbook on a phone with a screen reader. | Menus and results can be followed. |
| 8.4 | Someone new to servers installs and backs up using only the guides. | They finish without help. |

## 9. Added after 2.0.0 (2.0.1 and 2.1.0 development)

None of these has been tried on a real system. Items 9.1 to 9.4 belong to 2.0.1 and 9.5 to 9.8 to 2.1.0. Every row is run on a real Rust server, as for the rest of this list.

| # | Do | Expect |
|---|---|---|
| 9.1 | `config set radiation false`, `stability false`, `decayscale 0`; start; check in game. Use the editor's `/word` search. | The game honours `server.radiation`, `server.stability` and `decay.scale`, or the exact names are corrected. Search lists the right settings. |
| 9.2 | `map` with a custom map link; change the file behind the link; `map use` it again. Cut the network and try again. | A changed file is refused until the link is set again; a network failure only warns; with at least 5 GiB free, `map cache` lists and `map cache clear` removes the kept copies (both platforms). |
| 9.3 | `uninstall all` (Ubuntu `sudo rustctl uninstall all`, Windows `.\Manage-RustServer.ps1 uninstall all`) with two real servers, one running. | Each server goes through its own uninstall and typed phrase, on Ubuntu the first one last, and keeps its data unless you choose to delete it. Removing the last Ubuntu server also removes the `rustctl` command; SteamCMD and system packages stay. |
| 9.4 | Windows: cut power during `restore` (as 3.5); then `restore undo`. Run `restore undo` again. | The earlier files are back, the restore's files are set aside, and a second run changes nothing. |
| 9.5 | Remote client over SSH to Ubuntu and Windows hosts: `status`, `backup`, `restart`. Break the connection mid-command. | The manager's own prompts appear; a broken connection says the outcome is not known. |
| 9.6 | Pterodactyl panel with a client key: `status`, `restart`, `backup`, `backups`, `console`. | Each does what the panel does (`restart`, `backup` and `console` first ask you to type `CHANGE NAME`); a wrong key gives a plain 401/403 message; no key appears in the audit log. |
| 9.7 | Panel: `plugins`, `plugin-put` a harmless `.cs` file, `plugin-delete` it, with `framework=oxide` and `carbon`. | `plugin-put` and `plugin-delete` first ask you to type `CHANGE NAME`. The file lands in `/oxide/plugins` or `/carbon/plugins` only, with the content type the panel accepts, and the panel's permissions decide. |
| 9.8 | Windows `auto-update on` with a warning, players connected, then `auto-update cancel` in another window. Repeat with a wipe set 2 hours ahead. | Players see the in-game warnings at the start, 5 and 1 minutes; cancel stops the update; with the wipe close the update is postponed. |
| 9.9 | Pterodactyl panel: `files /server`, `download FILE`, `backup-download ID`, then (on a stopped test server) `backup-restore ID`. | Files are listed and saved under the client's `downloads` folder with the SHA-256 printed and matching the panel's file; restore needs the typed phrase `RESTORE ID`, and the server's files come back; files not in the backup stay. | A test server on a real panel, with one backup |
| 9.10 | A host that offers only SFTP with a key: `files`, `download`, `plugin-put`, `plugins`, `plugin-delete`, and a refused `start`. | Each does what it says under the profile's folder only; an unknown host key is refused; the client sends only paths under the folder (what the host itself would allow beyond it is the host's setting, so note it). | A hosting account with SFTP and a test folder |
| 9.11 | AMP with an account that controls one instance: `status`, `restart`, `console say hello`, `backup`, `backups`, with and without an instance id on a multi-server AMP. | Each does what AMP does; the password is asked every time and appears in no file; a wrong password and a wrong instance id give clear errors; a state number not in the client's list is shown as a number. | A test AMP installation and a Rust instance |
| 9.12 | `menu` in both clients, and option 6 of the Windows installer menu, with a real SSH profile and a panel profile: list, pick, run `status`, a change with a wrong phrase, and leave with `Q`. | Same results as the command line; a wrong phrase changes nothing; Windows narrow and screen-reader consoles show every line. | Any host from 9.5 or 9.6 |
| 9.13 | A Pelican panel with a client key, using the `pterodactyl` profile: `status`, `restart`, `console`, `backup`, `backups`, `files /server`. | Each does what the panel does, or fails with a clear message. Record which actions work; only then may the documentation call Pelican supported. | A Pelican test panel |

## 10. Updating the management software

Use a test signing key and a test update index. Record the game process ID, its start time and a checksum listing of worlds, settings, plugins and backups before and after each row.

| # | Do | Expect |
|---|---|---|
| 10.1 | Install a management update with one server running and a player connected, then with two servers running. | Same processes and start times; players stay connected; data listing unchanged. |
| 10.2 | Offer an index signed with another key, then an archive with one byte changed. | Both refused before anything is extracted or changed. |
| 10.3 | Disconnect the network during the download, then reconnect. | The download resumes; servers are unaffected. |
| 10.4 | Kill the manager during activation; separately, power the machine off during activation. | A wholly old or wholly new manager that works; the world loads. |
| 10.5 | Fill the disk below the required space and install. | Refused with a clear message; nothing changed. |
| 10.6 | Approve a release that needs a restart for a maintenance time, with players online. | Nothing stops before that time; the stop is save-checked; the server returns. |
| 10.7 | Turn automatic installs on and let the schedule fire with servers running and a wipe due soon. | It waits for the wipe; otherwise it installs without stopping anything. |
| 10.8 | Roll back after the server has saved new progress. | Previous manager back; the newer world is kept; the rolled-back version is not reinstalled. |
| 10.9 | Install offline from a zip with its signed index, and move the index to another source. | Both work without reinstalling. |
