# Server files, identity, and what not to delete

[Home](Home) · [Backups](Backups-and-Recovery) · [Wipes](Wipes-and-Scheduling)

Rust server files have different purposes. Some can be re-downloaded; some contain your players' progress. Learn the difference **before** deleting anything.

## Typical layout (illustrative)

```text
RustServer/
  RustDedicated[.exe]             # Dedicated server executable
  server/
    myidentity/
      cfg/
        server.cfg                # Configuration
        users.cfg                 # Admin/moderator records
      [world saves and player data]
  oxide/                          # Only if Oxide installed; layout may vary
    plugins/
    config/
    data/
    logs/
```

Your actual installation may differ by OS, Rust version, framework, and hosting provider. Inspect it before running scripts.

## Rust+ identity and player pairing

The `companion.id` file is important Rust+ server identity state. Preserve it in backups, do not publish it, and do not reuse it on multiple live servers. Also preserve related player pairing/token state. See [Rust+ companion](Rust-Plus-and-Companion) and [Facepunch's server files guide](https://wiki.facepunch.com/rust/Getting-Started_w-Server).

## Critical concepts

**Server identity:** The `server/<identity>/` namespace. Changing the identity can make the server appear to have started fresh even when old saves still exist under the previous identity.

**World save:** Map state, structures, and entities; preserve before updates and wipes. **Player data/blueprints:** May persist separately from world data; a map wipe is not necessarily a blueprint wipe. **Framework/plugin data:** Economies, homes, permissions, kits, and other plugin state may live outside the world directory.

**Generated binaries:** SteamCMD may restore these, but an update can change compatibility with frameworks. Never assume reinstalling binaries will restore a deleted world.

## What a backup must contain

- Identity directory, including world and player data.
- Server configuration and owner/moderator records.
- Framework files and versions needed to reproduce the environment.
- Plugin files, configs, and persistent data.
- Custom map source and URL/configuration.
- Installer configuration, maintenance schedules, and secrets **stored securely**.

## Safe inspection

Before deletion, record exact paths and file sizes, confirm which server identity is running, and take a verified copy. Avoid wildcard deletion based on a tutorial that assumes a different version or directory layout.

## Migration note

Moving to a new host requires compatible Rust/framework builds, identity preservation, file permissions, ports, and a full restore test. See [migration](Server-Migration).

[Official Rust server reference](https://wiki.facepunch.com/rust/Creating-a-server).
