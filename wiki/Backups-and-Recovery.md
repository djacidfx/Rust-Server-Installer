# Backups and recovery

[← Security](Security-and-Administrators) · [Wipes →](Wipes-and-Scheduling)

> **Status:** The original Windows installer does not promise an integrated, verified automatic backup system. Backup automation and restoration are being developed and qualified.

## What to protect

At minimum, preserve the full server identity directory, including world/save data, configuration, player data, and relevant plugin/framework state. Record the Rust build, server branch, map source, and installed framework versions needed to restore the world.

## Manual backup workflow

1. Identify the exact server identity and destination.
2. Confirm enough free space on a **separate** backup destination.
3. Stop the server gracefully or use a verified game-compatible save/snapshot procedure.
4. Confirm the save operation completed before copying mutable files.
5. Copy the identity directory and any required external configuration/plugin state.
6. Label the backup with server identity, date/time, and build version.
7. Verify the archive or copy can be read.
8. Test restoration on a disposable instance.

A backup made while files are changing may be inconsistent. “The copy command returned zero” is not a restore test.

## Suggested policy

For active servers, consider daily backups plus backups before updates, wipes, map changes, and plugin upgrades. Retain multiple generations according to available storage and your community's needs. Keep at least one copy off the server's primary disk.

## Restore procedure

1. Stop the target server and disable scheduled maintenance temporarily.
2. Take a safety copy of the current state, even if damaged.
3. Verify the backup's identity, integrity, and compatibility.
4. Restore into a disposable directory or test server first.
5. Confirm configuration, world loading, and player data.
6. Restore to the intended target only after validating the result.
7. Re-enable maintenance schedules and verify the next run.

## Automation acceptance checklist

When the modern manager is released, verify it supports backup-before-wipe, backup-before-update, retention, low-disk warnings, operation locking, and failed-backup safeguards. Do not assume these protections exist in the current `WipeServer.bat`.
