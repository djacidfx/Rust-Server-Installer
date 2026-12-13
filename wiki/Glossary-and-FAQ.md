# Rust server glossary and frequently asked questions

[Home](Home) · [First server](First-Server-Walkthrough) · [Troubleshooting](Troubleshooting)

## Glossary

**SteamCMD:** Valve's command-line tool for obtaining Steam server content. **App 258550:** Rust Dedicated Server. **Identity:** Namespace for world/configuration state. **Seed:** Procedural map generation input. **World size:** Procedural map dimensions. **Game port:** UDP port used by clients. **Query port:** Separate UDP port for discovery. **RCON:** Remote administrative console, typically TCP. **Oxide/uMod:** Rust plugin framework. **Carbon:** Alternative Rust mod framework. **Plugin:** Server-side code adding or changing functionality. **Map wipe:** Reset of selected world-save data. **Blueprint wipe:** Reset of learned blueprints. **CGNAT:** ISP network translation that often blocks inbound home hosting. **Rust+:** Companion app/server integration. **SteamID64:** Long numerical Steam account identifier used in admin grants.

## FAQ

**Do I need to own Rust to download the dedicated server?** SteamCMD supports anonymous dedicated-server downloads; playing as a client requires the game.

**Can I host on the same PC I play on?** Yes for testing if resources allow; performance and uptime may suffer.

**Can friends connect without port forwarding?** On the same LAN, usually. Across the internet, you need working inbound connectivity or a suitable alternative hosting/network arrangement.

**Is a plugin framework the same as a modded listing?** No. The plugin's actual effect on gameplay and current Facepunch rules determine classification.

**Will a map wipe also wipe blueprints?** Not necessarily. Treat them as separate operations and back up both.

**Does the in-game wipe timer wipe the server automatically?** No; configure a separate tested maintenance operation.

**Will a server update preserve my world?** It should not be treated as a backup guarantee. Save and back up first.

**Can I copy a Windows installation to Ubuntu?** Preserve world/configuration/plugin data, but use Linux-compatible binaries, scripts and permissions.

**Where do I get plugins?** Start with [plugin marketplaces](Plugin-Marketplaces); verify compatibility, licensing and publisher reputation.

**How do I recover after deleting the wrong files?** Stop writes and scheduled tasks, preserve evidence, then restore a verified backup. See [recovery](Backups-and-Recovery).

**Why isn't my server listed?** Check Steam connectivity, game/query ports, server tags, listing category, firewall and client filters.

**Can I use this handbook without the WildCat Studio installer?** Yes. General procedures apply to self-hosted Rust servers; installer-specific behavior is labeled separately.

**Where are the authoritative references?** [Facepunch Rust Wiki](https://wiki.facepunch.com/rust/) and each framework/plugin publisher's current documentation.
