# Server configuration

[← Installation](Windows-Installation) · [Networking →](Networking-and-Connections)

## Essential settings

| Setting | What it controls | Guidance |
| --- | --- | --- |
| Hostname | Name players see | Descriptive, short, no misleading claims |
| Description | Server rules and identity | Include wipe policy and community contact |
| Identity | World/config directory namespace | Keep stable; changing it may appear to reset progress |
| Seed | Procedural world generation | Record before changing |
| World size | Map scale | Match available RAM/CPU |
| Max players | Concurrent population cap | Start conservatively |
| Game port | Player connection | Avoid collisions |
| Query port | Server discovery | Confirm current Rust behavior and firewall rules |
| RCON | Remote administration | Use a strong secret and restricted access |

The original Windows installer prompts for many of these values and writes `server/<identity>/cfg/server.cfg`. Verify actual generated content before treating it as authoritative.

## Safe change procedure

1. Record current values and make a verified backup.
2. Stop the server gracefully and confirm a fresh save when the change requires shutdown.
3. Change **one category** of settings at a time.
4. Preserve the identity directory unless intentionally starting a new world.
5. Restart and inspect logs for invalid parameters.
6. Connect with a client and confirm the expected hostname, world, and permissions.
7. Roll back from the recorded configuration if the change fails.

## Procedural vs custom maps

Procedural maps use a seed and world size. Custom maps may require a compatible map URL and extension/framework depending on the server build. Verify the map download and compatibility before switching a production server. Changing the world source can invalidate existing saves.

## Multiple servers

Assign each instance a distinct identity, installation directory or carefully isolated state, ports, logs, backup policy, and wipe policy. The new unified multi-server manager is a development objective, not a current published guarantee.

## Configuration safety

Avoid placing passwords in public scripts, screenshots, issue reports, or source control. Treat RCON as privileged access. The current script's generated launchers should be reviewed before production use.
