# Ubuntu installation — development track

[← Preparation](Requirements-and-Preparation) · [Configuration →](Server-Configuration)

> **Not yet documented as a published release.** The default-branch README currently identifies the shipped installer as Windows-only. Ubuntu support is under active implementation and live qualification. These are preparation and verification steps, **not invented commands for an unmerged CLI**.

## Prepare the host

1. Use a supported Ubuntu release and update its security packages through your normal maintenance process.
2. Create a dedicated, non-root account for the Rust server process where the installer supports it.
3. Ensure sufficient disk space for SteamCMD, Rust binaries, world saves, logs, and backups.
4. Confirm outbound network access to Steam distribution endpoints.
5. Identify the server's intended game/query ports and check for conflicts.
6. If hosting remotely, establish a safe administrative access method before modifying firewall rules.
7. Choose backup storage and retention; test restoring a disposable world.

## Installation qualification checklist

Once an Ubuntu release is published, the documented installer should:

- Check prerequisites and obtain explicit consent before installing system packages.
- Download and verify SteamCMD and Rust Dedicated Server.
- Configure a persistent server identity and permissions.
- Generate usable start/stop/update/backup/wipe entry points.
- Support safe startup/shutdown and preserve world saves across updates.
- Provide an optional managed service, without uncontrolled restart loops.
- Keep credentials out of world-readable files, logs, and command output.
- Clearly distinguish manual wipes from scheduled automation.
- Offer an offline-readable administrator handbook.

## Modded servers on Ubuntu

Oxide/uMod and Carbon require compatible Linux framework builds and correct server file permissions. The upcoming installer is intended to guide framework selection, but its final CLI and behavior have not been released. For now, use the framework publisher's current Linux instructions and verify framework initialization in the logs before adding plugins. See [modded setup](Modded-Server-Setup), [plugin sources](Plugin-Marketplaces), and [plugin installation](Installing-and-Configuring-Plugins).

## Headless servers

A headless machine has no graphical browser. Documentation and optional support links must remain accessible as plain paths/URLs. Do not require desktop packages solely to run the server.

## Firewall and router caution

Do not assume opening a host firewall port also configures an upstream router or cloud firewall. Follow [Networking & connections](Networking-and-Connections) and validate from an independent client.

## Verification after installation

Check the installed build, process ownership, log output, world-save creation, graceful stop/save behavior, service restart policy, backup restoration, and real client connectivity. If the script reports success but no world is saved, it is not done—it's just confident.

See [Updates & maintenance](Updates-and-Maintenance) for a safe maintenance workflow.
