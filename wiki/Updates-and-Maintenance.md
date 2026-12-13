# Updates and maintenance

[← Wipes](Wipes-and-Scheduling) · [Troubleshooting →](Troubleshooting)

## Current update workflow

The original Windows installer generates `UpdateServer.bat` to invoke SteamCMD for Rust Dedicated Server app **258550** and may include mod-framework steps depending on selection. Review the generated script and test with a disposable server first.

## Safe maintenance sequence

1. Announce downtime.
2. Record the current build and configuration.
3. Stop the server gracefully; verify the latest world save.
4. Create and verify a restorable backup.
5. Update Rust through SteamCMD using the intended release/staging branch.
6. Validate installed files and build version.
7. Check mod framework and plugin compatibility **before** enabling them.
8. Start the server and inspect logs for errors.
9. Verify the world, permissions, and client connectivity.
10. If broken, stop and restore a known-good backup using the documented rollback plan.

## What not to do

- Do not update live files while a destructive wipe or restore is running.
- Do not assume a successful SteamCMD exit means plugins are compatible.
- Do not delete old backups until the updated server has been validated.
- Do not silently change from main to staging.
- Do not run the game process as SYSTEM/root merely because a test agent happens to have that identity.

## Scheduled maintenance

Automatic updates, service restarts, backup retention, and maintenance locks are development goals. Verify the exact released behavior before enabling unattended jobs.

## Weekly checklist

Check free disk space, backups, scheduled maintenance status, logs, mod compatibility, server build, firewall exposure, and player reports. Once a month, perform a disposable restore test. Yes, actually restore it.
