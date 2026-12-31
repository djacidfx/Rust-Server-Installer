# Platforms, features and known limitations

> **This branch builds 2.1.0-alpha.2, a development version that has not been published or tried on a real system.** Where the text below describes 2.0.0 and its trials, those results belong to 2.0.0.

**2.0.0 testing limits.** I have not verified licensed gameplay, player connectivity over LAN or the internet, or player-visible behavior. I have deferred those checks and the first-time player walkthrough until after publication. A listening server or a successful local console query does not establish that a player can join. The results below apply to the named test builds only.

## 2.0.0 test history

These are pre-release test builds of 2.0.0, identified by commit. They were never published. No separate release candidate was released from them.

**Environments.** Disposable virtual machines: Windows 11 Pro x64 in a standard (non-administrator) account with Windows PowerShell 5.1 and with PowerShell 7.6.11, and Ubuntu 24.04.5. Windows 10, Windows Server and administrator accounts were not tried. The installer refuses an elevated PowerShell window.

### December 18 baseline

I tested `f36ff995b1003315b6ad169ae8bec413ad7da9e0` in disposable guests. These results apply to those archives only.

- Ubuntu 24.04 passed 41 automated checks with two manual checks left. Easy Anti-Cheat prevented the Ubuntu client trial. That leaves joining and in-game permissions unverified.
- Windows 11 passed 35 checks and failed seven under Windows PowerShell 5.1. All 42 PowerShell 7 checks were blocked because the guest lacked that shell. Three checks required a person.

### December 19 follow-up

I tested `82bf205705dc0ab9b82641de48503f9a1d049a9b` with real Rust Dedicated Servers in fresh virtual machines.

| Environment | Results | Scope |
|---|---|---|
| Windows 11 Pro, standard account, Windows PowerShell 5.1 | 8 passed | Clean install and the seven earlier failures. I checked the current launcher, long paths, three interrupted operations, two-server isolation and clone/archive. |
| Windows 11 Pro, standard account, PowerShell 7.6.11 | 41 passed, one timeout, zero blocked, three manual | The host suspended during guest setup. After switching the runner to an elapsed-time deadline, clean install and lifecycle both passed separately. All 42 automated rows have a pass across the two reports. |
| Ubuntu 24.04.5 | 7 passed | Clean install, upgrade from rc.1, lifecycle, backup and restore, game update and rollback, local console and player queries. |

For the long-path check I extracted the complete Windows archive at a short path, verified its contents and moved the folder before running it. Direct extraction to a deep folder can still fail in Windows PowerShell.

The Ubuntu manager checks both UDP listeners and a startup event from the current service run. A separate local console check can still be pending. Keep the administration port closed (TCP 28016 by default). Test joining from a compatible Rust client before inviting players.

On both systems, two Unity services returned a network filter's block-page certificate. Steam and Facepunch comparison checks validated. The game messages did not identify an address, so I cannot attribute every warning to that filter. Keep certificate verification enabled.

### Update Center

I used disposable signing keys and the manager code from the two commits above. The private test packages had different public trust files and manifests. These trials used private packages and disposable keys only.

On both platforms I verified offline installation, refusal of a different signer and a changed archive, low-space handling, key rotation and rollback after a new save. A retired key stayed rejected. In each guest I interrupted one activation process and cut guest power in three separate trials. Recovery retained the old manager before commit and the new manager after commit. The world, settings and verified backup matched after each recovery.

On each platform I also interrupted rollback from revision 12 four times after a newer world save. Recovery kept revision 12 until commit and restored 11 after commit. All eight rollback trials kept the newer data. The retired key and malformed signatures stayed rejected.

I updated two running servers on each platform without changing their process identities, listeners, settings, backups or world hashes. No players were connected. On Ubuntu and PowerShell 7 this passed. With Windows PowerShell 5.1 it passed only on a four-core retest, where the update took about 17 seconds. Four earlier runs on a slower profile took from about 63 to 146 seconds and failed my strict comparison of both complete worlds, because normal 60-second autosaves overlapped it. I saw no sign of corruption, but I cannot show that every write was observed, and the slower profile still overlaps autosaves. The [test history](TEST_HISTORY.md) keeps those failures.

Both platforms passed manual upgrades from the published rc.2 packages. I verified the retained Oxide plugin loaded, startup and backup schedules stayed enabled, settings and world files matched, and the rc.2 backup restored the original world. The first Ubuntu attempt failed after the test setup created an Oxide directory as root. I corrected the setup to let the game create its directories and repeated the test.

These results cover the named test inputs. Documentation is included in the packages, so final archives will have different checksums and need their own verification. Client joining, in-game roles and accessibility were not verified. Scheduled HTTPS updates were tried against a disposable test feed only. I have not verified the real signed update feed, whether a second update source is independent of the first, unattended installs from the real feed or Windows Authenticode signing. See [release readiness](https://github.com/djacidfx/Rust-Server-Installer/issues/66) and [Update Center qualification](https://github.com/djacidfx/Rust-Server-Installer/issues/131). The following rc.1 tables are historical. “Tested” means I ran the feature with a real Rust server in a local virtual machine. Automated tests with stand-ins do not count. Results carry forward only after a retest.

The [test history](TEST_HISTORY.md) lists the trials for each build.

## Platforms (2.0.0-rc.1 results)

| Platform | State |
|---|---|
| Windows 11 Pro x64, Windows PowerShell 5.1, administrator account, local NTFS | Tested |
| Windows 11 with PowerShell 7 | Automated tests only |
| Ubuntu 24.04 LTS x86-64 with systemd, set up as root | Tested |
| Ubuntu set up with `sudo` from an ordinary account | Expected to work, not tested |
| Windows 10, Windows Server | Not tested |
| Standard (non-administrator) Windows accounts | Not tested with rc.1. Tried with the 2.0.0 test builds, see above |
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

This list is from the rc.1 tests. A staging-branch server and disk-full handling were later tried on real servers; see the [test history](TEST_HISTORY.md).

- A player joining, locally, over a LAN or from the internet, and in-game owner or moderator rights.
- Hosting on the internet, router setup and firewall behaviour under real traffic.
- An update that changes the game's network protocol.
- Third-party plugins, custom-built maps and RustEdit maps.

Linux Rust servers, Ubuntu included, run Oxide/uMod and Carbon. "Not automated" means only that this version of the installer does not install or manage them there.

## Known issues in 2.0.0-rc.1

These are fixed in 2.0.0-rc.2 and later. They are kept here for anyone still running RC1.

- Ubuntu: a reboot, shutdown or `systemctl stop` does not save the world. Up to about a minute of play, since the last automatic save, is lost. Run `sudo rustctl stop` first.
- Windows: `framework` does not carry plugins, settings or data when you switch or remove a framework, and its confirmation does not say so. They stay in the `previous` installation until a later update or switch sets it aside, and `cleanup` then deletes it. Copy `game\oxide` or `game\carbon` first. `rollback` straight after a switch brings the old installation back, with its earlier saves.
- Windows: `HarmonyMods` and `HarmonyConfig` are not carried by `update` or `framework`.
- Windows: Carbon's own updater is left switched on. A server start can replace Carbon's files with downloads that no checksum has checked.

## Known limitations

These apply to 2.0.0, to 2.0.1-beta.2, which is built on it, and to 2.1.0-alpha.2. The limits of the remote features are in the [release notes](../RELEASE_NOTES.md). All but the Update Center entries also apply to 2.0.0-rc.2.

- The Update Center has partial real-server coverage with disposable keys and a test feed. I have not verified the real signed update feed. If no signed index has been published at either address in the trust file, `update-center check` reports that no usable index could be downloaded and changes nothing; `update-center from FILE.zip` still works. It installs nothing unless the installed copy holds the publisher's update signing key and the release is listed in an index signed with it. Upgrade a copy without keys manually from a verified package. 2.0.0-rc.1 and rc.2 have no Update Center and need one manual upgrade first. See [updating the management software](OPERATIONS.md#updating-the-management-software) and the [Update Center design](UPDATER.md).
- The Update Center updates only the installer's own management software. The Rust game, SteamCMD, frameworks and plugins keep their own commands, and its rollback goes back one update and never restores world data.
- Automatic Update Center installs never stop a game server. A release marked as needing a restart waits until the servers are stopped, or until a time you approve with `schedule-restart`. On Windows the scheduled check runs only while you are signed in.
- The manager uses local commands. It does not offer remote RCON access or put a password on the command line.
- The server's query port may listen on all network interfaces even when the game address is this computer only. Keep your firewall on.
- Windows server stop needs the server's own console window (or `-UseConsole`), and Windows tasks run only while you are signed in.
- Windows does not save on restart or sign-out. The manager does not ask the game to save then, so play since the last automatic save (60 seconds apart as installed) can be lost. Ubuntu asks for a save, with the limit below.
- On Windows with Windows PowerShell 5.1, a two-server manager update passed my strict world comparison only on a four-core retest. See the test history above.
- Saving on Ubuntu shutdown is not guaranteed; see below.
- A Unity TLS certificate message can appear in the server log on both Windows and Ubuntu. No certificate checks were disabled.
- `uninstall` removes one server at a time. There is no single command that removes every server and the installer itself.
- Existing batch installations are not imported. See [Migration](MIGRATION.md).
- Downloads by the installer are checked against recorded SHA-256 values where the publisher offers no signature.

## New in 2.0.0-rc.2

None of this is in 2.0.0-rc.1. All of it has automated tests with stand-in programs. Most of it was later tried on real servers in disposable virtual machines on earlier 2.0.0 test builds, with an earlier form of this feature code, and not repeated on this version. The [test history](TEST_HISTORY.md) says which, and anything not listed there has automated tests only.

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
