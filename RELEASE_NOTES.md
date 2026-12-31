# Release notes

## 2.1.0-alpha.2 (experimental development version, not published)

> **PRE-RELEASE — ACTIVE DEVELOPMENT**
>
> Automated checks have been performed. Full real-system qualification is not yet complete.

2.1.0-alpha.1 together with everything in 2.0.1-beta.2 and in 2.0.0: the Update Center with two update sources and fallback download addresses, one shared rule for which version is newer, and the read-only prerequisite check. Its manager revision is 15. The known limitations of all of them apply to this version too.

2.1.0-alpha.1 has no Update Center, so it needs one manual upgrade from this version's package.

### Remote maintenance

- `capabilities` reads what a profile can actually do on its host or panel and says what is unavailable or unknown, and why. It changes nothing.
- A change whose outcome is not known is noted; `recheck` reads what can be read about it, and the same is shown before the next change.
- A panel upload stops when the safety copy is not the size the panel lists; control sequences from a panel, and over SSH on Linux and macOS, no longer reach your terminal (SSH output on Windows is not filtered); SSH and SFTP forward no key agent or X11.
- The PowerShell client now stops the `ssh` program started by a transfer it stops, as well as `sftp`.
- All of this has been tried with stand-ins only, not on a real host or panel.
- `upload LOCAL-FILE /remote/path` sends one file to a host that offers only SFTP, or through a Pterodactyl panel, after saving a copy of the file it replaces. Tried with stand-ins only, not on a real host or panel.
- On Ubuntu, `bash ubuntu-install.sh --remote` opens the remote menu.

### Update Center fixes from 2.0.0-rc.3

- Windows: a server is stopped for a release that needs a restart only after every check that could leave it unchanged has passed. A server restarted without the update is reported as such.
- Windows: signing keys that arrive with a manual upgrade or a new install also reach the scheduled Update Center task, and the copy that task runs is never moved back to older code or keys. Keys carried over to newer code keep the revision they came with, so a revoked key cannot come back through a manual upgrade from a package without keys.
- Windows: an approved restart whose run never came expires an hour after its time, at the next Update Center command, a rollback that fails no longer holds its version back, a scheduled run records in the history why it left a server alone, and index times are read the same way in Windows PowerShell 5.1 and PowerShell 7.
- Ubuntu: turning down the server restart that an update needs cancels it without recording a failed install, so automatic installation can still install it later.
- Ubuntu: a rollback that fails and is undone no longer holds its version back, as on Windows.
- Ubuntu: a restart update whose approved time was missed while the computer was off is shown as not started, and is withdrawn after an hour with a note on how to choose a new time.
- Ubuntu: a problem after an update is in place is reported as installed with a follow-up step; rolling back a settings conversion leaves out servers removed since; `from FILE.zip` refuses symbolic links and copies no more than the size it checked.
- The index signing tool signs only an unexpired update index that both the Windows and the Ubuntu manager accept, and refuses the public test key.

### Fixed

- Windows: `restore undo` does nothing and asks to be run again when the Update Center changed the management scripts while it was starting, as every other command that takes the manager lock does.

### Known limitations

- On Windows with Windows PowerShell 5.1, Update Center installs need .NET Framework 4.7.2 or later (included from Windows 10 1803 and Windows Server 2019). On an older framework the Update Center says so and changes nothing.


## 2.1.0-alpha.1 (experimental remote administration preview)

> **PRE-RELEASE — ACTIVE DEVELOPMENT**
>
> I am making this version available for early testing and community feedback. Although automated checks have been performed, full real-world qualification is not yet complete. Bugs, compatibility problems and unexpected behavior may remain.
>
> I recommend using this version only in disposable or non-production environments. Back up existing server files and configurations before testing.
>
> Development is ongoing, and additional fixes, improvements and compatibility testing are planned.

Based on 2.0.1-beta.1, with the changes below. Everything listed for 2.0.1-beta.1 and 2.0.0-rc.2, including the known limitations, applies to this version too.

### New since 2.0.1-beta.1

- Windows automatic updates are postponed within three hours of a scheduled wipe, and can warn players with a countdown (`auto-update cancel` ends it).
- New guides: [configuration reference](docs/CONFIGURATION.md), [backups and disaster recovery](docs/BACKUP_RECOVERY.md) and [troubleshooting](docs/TROUBLESHOOTING.md).
- Experimental remote maintenance of rented or hosted servers from your own computer, in Python (`python3 remote/rustremote.py menu`) and PowerShell (option 6 of the Windows installer menu): Linux and Windows servers over SSH, Pterodactyl panels over https, servers run by AMP, and hosts that only offer SFTP. What each one can do, and its safety rules, are in [remote maintenance](docs/REMOTE.md).

### Known limitations

- No remote feature has been tried against a real host, panel or AMP installation. They are tested with stand-ins only, and the AMP calls come from its published API description. Try them only on a disposable server, with a key or account created for the test.
- Other control panels, Pelican and PufferPanel included, are not supported. AMP cannot restore backups or download files through this tool, and there is no saved remote scheduling.
- RCON is not offered.

### What has been tested, and what has not

- Done: the automated test suites on Windows (PowerShell 5.1 and 7) and Ubuntu 24.04 (under WSL2), with stand-ins for the game, Steam, system services, hosts and panels; an independent review; reproducible archives.
- Not done: any run of this version against a real Rust server, remote host or hosting panel. See rows 9.5 to 9.13 of the [qualification procedure](https://github.com/djacidfx/Rust-Server-Installer/blob/develop/2.1.0/docs/QUALIFICATION.md), in addition to everything outstanding for the two versions above.

### Reporting a bug

Open an [issue](https://github.com/djacidfx/Rust-Server-Installer/issues/new) with the version, your operating system (and PowerShell or Python version), the kind of host or panel, what you typed or chose, what you expected and what happened. Never post passwords, API keys, private keys, panel or host addresses, Steam IDs, IP addresses or raw logs. For a security problem, follow [SECURITY.md](SECURITY.md) and do not open a public issue.

## 2.0.1-beta.2 (development version, not published)

> **PRE-RELEASE — ACTIVE DEVELOPMENT**
>
> Automated checks have been performed. Full real-system qualification is not yet complete.

2.0.1-beta.1 together with everything in 2.0.0, including the Update Center. Its manager revision is 14. Everything listed for both, including their known limitations, applies to this version too.

### Update Center fixes from 2.0.0-rc.3

- Windows: a server is stopped for a release that needs a restart only after every check that could leave it unchanged has passed. A server restarted without the update is reported as such.
- Windows: signing keys that arrive with a manual upgrade or a new install also reach the scheduled Update Center task, and the copy that task runs is never moved back to older code or keys. Keys carried over to newer code keep the revision they came with, so a revoked key cannot come back through a manual upgrade from a package without keys.
- Windows: an approved restart whose run never came expires an hour after its time, at the next Update Center command, a rollback that fails no longer holds its version back, a scheduled run records in the history why it left a server alone, and index times are read the same way in Windows PowerShell 5.1 and PowerShell 7.
- Ubuntu: turning down the server restart that an update needs cancels it without recording a failed install, so automatic installation can still install it later.
- Ubuntu: a rollback that fails and is undone no longer holds its version back, as on Windows.
- Ubuntu: a restart update whose approved time was missed while the computer was off is shown as not started, and is withdrawn after an hour with a note on how to choose a new time.
- Ubuntu: a problem after an update is in place is reported as installed with a follow-up step; rolling back a settings conversion leaves out servers removed since; `from FILE.zip` refuses symbolic links and copies no more than the size it checked.
- The index signing tool signs only an unexpired update index that both the Windows and the Ubuntu manager accept, and refuses the public test key.

### Fixed

- Windows: `restore undo` does nothing and asks to be run again when the Update Center changed the management scripts while it was starting, as every other command that takes the manager lock does.

### Known limitations

- On Windows with Windows PowerShell 5.1, Update Center installs need .NET Framework 4.7.2 or later (included from Windows 10 1803 and Windows Server 2019). On an older framework the Update Center says so and changes nothing.


## 2.0.1-beta.1 (maintenance and feature preview)

> **PRE-RELEASE — ACTIVE DEVELOPMENT**
>
> I am making this version available for early testing and community feedback. Although automated checks have been performed, full real-world qualification is not yet complete. Bugs, compatibility problems and unexpected behavior may remain.
>
> I recommend using this version only in disposable or non-production environments. Back up existing server files and configurations before testing.
>
> Development is ongoing, and additional fixes, improvements and compatibility testing are planned.

Based on 2.0.0-rc.2, with the changes below. Everything listed for 2.0.0-rc.2, including its known limitations, applies to this version too.

### New since 2.0.0-rc.2

- More settings in the editor (radiation, building stability, decay speed) and a search with `/word`.
- Switching to a custom map checks its fingerprint against the one last accepted, and keeps a copy of the three most recently checked maps when at least 5 GiB of disk space is free.
- A change history that stays in order across clock changes.
- `uninstall all` on both platforms, one server at a time, each with its own typed phrase.
- `restore undo` on Windows, as on Ubuntu.
- `COPYRIGHT` and `ATTRIBUTION.md` in both archives. The license is the standard GPLv3 with no additional terms; acknowledgment of WildCat Studio and donations are voluntary.

### What has been tested, and what has not

- Done: the automated test suites on Windows (PowerShell 5.1 and 7) and Ubuntu 24.04 (under WSL2), which use stand-ins for the game, Steam and the system services; an independent review; reproducible archives.
- Not done: any run of this version against a real Rust server, on either platform. The new settings have not been checked in game, and `uninstall all`, `restore undo` on Windows and the map checks have run only in tests. All of that is outstanding, in addition to everything outstanding for 2.0.0-rc.2 in the [qualification procedure](docs/QUALIFICATION.md).

### Reporting a bug

Open an [issue](https://github.com/djacidfx/Rust-Server-Installer/issues/new) with the version, your operating system (and PowerShell version on Windows), what you typed or chose, what you expected and what happened. `support-report` in the manager prepares a summary; read it before you post it. Never post passwords, tokens, webhook addresses, Steam IDs, IP addresses or raw logs. For a security problem, follow [SECURITY.md](SECURITY.md) and do not open a public issue.

## 2.0.0

I have not verified licensed gameplay, player connectivity over LAN or the internet, or player-visible behavior. I have deferred those checks and the first-time player walkthrough until after publication. A listening server or a successful local console query does not establish that a player can join.

### Before upgrading

2.0.0 is the current stable release. Compare the ZIP checksum with the release record on the [release list](https://github.com/djacidfx/Rust-Server-Installer/releases) before extracting into a new folder. Keep your previous installer and a verified backup off the server. Use the [Windows](windows/README.md) or [Ubuntu](ubuntu/README.md) instructions for your platform.

### Changes since RC2

No release candidate was published between RC2 and 2.0.0. The Update Center and the other changes below are part of 2.0.0.

- I added signed management updates and rollback, advanced both manager revisions to 13 and included read-only prerequisite checks.
- I improved startup reporting, certificate diagnostics and recovery from interrupted updates. The [test history](docs/TEST_HISTORY.md) identifies the exact builds used for earlier tests.

- Update Center on Windows and Ubuntu: check for a newer management version, read its notes, install it, schedule it, install offline, choose a channel and roll back.
- Management updates leave running Rust servers running. A release that needs a restart says so and waits for approval or an approved maintenance time.
- Releases are verified against a signed update index before anything is extracted or run. A copy with no trusted signing key refuses to install updates.
- After a crash or power loss, recovery reverses an incomplete change and preserves a committed change. A rolled-back version is not reinstalled automatically.
- Windows: a server is stopped for a release that needs a restart only after every check that could leave it unchanged has passed. A server restarted without the update is reported as such.
- Windows: signing keys that arrive with a manual upgrade or a new install also reach the scheduled Update Center task, and the copy that task runs is never moved back to older code or keys. Keys carried over to newer code keep the revision they came with, so a revoked key cannot come back through a manual upgrade from a package without keys.
- Windows: an approved restart whose run never came expires an hour after its time, at the next Update Center command, a rollback that fails no longer holds its version back, a scheduled run records in the history why it left a server alone, and index times are read the same way in Windows PowerShell 5.1 and PowerShell 7.
- Ubuntu: turning down the server restart that an update needs cancels it without recording a failed install, so automatic installation can still install it later.
- Ubuntu: a rollback that fails and is undone no longer holds its version back, as on Windows.
- Ubuntu: a restart update whose approved time was missed while the computer was off is shown as not started, and is withdrawn after an hour with a note on how to choose a new time.
- Ubuntu: a problem after an update is in place is reported as installed with a follow-up step; rolling back a settings conversion leaves out servers removed since; `from FILE.zip` refuses symbolic links and copies no more than the size it checked.
- The index signing tool signs only an unexpired update index that both the Windows and the Ubuntu manager accept, and refuses the public test key.

### Upgrading

- From 2.0.0-rc.1 or rc.2, do one manual upgrade from the extracted package first. Those versions have no Update Center.

### Known limitations

- The packages contain public verification keys. Installation through the Update Center requires a valid signed index and a matching archive.
- On Windows with Windows PowerShell 5.1, Update Center installs need .NET Framework 4.7.2 or later (included from Windows 10 1803 and Windows Server 2019). On an older framework the Update Center says so and changes nothing.
- I tested offline manager updates with disposable keys on real servers in virtual machines, including abrupt guest power loss during activation and rollback. I also tested unattended schedules against a disposable HTTPS feed. Those results do not cover the real signed update feed, a second independent update source or connected players.
- **Until the first signed index is published.** `update-center check` reads the signed index from the two addresses in the installed trust file, trying them in order. If no signed index has been published at either, the check lists both addresses with the error each gave (on Ubuntu, after "No usable update index could be downloaded. Nothing was changed.") and changes nothing. Use `update-center from FILE.zip` with a downloaded archive and its `update-index.json` and `update-index.json.sig` files. Once a signed index is published at either address, this no longer applies.
- Windows with Windows PowerShell 5.1: updating the manager with two running servers passed my strict comparison of both complete worlds only on a four-core retest. Four earlier runs on a slower profile failed that comparison because normal 60-second autosaves overlapped it. I saw no sign of corruption, but the slower profile still overlaps autosaves.
- Windows: restarting the PC or signing out does not save the world, because the manager does not ask the game to save then. Play since the last automatic save (60 seconds apart as installed) can be lost, and an automatic update that is still starting the server may leave it stopped. Stop the server with the manager first.
- Ubuntu: a reboot, shutdown or `systemctl stop` asks the game to save, but ends it without saving if no save is confirmed within 150 seconds. Run `sudo rustctl stop` first when you can.
- Not verified: licensed gameplay and real client connections, the first-time player walkthrough, the real signed update feed, whether a second update source is independent of the first, and Windows Authenticode signing.
- Remote console (RCON) is not offered. 2.0.1-beta.1 and 2.1.0-alpha.1 remain published as separate previews, and neither is part of 2.0.0.

## 2.0.0-rc.2 (superseded pre-release)

> **PRE-RELEASE — ACTIVE DEVELOPMENT**
>
> I am making this version available for early testing and community feedback. Although automated checks have been performed, full real-world qualification is not yet complete. Bugs, compatibility problems and unexpected behavior may remain.
>
> I recommend using this version only in disposable or non-production environments. Back up existing server files and configurations before testing.
>
> Development is ongoing, and additional fixes, improvements and compatibility testing are planned.

The notes below are as published with RC2, which 2.0.0 supersedes. Everything here is new since 2.0.0-rc.1. RC2 itself was covered by automated tests only. Later trials on real systems are in the [test history](docs/TEST_HISTORY.md).

### New on both platforms

- Settings editor with preview, history, undo and repair; presets; saved configurations; saved maps, random seeds and map rotation at wipes.
- Who is online, announcements, kick, ban, unban and one-line console commands.
- Player and server FPS history, without names or Steam IDs.
- Opt-in automatic updates that back up first and go back to the previous version if the new one does not start.
- Opt-in notifications to an https webhook that accepts Discord-style messages.
- Opt-in restart of a server that has stopped answering.
- Server Doctor, support report, uninstall, rename, clone and archive.
- Plugin listing, disable and enable, and plugin files in backups.
- Menus keep a result on screen until Enter, and long status lines wrap on narrow terminals. On Windows, a saved enhanced display falls back to classic on a console that cannot show it.

### New on Windows

- Opt-in crash restart, at most three times in ten minutes.
- Guided recovery when a wipe, update or rollback was interrupted.
- The menu path is shown for every action, and `?` lists help for every entry.

### New on Ubuntu

- Oxide/uMod, Carbon, custom maps, copying plugins between frameworks, and a network report.
- A local server console that only root can use.
- `stop`, shutdown, reboot and `systemctl stop` ask the game to save and then quit. If no save is confirmed within 150 seconds, a manual `rustctl stop` leaves the server running; on shutdown or `systemctl stop` the game is signalled and ends without saving. A game that is still starting is then ended without a save.
- `restore undo` for a restore that was cut off.
- A failing server is restarted up to three times in ten minutes. Before an automatic restart, the backup before start (if on) is made at most once an hour, and not at all when less than 20 GiB would stay free. A backup that is still owed because an earlier start failed is made first, whatever these limits say.

### Fixed since 2.0.0-rc.1

- Ubuntu: a reboot, shutdown or `systemctl stop` now asks a running game to save before it ends. The limits are listed above.
- Windows: changing the framework carries plugins, settings and data, and `update` and `framework` carry `HarmonyMods` and `HarmonyConfig`.
- Windows: Carbon's own updater is switched off.
- Retention no longer removes a newer backup when two were made within the same second, or when names and file times disagree.

### Upgrading from 2.0.0-rc.1

Stop every server. On Windows, run `upgrade` from the newer package once for each server, because it updates only the server folder it runs on. On Ubuntu, run `sudo bash ubuntu-install.sh --upgrade`. Upgrading turns no optional feature on.

### Known limitations

- Windows: restarting the PC or signing out while an automatic update is still starting the server may leave it stopped.
- Windows: players, moderation, history and the automatic update's save and quit work by typing into the server window. Replies that cannot be read back are reported as `sent, not confirmed`.
- Remote console (RCON) is not offered; it is planned for consideration in 2.1.0. See the [roadmap issue](https://github.com/djacidfx/Rust-Server-Installer/issues/65).

### What has been tested, and what has not

- Done for this version: the automated test suites on Windows (PowerShell 5.1 and 7) and Ubuntu 24.04 (under WSL2), which use stand-ins for the game, Steam and the system services; an independent review of each change; and checks that the two archives build reproducibly and contain what they should.
- Not done yet: any run of this version against a real Rust server, on either platform. That includes installing, starting, saving, backup and restore, wipes, updates, Oxide/uMod and Carbon, and joining with a game client. The results for 2.0.0-rc.1 do not carry over. The full list is in the [qualification procedure](docs/QUALIFICATION.md).
- The C# examples in the Plugin Development Academy are source-reviewed. They have not been compiled or run on a server.
- Most handbook screenshots are from 2.0.0-rc.1.

### Reporting a bug

Open an [issue](https://github.com/djacidfx/Rust-Server-Installer/issues/new) and tell me the version, your operating system (and PowerShell version on Windows), what you typed or chose, what you expected and what happened. `support-report` in the manager prepares a summary; read it before you post it. Never post passwords, tokens, webhook addresses, Steam IDs, IP addresses or raw logs. For a security problem, follow [SECURITY.md](SECURITY.md) and do not open a public issue.

## 2.0.0-rc.1 (superseded pre-release)

A guided installer and server manager for Windows and Ubuntu. Read [platforms and known limitations](docs/PLATFORMS.md) before relying on it.

### New

- Separate Windows and Ubuntu downloads, each with its own checksum and the offline Administrator Handbook.
- Guided installation with Quick Start and Advanced, suggestions based on the computer's memory, a review before downloading, numbered stages and the ability to finish an interrupted setup.
- A manager with a dashboard read from the server, grouped menu, beginner view, help, search, optional arrow keys, and enhanced, classic and plain display modes.
- Stop and restart that wait for proof of a fresh world save.
- Verified backups with restore, export, import and optional retention; scheduled backups and wipes.
- Game update and rollback with the previous installation kept, and cleanup of older copies.
- Several separate servers on one computer.
- Windows: Oxide/uMod, Carbon, direct custom map links and a read-only network report.
- In-place upgrade of the management scripts on both platforms.

### Security

- No unverified extension file is used or distributed.
- Passwords are generated locally and never placed on a command line. Remote console is not offered.
- Downloads by the installer are verified before use (Carbon’s own self-updates in rc.1 are not); existing folders are never overwritten by setup.

### Known issues

- Ubuntu: a reboot, shutdown or `systemctl stop` does not save the world; up to about a minute of play is lost. Run `sudo rustctl stop` first.
- Windows: switching or removing a framework with `framework` does not carry plugins, settings or data, and the confirmation does not say so. `cleanup` later deletes the old copy. Copy `game\oxide` or `game\carbon` first.
- Windows: `HarmonyMods` and `HarmonyConfig` are not carried by `update` or `framework`.
- Windows: Carbon's own updater is left switched on and can replace its files at start without a checksum check.

### Upgrading

- From an older batch-script installation: nothing is imported automatically. Keep the old folder and follow [Migration](docs/MIGRATION.md).
- From an earlier, unreleased build of this rewrite: Windows, choose Manage and run `upgrade`; Ubuntu, run `sudo bash ubuntu-install.sh --upgrade`.
