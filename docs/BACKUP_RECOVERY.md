# Backups and disaster recovery

Commands start with `sudo rustctl` on Ubuntu (add `--instance NAME` for a server other than the first) and are run as `./Manage-RustServer.ps1 COMMAND` on Windows. Behaviour described here comes from the platform guides ([Ubuntu](../ubuntu/README.md), [Windows](../windows/README.md)); none of it has been qualified on a real system yet. See [real-system qualification](QUALIFICATION.md).

## What a backup holds

A backup (also called a snapshot) is a SHA-256 verified copy of the server's save folder: the world, player data, the administrator list and `server.cfg`. It also records plugin files, settings and data of Oxide or Carbon, and says so. Framework program files and logs are not included. **A backup contains private data, including the RCON password and administrator list: keep it private.**

| Task | Ubuntu | Windows |
|---|---|---|
| Make a backup (server stopped) | `backup` | `backup` |
| List backups | `snapshots` | `snapshots` |
| Check one | `verify ID` | `verify -Snapshot ID` |
| Daily backup at 04:00, stopped servers only | `schedule` | `schedule` (while signed in) |
| Keep only the newest N verified backups | `retention` (3 to 9999 or off) | `config set backupkeep N` (3 to 999, 0 keeps all) |
| Copy one to another disk | `export ID DIRECTORY` | `export -Snapshot ID -Destination FOLDER` |
| Bring such a copy back | `import FOLDER` | `import -Destination EXPORTED_FOLDER` |
| Replace the live files with one | `restore ID` | `restore` and choose a timestamp |
| A whole-server copy before removing it | `archive DIRECTORY` | `archive -Destination FOLDER` |

Old backups are removed only after a new one verified, never damaged or unexpected folders, and never the one just made. Restores, wipes, updates, rollbacks and role removals make their own safety copies and do not remove anything.

## Rules to live by

1. **Test a restore before you need it.** Verify a backup, restore it on a copy of the server (`clone`), and start it.
2. **Keep one copy off the machine.** Export to an external disk. Exports keep private permissions only on file systems that support them; FAT and exFAT cannot, and you are warned. Encrypt the disk if it leaves your hands. Nothing is ever uploaded.
3. **Stop the server first** for a backup, restore, export or import. Management refuses to touch a running world.
4. **Watch free disk space.** An update needs 20 GiB free and keeps an earlier copy of the installation. `cleanup` lists and, after a typed confirmation, deletes leftovers.

## Recovery situations

### A restore was cut off (crash, power failure)

The server refuses other commands and `status` says a restore did not finish. Run `restore undo` and type the phrase it shows (`UNDO RESTORE` and the save folder name). Your files from before the restore are put back; what the restore had put in place is set aside, never deleted. It is safe to run again if it is interrupted. Then restore again if you still want to. Both platforms have this.

### An update broke the server

`rollback` returns to the earlier installation and **its saves**; saves made since the update are in `previous`, not lost. The automatic update does the same by itself when the new version does not start. See the platform guide for details of the two-move switch that a power cut can interrupt.

### A wipe was interrupted

On Windows a cut-off wipe leaves the world from before it complete beside the new one, other commands refuse until it is dealt with, and `wipe` finishes or undoes it. A wipe always makes a verified backup first, so `restore` is available on both platforms. Remove leftovers afterwards with `cleanup`.

### The settings file is damaged or missing

`config repair` restores the newest usable copy from the history or a backup after showing you every setting.

### The computer or disk is lost

1. Install the same platform and the same save folder name. Use the exported `settings.json` as a reference for the other choices; settings are never applied automatically.
2. `import` the exported folder.
3. `verify` it, stop the server, `restore` it, start it, and check the world before inviting players.

### A rented or hosted server

Use [remote maintenance](REMOTE.md). Through SSH the manager on the host does everything above. Through a Pterodactyl panel you can request a backup and list backups; downloading or restoring one is done in the panel.

## What this guide does not promise

No backup procedure replaces your own off-site copy. Restores of very large worlds, restores onto a different Rust build, and the real power-cut cases have only been tried with stand-in tests. See [qualification](QUALIFICATION.md) for what remains to be tried on real systems.
