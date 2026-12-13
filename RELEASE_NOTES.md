# Development preview 1

This preview is for isolated testing and is not a production release. The historical standalone Setup.bat download is separate.

- A guided vanilla installation for Ubuntu and Windows, a Windows launcher for the complete folder, and management menus replace the legacy batch workflow in this preview.
- The manager supports local configuration, owner and moderator records, verified identity snapshots, staged replacement, retained rollback data and explicitly confirmed resets.
- Ubuntu uses systemd and waits for a fresh save message on managed stop. Windows requires console participation and accepts a stop only with proof of a fresh save. Automatic maintenance is optional. Offline backup schedules do not stop running servers.
- Both platforms manage several isolated servers and offer opt-in backup retention, export and import.
- Windows adds Oxide/uMod and Carbon installation, custom map links and a read-only network report. Ubuntu does not yet include these.
- RCON is unavailable with the verified private-file approach. Never supply secrets as startup arguments. Steam query may listen beyond loopback. A Unity TLS certificate validation error occurred in Ubuntu testing. No certificate checks were disabled.
- Full standard-user Windows installation, Windows PowerShell 5.1 execution, live client join, staging, administration in game, multiple servers, modded servers and custom worlds remain outside the verified results. Older Windows versions have no qualification claim.
- A real Ubuntu same-build update and local rollback exercise the transfer mechanism. A protocol-changing upgrade requires separate qualification.
- The [support page](https://wildcatstudio.us/support/) is optional. The software is free.

The complete folder now includes an offline HTML handbook and nine direct management commands per installed server. Ubuntu can coordinate shutdown and optional restart for approved scheduled resets. Windows scheduled resets require a stopped server and a signed-in account. Validate recovery with disposable files before enabling either schedule.
