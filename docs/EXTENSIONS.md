# Frameworks and custom worlds

Quick Start creates a vanilla procedural server. Choose the size and numeric seed before starting. Use a separate new identity and verified backups for a new world. A map file and a saved world are different. Replacing a map can invalidate existing saves.

**In the published 2.0.0-rc.1:** on Windows the manager can install Oxide/uMod or Carbon (`framework`) from their official releases and set a custom map link (`map`). See the [Windows guide](../windows/README.md). **On Ubuntu this version sets up vanilla procedural servers only, and no platform provides RustEdit.** These Windows features have had only limited testing on a real server: Oxide/uMod and Carbon with a small test plugin, and a direct link to a copy of a procedural map. Do not add a framework by hand to a managed server.

**Linux support and installer automation are different things.** Rust dedicated servers on Linux, Ubuntu included, run Oxide/uMod and Carbon. The installer's Ubuntu automation for frameworks, plugins and custom maps is coming in 2.0.0: it is not in 2.0.0-rc.1 or any other release, and has not been qualified on a release candidate. See the [Ubuntu guide](../ubuntu/README.md).

**Before using `framework` in 2.0.0-rc.1,** copy your `game\oxide` or `game\carbon` folder somewhere safe: switching or removing a framework does not carry plugins, settings or data. See [known issues](PLATFORMS.md#known-issues-in-200-rc1). The [online handbook](https://wildcatstudio.us/rust-server-installer/handbook/) has the walkthrough.

- [uMod for Rust](https://umod.org/games/Rust) provides distinct Windows and Linux builds. Match the Rust protocol, branch and OS before qualification.
- [Carbon installation](https://carbonmod.gg/owners/installing-carbon) uses platform-specific packages that change server files. Updates require compatibility checks and reapplication tests on a copy.
- Plugins and extensions can run code under the server account. Require reviewed provenance, release hashes or signatures, safe archive contents, license permission and rollback tests before enabling them.
- A custom map needs a stable public HTTPS direct file, compatibility with the selected Rust build, a trusted host and a fresh world plan. A sharing page, expired token or incompatible terrain file can prevent clients from loading. Never install a DLL merely because a map mentions it.

Preserve old framework folders, configuration, maps and plugin data privately. Legacy migration is described in [Migration](MIGRATION.md).
