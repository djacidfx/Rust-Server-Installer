# Release notes

[Product page](https://wildcatstudio.us/rust-server-installer/) · [Online Administrator Handbook](https://wildcatstudio.us/rust-server-installer/handbook/) · [Downloads](https://github.com/djacidfx/Rust-Server-Installer/releases)

## 2.1.0-alpha.2 (experimental development version, not published)

> **PRE-RELEASE — ACTIVE DEVELOPMENT**
>
> Automated checks have been performed. Full real-system qualification is not yet complete.

2.1.0-alpha.1 with the Update Center from 2.0.0-rc.3 and everything in 2.0.1-beta.2 added. The known limitations of all three apply to this version too.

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


## 2.0.1-beta.2 (development version, not published)

> **PRE-RELEASE — ACTIVE DEVELOPMENT**
>
> Automated checks have been performed. Full real-system qualification is not yet complete.

2.0.1-beta.1 with the Update Center from 2.0.0-rc.3 added. Everything listed for both, including their known limitations, applies to this version too.


## 2.0.0-rc.3 (candidate in preparation, not published)

> **PRE-RELEASE — ACTIVE DEVELOPMENT**
>
> Automated checks have been performed. Full real-system qualification is not yet complete, including everything about updating a live server. Bugs, compatibility problems and unexpected behavior may remain. Use it only in disposable or non-production environments and keep verified backups.

### New

- Update Center on Windows and Ubuntu: check for a newer management version, read its notes, install it, schedule it, install offline, choose a channel and roll back.
- Management updates leave running Rust servers running. A release that needs a restart says so and waits for approval or an approved maintenance time.
- Releases are verified against a signed update index before anything is extracted or run. A copy with no trusted signing key refuses to install updates.
- An update interrupted by a crash or power loss is undone. A rolled-back version is not reinstalled automatically.

### Upgrading

- From 2.0.0-rc.1 or rc.2, do one manual upgrade from the extracted package first. Those versions have no Update Center.

### Known limitations

- Online and offline Update Center installs stay disabled until a release signing key is published in the packages.
- The Update Center has not been run against a real Rust server, real systemd or the real Windows Task Scheduler, and has not been through a real power failure.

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

## 2.0.0-rc.2 (release candidate)

> **PRE-RELEASE — ACTIVE DEVELOPMENT**
>
> I am making this version available for early testing and community feedback. Although automated checks have been performed, full real-world qualification is not yet complete. Bugs, compatibility problems and unexpected behavior may remain.
>
> I recommend using this version only in disposable or non-production environments. Back up existing server files and configurations before testing.
>
> Development is ongoing, and additional fixes, improvements and compatibility testing are planned.

Everything here is new since 2.0.0-rc.1. It is covered by automated tests; **2.0.0-rc.2 has not yet been qualified on a real system.** Published archives are on the [releases page](https://github.com/djacidfx/Rust-Server-Installer/releases).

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

## 2.0.0-rc.1 (release candidate)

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
