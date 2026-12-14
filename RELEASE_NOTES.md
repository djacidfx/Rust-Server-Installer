# Release notes

[Product page](https://wildcatstudio.us/rust-server-installer/) · [Online Administrator Handbook](https://wildcatstudio.us/rust-server-installer/handbook/) · [2.0.0-rc.1 download](https://github.com/djacidfx/Rust-Server-Installer/releases/tag/v2.0.0-rc.1)

## Unreleased (on `main`, not in any download)

Mostly covered by automated tests only. Do not expect these from the 2.0.0-rc.1 archives.

- Both platforms: uninstall, rename, clone, archive, Server Doctor and support report.
- Windows: crash restart with limits; plugin listing, disable and enable; plugin files carried across framework changes and included in backups; Carbon self-update switched off.
- Ubuntu: Oxide/uMod, Carbon, custom maps and plugin management; local server console and player moderation; save and quit on shutdown and reboot; settings editor, presets, saved maps and rotation; network report.

## 2.0.0-rc.1 (release candidate)

A rewrite of the 2023 batch installer into a guided installer and server manager for Windows and Ubuntu. Read [platforms and known limitations](docs/PLATFORMS.md) before relying on it.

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

- The unverified extension file shipped with the 2023 installer is not used or distributed.
- Passwords are generated locally and never placed on a command line. Remote console is not offered.
- Downloads by the installer are verified before use (Carbon’s own self-updates in rc.1 are not); existing folders are never overwritten by setup.

### Known issues

- Ubuntu: a reboot, shutdown or `systemctl stop` does not save the world; up to about a minute of play is lost. Run `sudo rustctl stop` first.
- Windows: switching or removing a framework with `framework` does not carry plugins, settings or data, and the confirmation does not say so. `cleanup` later deletes the old copy. Copy `game\oxide` or `game\carbon` first.
- Windows: `HarmonyMods` and `HarmonyConfig` are not carried by `update` or `framework`.
- Windows: Carbon's own updater is left switched on and can replace its files at start without a checksum check.

### Upgrading

- From the 2023 batch installer: nothing is imported automatically. Keep the old folder and follow [Migration](docs/MIGRATION.md).
- From an earlier, unreleased build of this rewrite: Windows, choose Manage and run `upgrade`; Ubuntu, run `sudo bash ubuntu-install.sh --upgrade`.

## Earlier

The 2023 release was a standalone batch installer for Windows. It is kept for reference and is no longer developed.
