# Move a Rust server to another machine

[Home](Home) · [Server files](Server-Files-and-Identity) · [Backups](Backups-and-Recovery)

## Before moving

Record OS, Rust build/branch, identity, ports, framework, plugins, custom map URL, RCON settings, and maintenance schedule. Ensure the destination has enough **free RAM**, disk space, and network capacity. Read the [official requirements](https://wiki.facepunch.com/rust/Creating-a-server).

## Migration workflow

1. Announce downtime and prevent new joins.
2. Gracefully save and stop the source server.
3. Create a verified backup of identity, configs, plugin files/data, and external dependencies.
4. Install the same compatible Rust build and framework on the destination.
5. Restore into an **isolated test identity**, preserving file ownership and permissions.
6. Verify world state, player progress, plugin data, admin access, and startup logs.
7. Update DNS/port forwarding/firewall rules to the new host, keeping RCON restricted.
8. Test with a real client outside the destination network.
9. Switch traffic, monitor errors, and retain the source backup until the migration is proven.

## Windows ↔ Ubuntu considerations

Windows batch scripts do not run natively on Ubuntu. Linux shell launchers, executable permissions, filesystem case sensitivity, service accounts, path separators, and framework binaries require platform-specific handling. Do not copy Windows-only binaries and assume they'll work.

## Avoid accidental double hosting

Never run source and destination simultaneously with the same public identity/ports and unsynchronized player state. Keep a clear cutover and rollback plan.

## Rollback

Stop the destination, restore original network routing, start the source from its last known-good state, and notify players of any progress gap. Preserve logs and backups from both systems.
