# Modded Rust server: first installation, start to finish

[← Home](Home) · [Plugin sources →](Plugin-Marketplaces) · [Plugin installation →](Installing-and-Configuring-Plugins)

> **Status:** The original Windows `Setup.bat` offers Oxide/uMod and Carbon selections. Those downloads and compatibility paths must be verified against the installed Rust build. The replacement Windows/Ubuntu wizard is **under development**, so prompts and paths may differ from this guide. Do not assume every plugin or framework is compatible.

## Community or Modded listing?

Before installing gameplay-changing plugins, read [Facepunch's server classification policy](Community-vs-Modded-Servers). Administrative-only plugins may be permitted under Community, but gathering changes, kits, and player-facing UI generally require Modded. Do not assume choosing a framework automatically settles your listing obligations.

## 1. Decide what you are building

**Vanilla:** No plugin framework. Best for your first server and for establishing a baseline.  
**Oxide/uMod:** A plugin framework with a large existing Rust plugin ecosystem. Plugins commonly use C# source files.  
**Carbon:** An alternative framework with its own compatibility, extension, and administration capabilities. Verify each plugin and extension against the framework version you actually install.

**Choose one framework for a given installation unless official compatibility instructions explicitly support a different arrangement.** Do not drop both frameworks' runtime files into one folder and hope they negotiate custody of the server.

## 2. Before you run setup

1. Check [requirements](Requirements-and-Preparation), [networking](Networking-and-Connections), and [security](Security-and-Administrators).
2. Choose a **new empty installation directory** and a unique server identity. If converting an existing server, back up its entire identity and configuration first.
3. Record your intended Rust branch (main or staging), game/query ports, map seed/size, player cap, and admin SteamID64.
4. Check whether your preferred plugins support your chosen framework and current Rust build. Do this **before buying** anything.
5. Have a separate backup location ready. Leave RCON disabled unless you can configure it securely.

## 3. Windows: use the current installer

1. Download and inspect `Setup.bat` from the [repository](https://github.com/djacidfx/Rust-Server-Installer).
2. Run it in a suitable Windows Command Prompt.
3. Select SteamCMD and Rust installation locations, then **main** or **staging**. Main is generally the sensible first choice; staging compatibility may lag.
4. At the framework selection step, choose **Oxide/uMod** or **Carbon**, only after checking the current download and compatibility information from its official site.
5. Complete server name, identity, map, ports, player count, optional administrator ID, and RCON questions.
6. Before launching, inspect `StartServer.bat`, `UpdateServer.bat`, `WipeServer.bat`, and `server/<identity>/cfg/server.cfg`. Protect secrets and correct invalid values.
7. Start with `StartServer.bat` and inspect console output for the framework's initialization messages. If the framework did not load, **stop**—a vanilla Rust process starting is not proof that your modded server works.
8. Verify that the framework's expected plugin/configuration directories were created. See [plugin installation](Installing-and-Configuring-Plugins).
9. Install **one small, trusted plugin**, start/reload it using the framework's documented command, and confirm it works.
10. Test with a real Rust client, then take a known-good backup before adding more plugins.

**Important:** The original script is not a guaranteed dependency repair tool, secure secret manager, or safe re-runnable manager. Do not rerun it over a live server without backups.

## 4. Ubuntu: development installer or manual framework workflow

The Ubuntu wizard is not yet a published stable release. When it becomes available, use its documented framework-selection screen, inspect the chosen download URL/version, and verify that its generated launchers load the framework. Until then, a knowledgeable administrator can install Rust Dedicated Server via the [official SteamCMD instructions](https://developer.valvesoftware.com/wiki/SteamCMD) and follow the framework publisher's **current Linux installation instructions**. Avoid blindly copying Windows binaries or undocumented commands.

For a headless host: use a dedicated unprivileged service account, verify file ownership, keep framework/config files readable only by appropriate users, and use service logs to confirm startup.

## 5. Convert an existing vanilla server

1. Schedule downtime and notify players.
2. Record the Rust build, server identity, map source, and plugins (if any).
3. Gracefully stop and verify a world save.
4. Make a **verified** backup of the full identity directory and server configuration.
5. Install the chosen framework following its official current instructions, without deleting the identity directory.
6. Start and verify the existing world loads and framework initialization succeeds.
7. Add plugins individually; check dependencies and configuration.
8. Test owner permissions and client login; if anything fails, restore your backup.

## 6. First plugin recommendations

Start with an administrator quality-of-life plugin, a basic welcome/message plugin, or a permission/role utility **only if it is maintained and compatible**. Avoid installing a large economy, kits, teleportation, and raid-protection stack simultaneously: diagnosing twenty failures at once is a hobby nobody asked for.

## 7. Completion checklist

- [ ] Correct server build and branch.
- [ ] Selected framework reports successful initialization.
- [ ] Correct identity/world loaded; existing data preserved if converting.
- [ ] Plugin directory exists and one test plugin loads without errors.
- [ ] Owner SteamID64 works; no unnecessary global permissions.
- [ ] RCON protected or disabled.
- [ ] Game client connects; public connectivity tested separately if needed.
- [ ] Backup created **and restore-tested**.
- [ ] Update and plugin compatibility plan recorded.

Continue with [plugin sources](Plugin-Marketplaces), [plugin installation](Installing-and-Configuring-Plugins), and [permissions](Plugin-Permissions-and-Commands).
