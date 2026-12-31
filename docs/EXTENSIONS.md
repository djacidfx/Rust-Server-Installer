# Frameworks and custom worlds

Quick Start creates a vanilla procedural server. Choose the size and numeric seed before starting. Use a separate new identity and verified backups for a new world. A map file and a saved world are different. Replacing a map can invalidate existing saves.

**Since 2.0.0-rc.2** the manager on both platforms can install Oxide/uMod or Carbon (`framework`) from their official releases, list, disable and enable plugins (`plugins`), and set a custom map link (`map`). No platform provides RustEdit. On both platforms I tried installing and switching Oxide/uMod and Carbon, managing an Oxide plugin and updating and rolling back the game with either framework on real servers in disposable virtual machines (see the [test history](TEST_HISTORY.md)). I did not verify plugins with real players or third-party plugins in those trials. A direct custom map link was tried on an earlier test build. rc.1 had limited testing on Windows only, with a small test plugin and a direct link to a copy of a procedural map. Do not add a framework by hand to a managed server. See the [Windows guide](../windows/README.md) and [Ubuntu guide](../ubuntu/README.md). Nothing in the 2.0.1 or 2.1.0 versions has been tried on a real system.

**Linux Rust servers, Ubuntu included, run Oxide/uMod and Carbon.** For choosing and using plugins see the [modding guide](https://wildcatstudio.us/rust-server-installer/#modding) and [first-plugin walkthrough](https://wildcatstudio.us/rust-server-installer/handbook/#mod-start).

**If you still use 2.0.0-rc.1,** copy your `game\oxide` or `game\carbon` folder somewhere safe before `framework`: it does not carry plugins, settings or data there. See [known issues](PLATFORMS.md#known-issues-in-200-rc1).

- [uMod for Rust](https://umod.org/games/Rust) provides distinct Windows and Linux builds. Match the Rust protocol, branch and OS before qualification.
- [Carbon installation](https://carbonmod.gg/owners/installing-carbon) uses platform-specific packages that change server files. Updates require compatibility checks and reapplication tests on a copy.
- Plugins and extensions can run code under the server account. Require reviewed provenance, release hashes or signatures, safe archive contents, license permission and rollback tests before enabling them.
- A custom map needs a stable public HTTPS direct file, compatibility with the selected Rust build, a trusted host and a fresh world plan. A sharing page, expired token or incompatible terrain file can prevent clients from loading. Never install a DLL merely because a map mentions it.

Preserve old framework folders, configuration, maps and plugin data privately. Legacy migration is described in [Migration](MIGRATION.md).
