# Community versus Modded: choose the right server category

[Home](Home) · [Modded setup](Modded-Server-Setup) · [Plugin sources](Plugin-Marketplaces)

**This is a policy-sensitive topic.** The authoritative rules are [Facepunch's community server plugin guidelines](https://support.facepunchstudios.com/hc/en-us/articles/360009062817-Guidelines-for-community-servers-using-plugins-mods). Check the live policy whenever you add or update plugins.

## The practical distinction

**Community** servers may use certain administrative plugins that do not change normal gameplay or the player interface. **Modded** servers are appropriate when plugins modify gameplay, gathering, spawns, smelting, kits, shops, or player-facing UI. Installing a framework alone is not the only question: what the plugins *do* matters.

| Change | Typical classification guidance |
| --- | --- |
| Admin logging, moderation and anti-cheat assistance | May remain Community when complying with current restrictions |
| Chat moderation, colored names, queue bypass | Explicitly addressed as allowed in current guidelines |
| Vanilla console variables | Generally allowed, subject to current policy |
| Custom maps | May remain Community, provided related mods comply |
| Increased gathering, custom kits, altered smelting | **Modded** |
| Player-facing UI panels or altered interface | **Modded** |
| Gameplay-changing NPC, economy or shop plugins | **Modded** |

These examples are a summary, not a substitute for Facepunch's current text. Edge cases require reading the original policy. The wrong listing is not fixed by adding “mostly vanilla” to the description.

## Before enabling a plugin

1. Read its full feature list, not only its title.
2. Identify whether it changes gameplay or creates/modifies UI.
3. Check current Facepunch guidance.
4. If the change requires Modded, configure and verify the correct listing.
5. Recheck after updates: a previously harmless plugin may gain new features.

## Transparency

Tell players whether the server is vanilla, lightly administered Community, or Modded. Publish gathering multipliers, kits, economy, raid rules, and wipe policy. Avoid claims of “vanilla” when gameplay has been changed.

**Sources:** [Facepunch policy](https://support.facepunchstudios.com/hc/en-us/articles/360009062817-Guidelines-for-community-servers-using-plugins-mods) · [Rust server setup](https://wiki.facepunch.com/rust/Creating-a-server).
