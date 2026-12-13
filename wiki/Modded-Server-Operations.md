# Operating a modded Rust server

[← Setup](Modded-Server-Setup) · [Backups](Backups-and-Recovery) · [Wipes](Wipes-and-Scheduling)

## Daily operations

- Confirm the Rust process is running and players can connect.
- Inspect server and framework logs for new exceptions, repeated plugin errors, and update notices.
- Check free disk space, backup results, and available memory.
- Review moderation reports and abnormal player activity.
- Check the server's scheduled maintenance and announced wipe policy.

## Before every Rust update

1. Announce maintenance and stop accepting new players if supported.
2. Gracefully save and stop the server.
3. Create and verify a backup of world, configuration, plugins, and plugin data.
4. Read Rust update notes and framework compatibility notices.
5. Update the base Rust server.
6. Update the mod framework using its **official** current installation process.
7. Update plugins in controlled batches, starting with critical dependencies.
8. Inspect logs, validate permissions, and test client login.
9. Roll back only using a verified compatible backup and version plan.

## Performance and capacity

Map size, entity count, player population, NPC/event plugins, timers, and frequent file/database operations all affect performance. Record a vanilla baseline before installing plugins. Track memory, CPU, server frame/tick behavior, disk latency, and log error volume. Disable suspected plugins **one at a time** on a test server.

## Modded wipes

A world wipe does not necessarily reset plugin economies, homes, kits, or progression. Plugin data may live outside the world-save files. Decide what should reset, consult each plugin's documentation, and include those data paths in backup and wipe plans. A wipe script that deletes the world but leaves a million imaginary coins is not a balanced economy.

## Community transparency

Publish rules, plugin features, wipe frequency, whether blueprints persist, expected restarts, and a way to report problems. Distinguish PvE, PvP, boosted gathering, kits, teleportation, and pay-to-win mechanics clearly.

## Disaster recovery rehearsal

Test restoring a full modded server into a disposable instance: Rust build, framework, plugin binaries/source, config, data, identity, world, and permissions. A world save alone may not reproduce a functioning modded server.

## Further reading

[Plugin marketplaces](Plugin-Marketplaces) · [Plugin installation](Installing-and-Configuring-Plugins) · [Permissions](Plugin-Permissions-and-Commands) · [Updates](Updates-and-Maintenance) · [Troubleshooting](Troubleshooting).
