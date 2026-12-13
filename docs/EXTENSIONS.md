# Frameworks and custom worlds

This preview supports vanilla procedural servers. Choose the size and numeric seed before starting. Use a separate new identity and verified backups for a new world. A map file and a saved world are different. Replacing a map can invalidate existing saves.

**Oxide/uMod, Carbon, RustEdit and custom maps are unavailable in this preview.** Earlier batch versions offered downloads without adequate version and integrity evidence. No framework is installed automatically. Do not use the vanilla updater on a modified installation.

- [uMod for Rust](https://umod.org/games/Rust) provides distinct Windows and Linux builds. Match the Rust protocol, branch and OS before qualification.
- [Carbon installation](https://carbonmod.gg/owners/installing-carbon) uses platform-specific packages that change server files. Updates require compatibility checks and reapplication tests on a copy.
- Plugins and extensions can run code under the server account. Require reviewed provenance, release hashes or signatures, safe archive contents, license permission and rollback tests before enabling them.
- Future custom map support needs a stable public HTTPS direct file, explicit size and digest validation, compatibility with the selected Rust build, a trusted host and a fresh world plan. A sharing page, expired token or incompatible terrain file can prevent clients from loading. Never install a DLL merely because a map mentions it.

Preserve old framework folders, configuration, maps and plugin data privately. Legacy migration is described in [Migration](MIGRATION.md).
