# System requirements and pre-installation checks

> **Version 2.0.0.** See [platform qualification](PLATFORMS.md), [quick start](QUICK_START.md) and [download guidance](../README.md). The standalone preflight scripts report problems without installing or changing software. They are included in the 2.0.0 archives.

## Supported baseline
| Item | Windows | Ubuntu |
|---|---|---|
| Operating system | Windows 11, x64 | Ubuntu 24.04 LTS, x86-64 |
| Installer | Included PowerShell launcher / 64-bit PowerShell | Included `ubuntu-install.sh` / Bash |
| Privileges | Start as ordinary user; approve elevation only when prompted | `sudo` for system installation |
| Filesystem | Fixed local NTFS disk required | Writable Linux filesystem with correct ownership |
| Storage | **At least 20 GiB free to begin**, plus additional space for updates, worlds and verified backups | Same |
| Memory | Facepunch lists **12 GB free RAM** as a server baseline; larger maps, players and plugins need more | Same |
| Connectivity | Steam content download; ports and firewall planned before inviting players | Same |
| Runtime | SteamCMD and Rust server components handled by the installer; check the bundled release guide | Same |

**Hardware figures are planning guidance, not guaranteed performance thresholds.** SSD storage is strongly recommended. SteamCMD, the game server, Oxide and Carbon are not required to be installed manually before starting the guided installer. Oxide/uMod and Carbon are optional alternative frameworks, **not both required**.

## Before you start
1. Read the [platform limitations](PLATFORMS.md), [migration guide](MIGRATION.md) and [backup instructions](OPERATIONS.md).
2. For a first run, use a disposable server. Back up existing world, identity, player and plugin data before upgrades or framework changes.
3. Confirm adequate free space **beyond** the initial installation for updates, staging, backups and rollback.
4. Check for port conflicts (game, query and the reserved administration port, TCP 28016 by default), internet connectivity and permissions. Remote console (RCON) is not offered. Keep the administration port closed to the internet.
5. Verify downloaded release archive checksums and review the Steam license terms when prompted.
6. Install the appropriate release archive and follow its included `READ-ME-FIRST.txt`. Avoid mixing files from different releases.

## Optional read-only checks
These scripts provide **informational diagnostics** and are not substitutes for the installer's own checks. They do not install packages, change firewall rules, open ports or modify services.

**Windows (PowerShell):**
```powershell
powershell.exe -NoProfile -File .\windows\Test-Prerequisites.ps1
```
**Ubuntu (Bash):**
```bash
bash ubuntu/check-prerequisites.sh
```
The Windows archive contains `windows/Test-Prerequisites.ps1` and the Ubuntu archive contains `ubuntu/check-prerequisites.sh`, so run them from the extracted folder. The repository holds both. Reports contain machine information; review before sharing. Neither script verifies that a real Rust server can be joined.

If Windows refuses to run the script because no script setting has been chosen, see "Scripts are blocked" in `windows/README.md`. The Windows script checks free space on the system drive, not on the drive you will install to, and it does not check that the install drive is a fixed local NTFS disk. The installer itself requires that and refuses anything else, so check both yourself first.

## Results
- **PASS**: a basic preflight check succeeded.
- **WARN**: administrator should review the finding; it may be optional or context-specific.
- **FAIL**: a fundamental platform requirement is missing.
- **INFO**: a detected capability or environmental detail, not a pass/fail guarantee.

The scripts use exit code 1 for fundamental failures and 0 otherwise. Network connectivity, Steam licensing, firewall policy, Rust/SteamCMD installation and framework compatibility still require installer-specific validation.

## Dependency policy
Only install dependencies actually required by the **distributed runtime**, not development-only tooling. Windows Visual C++ or .NET runtime dependencies must be validated against the packaged release before being declared mandatory. On Ubuntu, 32-bit SteamCMD libraries vary by system state; let the supported installer determine what is missing rather than blindly running a generic apt command.

Do not install system packages, modify services or alter firewall rules without administrator approval. Never downgrade a newer compatible dependency. Offline operation and restricted hosting environments must produce clear guidance rather than silent changes.

## Future integration
The [machine-readable inventory](../config/prerequisites.json) is an informational schema for future automated preflight/repair. It is **not used by the installer**. Future work should add tested runtime integration, idempotent repair, opt-in changes, verified sources, clear error messages, offline handling, and regression coverage on real Windows and Ubuntu systems.
