# Moving from a batch installation

Keep the old server intact. The new launcher starts a separate wizard and never imports a server automatically. The standalone Setup.bat from the original 2023 release is retired and unsupported, and it behaves differently. Do not use its generated update or wipe scripts on the new installation.

1. Before migration, keep players offline, use the old server console to run `server.save`, wait for confirmation and run `quit`. Confirm RustDedicated has exited.
2. Keep two private copies of the entire existing installation, including the server identity, configuration, plugin files and custom maps. Compare file counts and SHA-256 hashes and test one copy on an isolated machine. The old launcher may contain an administration password. Keep it private and retire that password.
3. Record the existing branch, world size, seed, map source, identity, game and query ports, owners and moderators. Verify the Steam64 IDs. Keep the old directory separate.
4. Use a new, empty location. Choose Advanced and match the intended vanilla settings. Decline the initial launch. Recreate only authorized roles. Do not copy old batch files, command lines, secrets or plugins into the new folder.
5. The installer starts a new world. It cannot import legacy saves or convert modded worlds. If preserving the existing world is mandatory, keep running the old installation in isolation until a migration has been tested on a copy. Never use Restore on arbitrary folders.
6. Test local join, roles, saves and restart before changing any network rules. To revert, stop the new installation and return to the unchanged, verified earlier copy. Never run two servers on the same ports.
