# Development preview 1

This preview is for isolated testing and is not a production release. The historical standalone Setup.bat download is separate.

- A guided vanilla installation for Ubuntu and Windows, a Windows launcher for the complete folder, and management menus replace the legacy batch workflow in this preview.
- The manager supports local configuration, owner and moderator records, verified identity snapshots, staged replacement, retained rollback data and explicitly confirmed resets.
- Ubuntu uses systemd and waits for a fresh save message on managed stop. Windows requires console participation and accepts a stop only with proof of a fresh save. Automatic maintenance is optional. Offline backup schedules do not stop running servers.
- Both platforms manage several isolated servers and offer opt-in backup retention, export and import.
- Windows adds Oxide/uMod and Carbon installation, custom map links and a read-only network report. Ubuntu does not yet include these.
- RCON is unavailable with the verified private-file approach. Never supply secrets as startup arguments. Steam query may listen beyond loopback. A Unity TLS certificate validation error occurred in Ubuntu testing. No certificate checks were disabled.
- Verified on Windows 11 with Windows PowerShell 5.1 and a real Rust server, server reachable only from the same computer: installation, choosing a new identity and ports for a second setup, start, save-confirmed stop, restart, backup, verify, restore, update and rollback of the same game build, map and scheduled blueprint resets, the scheduled backup task started by hand, retention, export and import, Oxide/uMod and Carbon with a small test plugin, and a direct map link.
- Standard-account Windows installation, a live player join, LAN and internet hosting, staging, administration in game, third-party plugins, custom-built maps, two Windows servers running together, starting at a real Windows sign-in, low disk space and interrupted setup remain outside the verified results. Older Windows versions and Windows Server have no qualification claim.
- Verified on Ubuntu 24.04 with a real Rust server set up for that computer only: installation, start, save-confirmed stop, backup, verify, restore, update and rollback of the same game build, map reset, administrator roles, retention, export and import, a second server running beside the first, a scheduled map wipe of a running server with restart, start at boot of the first server, and the offline backup service started by hand. Ubuntu setup was run as root; `sudo` from an ordinary account, blueprint reset, the 04:00 timer, low disk space and interrupted setup were not tested. A player join, LAN and internet hosting, firewall rules and staging are not verified on either platform.
- A protocol-changing upgrade requires separate qualification.
- The [support page](https://wildcatstudio.us/support/) is optional. The software is free.

The complete folder now includes an offline HTML handbook and nine direct management commands per installed server. Ubuntu can coordinate shutdown and optional restart for approved scheduled resets. Windows scheduled resets require a stopped server and a signed-in account. Validate recovery with disposable files before enabling either schedule.
