# Wipes and scheduling

[← Backups](Backups-and-Recovery) · [Updates →](Updates-and-Maintenance)

## Know what you are deleting

**Map wipe:** Resets selected world/map save data. **Blueprint wipe:** Resets learned blueprint progress where supported. **Combined wipe:** Both. The exact files and behavior depend on server version, identity, and mod state. Never guess a deletion glob.

## Current vs planned functionality

The original Windows installer generates `WipeServer.bat` with manual wipe choices. **Automated wipe scheduling is a planned capability of the next-generation manager**, not a verified feature of the published script.

## Safe manual wipe

1. Announce maintenance to players.
2. Confirm the **correct server identity** and intended wipe type.
3. Record world seed/size, branch, and build.
4. Stop the server gracefully and verify a fresh save.
5. Create and verify a backup.
6. Inspect the wipe operation's exact target files; avoid broad wildcards.
7. Perform the selected wipe once.
8. Restart, verify world generation and admin access, and confirm player connections.
9. Log what was removed and where the backup lives.

## In-game wipe timer versus actual wipe execution

Facepunch's [wipe timer](https://wiki.facepunch.com/rust/server-wipe-timer) tracks the announced wipe date and drives some in-game event timing. **It does not itself safely stop the server, create backups, delete the intended world files, or restart the server.** See [tags and wipe timer](Server-Tags-and-Wipe-Timer) for `PrintWipe` verification. Actual automated deletion remains a separate, opt-in manager feature under development.

## Scheduling design (in development)

The requested manager is intended to support no automatic wipes, weekly, biweekly, monthly, and custom schedules; map-only, blueprint-only, and combined wipes; selected time zone; advance notifications where supported; backup-before-wipe; and post-wipe restart.

**Automatic wipes must be opt-in.** Once explicitly authorized, unattended execution must not wait for a console prompt. If a required backup fails, destructive maintenance should stop unless the owner has knowingly selected a different policy.

## Forced wipes

Rust's official update/wipe requirements are distinct from an administrator's chosen schedule. Do not hard-code a universal forced-wipe date or assume all forced wipes include blueprints. Check current [Facepunch server guidance](https://wiki.facepunch.com/rust/Creating-a-server) and release information.

## Scheduling edge cases

A robust scheduler needs to handle daylight-saving changes, a server powered off at the scheduled time, duplicate triggers, overlapping backups/updates, and a previously failed wipe. It must not execute multiple missed destructive jobs automatically on reboot.

## Before enabling unattended wipes

Test on a disposable identity, confirm backup restoration, inspect task/service permissions, verify the next scheduled time, and check that an unexpected restart cannot trigger a second wipe. Your players will notice.
