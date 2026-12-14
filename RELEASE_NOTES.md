# Release notes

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
- Downloads are verified before use; existing folders are never overwritten by setup.

### Upgrading

- From the 2023 batch installer: nothing is imported automatically. Keep the old folder and follow [Migration](docs/MIGRATION.md).
- From a development preview: Windows, choose Manage and run `upgrade`; Ubuntu, run `sudo bash ubuntu-install.sh --upgrade`.

## Earlier

The 2023 release was a standalone batch installer for Windows. It is kept for reference and is no longer developed.
