# Platforms, features and known limitations

Version 2.0.0-rc.3, a candidate that has not been published. **Real-server qualification is incomplete.** The tables below record what was run with the previous candidate, [2.0.0-rc.1](https://github.com/djacidfx/Rust-Server-Installer/releases/tag/v2.0.0-rc.1); none of it carries over until it is repeated. "Tested" means it was run with a real Rust server in a test virtual machine, on the computer itself. It does not mean that a player has joined. Automated tests with stand-in programs are not counted as tested.

## 2.0.0-rc.3 testing in progress

I tested commit `f36ff995b1003315b6ad169ae8bec413ad7da9e0` on disposable systems. These results apply to those archives only.

- Ubuntu 24.04 passed 41 automated checks. Two player checks require a compatible client. Easy Anti-Cheat prevented the Ubuntu client trial. Joining and in-game permissions remain unverified.
- The Windows 11 standard-account run passed 35 checks and failed seven under Windows PowerShell 5.1. All 42 PowerShell 7 checks were blocked because that guest lacked the shell. Three checks require manual testing. The failed scenarios need focused retests with the current launcher, complete archive, interruption checks and external manager.
- The Update Center still needs separate qualification. The release remains on hold.

## Platforms (2.0.0-rc.1 results)

| Platform | State |
|---|---|
| Windows 11 Pro x64, Windows PowerShell 5.1, administrator account, local NTFS | Tested |
| Windows 11 with PowerShell 7 | Automated tests only |
| Ubuntu 24.04 LTS x86-64 with systemd, set up as root | Tested |
| Ubuntu set up with `sudo` from an ordinary account | Expected to work, not tested |
| Windows 10, Windows Server, standard (non-administrator) Windows accounts | Not tested |
| Other Linux distributions, ARM, containers | Not supported |

## Features (2.0.0-rc.1 results)

| Feature | Windows | Ubuntu |
|---|---|---|
| Guided install, Quick Start and Advanced | Tested | Tested |
| Finishing an interrupted installation | Tested | Tested |
| Upgrading the management scripts in place | Tested | Tested |
| Dashboard, grouped menu, display modes, help and search | Tested | Tested |
| Start, stop with a confirmed save, restart | Tested | Tested |
| Start at sign-in (Windows) or boot (Ubuntu) | Tested | Tested |
| Crash restart | Not available | Up to three starts in ten minutes |
| Owners and moderators | Records tested, in-game rights not tested | Records tested, in-game rights not tested |
| Backup, verify, restore, export, import, retention | Tested | Tested |
| Scheduled daily backup | Tested by starting the task by hand | Tested by starting the service by hand |
| Update and rollback of the game | Tested with an unchanged game build | Tested with an unchanged game build |
| Cleanup of old version copies | Tested | Tested |
| Map and blueprint wipes | Tested | Map wipe tested, blueprint wipe automated tests only |
| Scheduled wipes | Tested (blueprint) | Tested (map) |
| Several servers on one computer | Two run together | Two run together |
| Oxide/uMod and Carbon | Tested with a small test plugin | Not automated in this version |
| Custom maps | Tested with a direct link to a copy of a procedural map | Not automated in this version |
| Read-only network report | Tested | Not available |
| Remote console (RCON) | Not available | Not available |

## Not tested on either platform

- A player joining, locally, over a LAN or from the internet, and in-game owner or moderator rights.
- Hosting on the internet, router setup and firewall behaviour under real traffic.
- The staging branch, and an update that changes the game's network protocol.
- Running out of disk space while installing or updating.
- Third-party plugins, custom-built maps and RustEdit maps.

Linux Rust servers, Ubuntu included, run Oxide/uMod and Carbon. "Not automated" means only that this version of the installer does not install or manage them there.

## Known issues in 2.0.0-rc.1

- Ubuntu: a reboot, shutdown or `systemctl stop` does not save the world. Up to about a minute of play, since the last automatic save, is lost. Run `sudo rustctl stop` first.
- Windows: `framework` does not carry plugins, settings or data when you switch or remove a framework, and its confirmation does not say so. They stay in the `previous` installation until a later update or switch sets it aside, and `cleanup` then deletes it. Copy `game\oxide` or `game\carbon` first. `rollback` straight after a switch brings the old installation back, with its earlier saves.
- Windows: `HarmonyMods` and `HarmonyConfig` are not carried by `update` or `framework`.
- Windows: Carbon's own updater is left switched on. A server start can replace Carbon's files with downloads that no checksum has checked.

## Known limitations

These apply to 2.0.0-rc.3. All but the Update Center entries also apply to 2.0.0-rc.2.

- The Update Center, new in 2.0.0-rc.3, has not been qualified on a real system. It installs nothing unless the installed copy holds the publisher's update signing key and the release is listed in an index signed with it; a copy without a key says so, and is upgraded manually from a package instead. 2.0.0-rc.1 and rc.2 have no Update Center and need one manual upgrade first. See [updating the management software](OPERATIONS.md#updating-the-management-software) and the [Update Center design](UPDATER.md).
- The Update Center updates only the installer's own management software. The Rust game, SteamCMD, frameworks and plugins keep their own commands, and its rollback goes back one update and never restores world data.
- Automatic Update Center installs never stop a game server. A release marked as needing a restart waits until the servers are stopped, or until a time you approve with `schedule-restart`. On Windows the scheduled check runs only while you are signed in.
- Remote console is unavailable: Rust did not accept a password from the private configuration file, and the installer never puts a password on the command line.
- The server's query port may listen on all network interfaces even when the game address is this computer only. Keep your firewall on.
- Windows server stop needs the server's own console window (or `-UseConsole`), and Windows tasks run only while you are signed in.
- Saving on Ubuntu shutdown is not guaranteed; see below.
- A Unity TLS certificate message can appear in the Ubuntu server log. No certificate checks were disabled.
- `uninstall` removes one server at a time. There is no single command that removes every server and the installer itself.
- Existing batch installations are not imported. See [Migration](MIGRATION.md).
- Downloads by the installer are checked against recorded SHA-256 values where the publisher offers no signature.

## New in 2.0.0-rc.2

None of this is in 2.0.0-rc.1. It is covered by automated tests with stand-in programs; some parts were tried on development builds, which does not count. The current state is in the [readiness issue](https://github.com/djacidfx/Rust-Server-Installer/issues/66).

| Feature | Windows | Ubuntu |
|---|---|---|
| Save and quit on shutdown, reboot and `systemctl stop` | No change from rc.1 | New |
| Crash restart | New, opt in, at most three times in ten minutes | Up to three automatic restarts in ten minutes; rc.1 allowed two |
| Restart of a frozen server | Opt in with crash restart, after about five minutes | Opt in with history, after about fifteen minutes, at most three times a day |
| Settings editor, presets, saved configurations, map rotation | New | New |
| Oxide/uMod, Carbon, custom maps | Plugin files carried across changes | New |
| Plugin list, disable and enable; plugin files in backups | New | New |
| Players, announcements, kick, ban, console | New; typed into the server window | New; local console, root only |
| Player and FPS history, webhook notifications | New | New |
| Automatic updates | New; waits for an empty server unless you allow otherwise | New; waits for an empty server or warns with a countdown |
| Server Doctor, support report, uninstall, rename, clone, archive | New | New |
| Network report | As rc.1 | New |
| Guided recovery of interrupted work | Wipe, update and rollback | Restore |
| Remote console (RCON) | Not offered | Not offered |

Things to know:

- On Ubuntu, saving on shutdown is not guaranteed. A shutdown or `systemctl stop` with no confirmed save within 150 seconds ends the game without saving, and a game still starting is ended without a save. A manual `rustctl stop` with no confirmed save leaves the server running.
- On Windows the only way into a running server is its own console window. A reply that cannot be read back is reported as `sent, not confirmed`.
- On Windows, automatic updates, crash restart, history and notices of unexpected stops need you to stay signed in.
- On Windows, restarting the PC or signing out while an automatic update is still starting the server may leave it stopped, and it is then not started at your next sign-in.
- Upgrade with `upgrade` (Windows, once for each server, because it updates only the folder it runs on) or `sudo bash ubuntu-install.sh --upgrade` (Ubuntu). No optional feature is turned on by upgrading.
- Deferred work, including RCON for consideration in 2.1.0, is listed in the [roadmap issue](https://github.com/djacidfx/Rust-Server-Installer/issues/65).

Details: [Windows guide](../windows/README.md) and [Ubuntu guide](../ubuntu/README.md).
