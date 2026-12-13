# Free and paid Rust plugin sources

[← Modded setup](Modded-Server-Setup) · [Install plugins →](Installing-and-Configuring-Plugins)

**These are discovery resources, not endorsements or guarantees of compatibility.** Availability, prices, licensing, and framework support change. Always verify the listing on its original publisher's site.

| Resource | Typical use | Cost model | Check before downloading |
| --- | --- | --- | --- |
| [uMod](https://umod.org/plugins) | Established Rust/Oxide plugin catalog, documentation, permissions | Many free listings; check each license | Recent updates, supported game, plugin dependencies, current framework |
| [Codefling](https://codefling.com/) | Community marketplace for Rust plugins and server resources | Free and paid listings | Author reputation, compatibility, license, updates/support |
| [Lone.Design](https://lone.design/) | Rust server assets, plugins, maps and related resources | Free and paid offerings vary | Product type, map/framework requirements, seller support |
| [Carbon](https://carbonmod.gg/) | Framework downloads, documentation, community and compatibility guidance | Framework/resource terms vary | Official installation method and compatible plugin APIs |
| [Facepunch Rust Wiki](https://wiki.facepunch.com/rust/Creating-a-server) | Official server basics and operating behavior | Free reference | Current build-specific guidance |

**Framework sources:** [uMod](https://umod.org/) and [Carbon](https://carbonmod.gg/) are starting points for their respective frameworks. Verify official download instructions there rather than relying on an installer script's older hard-coded URL.

## How to evaluate a plugin before buying or installing

1. **Compatibility:** Rust build, Oxide/uMod vs Carbon, Linux vs Windows, and any required extension.
2. **Maintenance:** Last update, issue history, changelog, and response to breaking Rust updates.
3. **Dependencies:** Other plugins, APIs, map extensions, databases, external accounts, or paid subscriptions.
4. **License:** Number of servers, resale/redistribution rules, source availability, and update eligibility.
5. **Support:** Documentation, issue channel, refund policy, and developer response expectations.
6. **Security:** Who published it? What code will execute? Does it ask for credentials, webhooks, or broad filesystem access?
7. **Performance:** Hooks, timers, database use, entity scanning, and effect on tick rate.
8. **Rollback:** Can you remove it without corrupting persistent player data?

## Free versus paid

**Free** does not automatically mean low quality. **Paid** does not guarantee quality, updates, or security. Test one plugin at a time and keep receipts/license details privately. Never redistribute paid plugin files or publish them in a public repository unless the license explicitly allows it.

## Categories worth researching

- Moderation and anti-spam
- Server announcements and rules
- Kits, starter gear, and permissions
- Economy and shops
- Teleportation and homes
- Events, NPCs, and PvE
- Raiding, building, and protection
- Map and monument enhancements
- Analytics and administration

Many categories change gameplay significantly. Publish your rules and plugin list so players know what kind of server they joined.

## Common marketplace traps

A plugin named “Rust” may target the programming language, not the game. A plugin listed for Oxide may not support Carbon. A map file is not a C# plugin. A seller's “lifetime updates” claim should be checked against the actual terms. And “works on my server” is not a compatibility matrix.

Next: [Install and configure plugins](Installing-and-Configuring-Plugins).
