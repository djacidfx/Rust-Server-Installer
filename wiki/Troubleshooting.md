# Troubleshooting

[← Maintenance](Updates-and-Maintenance) · [Home](Home)

## SteamCMD download fails

Check outbound network access, disk space, destination permissions, Steam distribution availability, and the exact failing URL/status. Avoid bypassing TLS verification. Retry only after identifying the cause.

## Server starts then exits

Inspect the first error in the console/log, verify executable files and permissions, check available memory and disk space, and confirm that configuration arguments are valid. World generation can take time; distinguish a slow start from a crash.

## Players cannot connect

First test `client.connect localhost:28015` **if using port 28015**. Then test from the LAN, then from an external network. Verify host firewall, router forwarding, CGNAT, game/query port settings, and whether the process is actually listening.

## Server not listed publicly

Direct connectivity and server-browser visibility are separate. Confirm Steam connectivity, query-port configuration, and current Rust requirements. Do not open RCON to the entire internet in an attempt to fix discovery.

## Wipe or update lost a world

Stop immediately, preserve logs and current files, disable scheduled tasks, and restore a verified backup to a disposable instance first. If no backup exists, avoid additional writes while assessing recovery options.

## Backups fail

Check destination capacity, permissions, file locks, save consistency, and retention settings. Never let a scheduled destructive wipe continue simply because backup verification was skipped.

## Windows PowerShell restrictions

The modernized Windows implementation must respect execution policies and signing requirements. Do not change machine-wide execution policy as a quick fix; use supported launchers and documented permissions.

## Ubuntu service won't start

Inspect service status and journal output, process ownership, working directory, executable permissions, ports, and configuration. Do not change ownership of the entire filesystem or run the game as root.

## Reporting a bug

[Open an issue](https://github.com/djacidfx/Rust-Server-Installer/issues) with:

- Windows/Ubuntu version and architecture.
- Installer version, branch, and commit if known.
- Main or staging Rust branch.
- Vanilla/Oxide/Carbon selection.
- Expected vs actual behavior and reproduction steps.
- Relevant **sanitized** logs and exit codes.

Remove RCON passwords, access tokens, Steam credentials, and private addresses. Screenshots of secrets are still secrets, just with better lighting.
