# RCON: secure remote administration

[Home](Home) · [Security](Security-and-Administrators) · [Console reference](Server-Console-Reference)

**RCON is remote administrative access. Treat it like a privileged account, not a public game port.**

## What RCON does

Rust supports remote console connections for commands, moderation, and monitoring. Facepunch documents `rcon.port` (TCP), `rcon.password`, and `rcon.web 1` in [its server guide](https://wiki.facepunch.com/rust/Creating-a-server). Use a client compatible with the chosen protocol. Do not assume RCON is encrypted end-to-end simply because it is called “web.”

## Safe configuration

1. Decide if remote administration is needed. If not, keep it disabled or unreachable.
2. Generate a long unique password; do not use tutorial examples.
3. Choose a distinct RCON TCP port and avoid conflicts with game/query UDP ports.
4. Prefer a private VPN or a management-only network. Otherwise restrict RCON TCP inbound to specific trusted IPs.
5. Follow the installed Rust build's supported method for supplying the password. **Do not commit it to Git, expose it in screenshots, or place it in a world-readable config file.** Command-line arguments can be visible to local process inspection.
6. Start the server, check logs, and connect from a trusted client. Confirm authentication and a harmless read-only command before any destructive command.
7. Record how to revoke access and rotate the password.

## Sample settings — placeholders only

```text
+rcon.port 28016 +rcon.web 1
```

The password is intentionally **not** included in this example. Supply it using the secure method supported by the released installer or your chosen process manager; verify that method actually works before exposing RCON.

## Common failures

**Connection refused:** Server not listening, wrong port, or host firewall. **Timeout:** Routing, NAT, or firewall. **Authentication failed:** Wrong password or protocol mismatch. **Connected but commands fail:** Permissions, wrong command syntax, or unsupported client.

## Incident response

If a password leaks, restrict the port immediately, rotate credentials, inspect command logs, review admin grants, and consider a restore if malicious changes occurred. Do not post leaked credentials in a bug report “so the developer can reproduce it.”

[Official server documentation](https://wiki.facepunch.com/rust/Creating-a-server).
