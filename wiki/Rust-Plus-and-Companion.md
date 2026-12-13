# Rust+ companion app: pairing, connectivity and recovery

[Home](Home) · [Networking](Networking-and-Connections) · [Server files](Server-Files-and-Identity)

Rust+ connects players' companion apps to a Rust server for supported notifications and interactions. It uses a **separate companion service**, not the game UDP port or the RCON port. Follow [Facepunch's Rust+ server guide](https://wiki.facepunch.com/rust/rust-companion-server) for current configuration and diagnostics.

## Before enabling

1. Start with a working, client-connectable server and current Rust build.
2. Confirm the companion port configured for your server is available and reachable as required by your hosting environment.
3. Check host and upstream firewall rules separately. Avoid exposing unrelated administrative services.
4. Pair a test account using the current Rust game/app workflow.
5. Test notifications and reconnect behavior, including after a controlled restart.

## The critical companion.id file

Facepunch explicitly warns that `companion.id` identifies a server to Rust+. **Include it in backups; never share it, duplicate it between live servers, or delete it casually.** Changing it can force players to pair again and disrupt notification permissions. Protect player tokens and related files as sensitive state.

## Troubleshooting

**Cannot pair:** Check companion port, service startup, host firewall, upstream NAT, and app/game version. **Worked before migration:** Verify the original `companion.id` was restored to the correct identity and the service is reachable. **Multiple servers behave strangely:** Ensure each has its own identity and companion configuration.

**Security:** Never publish pairing tokens, companion identity files, or private connection details in bug reports. [Official reference](https://wiki.facepunch.com/rust/rust-companion-server).
