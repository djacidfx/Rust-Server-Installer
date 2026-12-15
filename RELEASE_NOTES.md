# Release notes

[Product page](https://wildcatstudio.us/rust-server-installer/) · [Online Administrator Handbook](https://wildcatstudio.us/rust-server-installer/handbook/) · [Downloads](https://github.com/djacidfx/Rust-Server-Installer/releases)

## In development after 2.0.0 (not released and not offered)

This is the work on the `develop/2.0.1` and `develop/2.1.0` branches. None of it is part of 2.0.0, none of it has been tried on a real system, and no download contains it yet.

### Planned for 2.0.1

- More settings in the editor (radiation, building stability, decay speed) and a search with `/word`.
- Switching to a custom map checks its fingerprint against the one last accepted, and keeps a copy of the three most recently checked maps.
- A change history that stays in order across clock changes.
- `uninstall all` on both platforms, one server at a time, each with its own typed phrase.
- `restore undo` on Windows, as on Ubuntu.

### Planned for 2.1.0

- Windows automatic updates are postponed within three hours of a scheduled wipe, and can warn players with a countdown (`auto-update cancel` ends it).
- New guides: [configuration reference](docs/CONFIGURATION.md), [backups and disaster recovery](docs/BACKUP_RECOVERY.md) and [troubleshooting](docs/TROUBLESHOOTING.md).
- Remote maintenance of rented or hosted servers from your own computer, in Python and PowerShell: Linux and Windows servers over SSH (the manager on the server asks its own questions), Pterodactyl panels over https (status, power, console, backups, `.cs` plugin files, listing and downloading files, downloading backups and restoring a backup after a typed phrase), servers run by AMP (status, power, console and backups; the password is asked each time and never stored), and hosts that only offer SFTP (files and plugin files, with an SSH key). A guided `setup` asks in plain words, and `menu` lists your servers and what each can do (on Windows it is also option 6 of the installer's first menu). No agent is installed on the server and RCON is never opened. See [remote maintenance](docs/REMOTE.md).
- Every remote feature is covered by tests with stand-ins only; none has been tried on a real host, panel or AMP, and the AMP calls come from its published API description. The real-system procedure is in [qualification](docs/QUALIFICATION.md), rows 9.5 to 9.12.
- Not included: other control panels (Pelican, PufferPanel and others are not supported; see docs/REMOTE.md), restoring a backup or downloading files through AMP, and saved scheduling.

## 2.0.0-rc.2 (release candidate)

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
