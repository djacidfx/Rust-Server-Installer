# Windows installation — current published installer

[← Preparation](Requirements-and-Preparation) · [Configuration →](Server-Configuration)

## Current status

The default branch contains the original Windows `Setup.bat`. A modernized Windows installer and management interface are under development; the instructions below describe the **current published script**, not unmerged features.

## Guided first-time installation

1. Open the [repository](https://github.com/djacidfx/Rust-Server-Installer) or [releases](https://github.com/djacidfx/Rust-Server-Installer/releases) and obtain the intended version of `Setup.bat`.
2. Inspect the script, especially download endpoints, selected install directories, and destructive operations.
3. Back up any existing installation before using a directory already containing server files.
4. Open Command Prompt and launch `Setup.bat` with the permissions appropriate for your chosen directory. Do not disable security controls globally just to run it.
5. Choose a SteamCMD location (the original script suggests `C:\SteamCMD`).
6. Choose the main or staging Rust branch and an installation location (the original script suggests `C:\RustServer` or `C:\RustStagingServer`).
7. Select a supported mod framework if desired. Compatibility with current Rust versions must be verified; vanilla is the simplest first test.
8. Choose procedural or custom-map settings, server name, description, identity, ports, player count, and RCON settings.
9. Optionally enter your SteamID64 for owner access.
10. Inspect generated configuration and launchers. Replace example secrets with unique values.
11. Run `StartServer.bat`; the first world generation may take time. Watch the console for startup errors.
12. Open Rust, press **F1**, and connect locally with `client.connect localhost:28015` **only if** you kept game port 28015.
13. For external players, follow [Networking & connections](Networking-and-Connections).

## Want a modded server?

At the framework-selection step, choose Oxide/uMod or Carbon only after verifying current Rust compatibility and the framework's official download instructions. **Confirm the framework loads successfully before installing plugins.** Follow the complete [modded server installation guide](Modded-Server-Setup), [plugin sources](Plugin-Marketplaces), and [plugin installation](Installing-and-Configuring-Plugins). The original script's framework download endpoints are not guaranteed to remain current.

## Generated launchers

| File | Current purpose | Caution |
| --- | --- | --- |
| `StartServer.bat` | Starts the configured server | Inspect arguments and credential handling |
| `UpdateServer.bat` | Updates Rust and may offer mod steps | Back up first |
| `WipeServer.bat` | Manual map/blueprint wipe choices | **Destructive**; review targets and back up |
| `server/<identity>/cfg/server.cfg` | Server settings | Protect credentials |
| `server/<identity>/cfg/users.cfg` | Owner/moderator records | Verify SteamID64 |

## Re-running setup

**Do not assume the original `Setup.bat` is a safe configuration editor.** Its prompts may target an existing installation directory. The modernized re-runnable management interface is being developed. Until released, back up and inspect generated files before making changes.

## First-run acceptance

Confirm the process remains running, the console reports successful startup, a world save is created, the intended game port is reachable locally, and an actual Rust client can connect. Local startup does **not** prove public internet reachability.

## Problems?

See [Troubleshooting](Troubleshooting). Don't solve a file-permissions problem by granting Everyone full control of the entire drive.
