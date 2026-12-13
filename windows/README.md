# Windows vanilla trial

Use a disposable Windows 11 x64 VM, a standard user, local NTFS storage, 20 GB or more free, internet and PowerShell 5.1 or later. This draft needs Windows qualification. Do not run Setup.bat or use existing live data.

1. In File Explorer, open the trusted checkout, right-click in the folder and choose Open in Terminal. Use PowerShell without administrator privileges. If policy blocks scripts, ask your administrator to review them.
2. Run `./Install-RustServer.ps1`. Press Enter for defaults. Stable is recommended. Staging is for testing. The optional owner has full control, so use only your own verified Steam64 ID. Check the summary before saying yes.
3. Files go under LocalAppData in WildCatRustServer. The installer refuses existing folders, including partial installs. An optional -InstallRoot must be a fresh direct child of LocalAppData. Supply the same path to the manager. Keep install.log and all server data private.
4. Run `./Manage-RustServer.ps1 start`. World generation can take minutes. When the ports are ready, press F1 in Rust on this PC and type `client.connect 127.0.0.1:28015`. Substitute your game port.
5. Replace start with status or logs to inspect progress. Press Ctrl+C to stop following logs. For stop and restart, follow the prompt to save and quit in the server console. The manager waits up to five minutes and never force-kills. If there is no usable console, keep the VM isolated and record the failure.
6. After stopping, use backup to create a SHA-256 checked copy of the identity under backups. It contains private RCON settings and player data. Keep the entire installation private. With the server stopped, use `./Manage-RustServer.ps1 restore -Snapshot TIMESTAMP` to verify a copy and create a safety snapshot. Review the destination and type the requested phrase to replace the whole identity. If interrupted, leave the server stopped and preserve backups, including the previous directory. For version changes see below.

For LAN access, have the PC administrator create a Windows Defender Firewall inbound port rule for UDP game and query only (defaults 28015 and 28017) on the Private profile. Keep RCON TCP 28016 local. Never disable the firewall. A timeout can leave Rust running. Check status and inspect server.log privately before retrying.

## Windows acceptance checklist

Run tests/windows.ps1 under Windows PowerShell 5.1 and PowerShell 7. In a clean VM verify runtime requirements, non-elevated NTFS ACL inheritance and access denial for a second user, folder names with spaces, existing folders and junctions, interrupted downloads and reruns. Check real Valve self-update and both branches, local RCON authentication from server.cfg, no secret in process listings or logs, game join, UDP rules, manual save/quit timing and persisted state after restart. Confirm concurrent manager invocations cannot overlap, backup file hashes match, and unrelated Rust processes are left alone. No Windows results have been established by Linux tests.

The pinned archive hash in Common.ps1 is an observed hash of Valve's HTTPS bootstrap download, not a publisher signature. If it changes, stop and review the new package before changing the pin. No Steam or Rust binaries are included.

## Updates, rollback and prerequisites

The installer checks for x64 Visual C++ runtime files. If absent, review the Microsoft installer prompt. Only approve a verified Microsoft publisher. The download is pinned from [Microsoft Visual C++ downloads](https://learn.microsoft.com/en-us/cpp/windows/latest-supported-vc-redist/) and checked with SHA-256 and Authenticode. If a restart is required, restart and rerun setup. Test both a missing and an existing runtime on clean Windows. Decline the elevation prompt once to confirm safe cancellation.

Stop the server and ensure free space for a second full installation, backups and retained versions. Use `./Manage-RustServer.ps1 update` for a managed vanilla server only. Type the exact confirmation shown. This verifies a safety copy, installs the selected branch separately, checks copied saves and keeps the old folder under previous. Use start to verify the world and local access. On failure, stop, use rollback, then start. Rollback also restores prior saves and creates another verified safety snapshot. If interrupted during directory moves, keep the server stopped. Preserve all versions. If game is missing, have an administrator verify previous/game against previous/manifest.json and move the matching folder back to game. Never delete retained copies without separate verified backups.

Run `pwsh -NoProfile -File tests/windows.ps1` from the repository root. Linux tests exercise real temporary file operations but simulate operating system checks, the server process, sockets, installer consent and game downloads. Windows still needs a real UAC, signature, ACL, console, save and quit, interrupted update and rollback walkthrough. No Windows guest was used for these tests.
