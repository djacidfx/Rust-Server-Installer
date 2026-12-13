# Networking and connections

[← Configuration](Server-Configuration) · [Security →](Security-and-Administrators)

## Local test first

1. Start the Rust dedicated server.
2. Wait for world generation and server initialization.
3. On the same host, open Rust and press **F1**.
4. If your game port is 28015, run `client.connect localhost:28015`.
5. If it fails, inspect server logs and confirm the process is listening on the expected address/port.

## LAN connections

Use the host's LAN address and configured game port. Example: `client.connect 192.168.1.50:28015` (replace the sample address). Confirm the host firewall allows the required inbound traffic.

## Public connections

Public hosting may require three independent layers: host firewall rules, router port forwarding, and ISP/cloud connectivity. Configure only the ports and protocols required by your verified Rust build and selected features. Game, query, and RCON ports are **not interchangeable**.

### Why port forwarding sometimes fails

- The server is listening on a different port or address.
- Another process already owns the port.
- The router forwards to the wrong LAN address.
- A host or cloud firewall blocks inbound traffic.
- Your ISP uses **CGNAT**, preventing ordinary inbound forwarding.
- You tested from inside the same LAN and your router does not support hairpin NAT.

Use a client outside your network to verify public reachability. A green installer checkmark cannot negotiate with your ISP.

## RCON exposure

Never expose RCON indiscriminately. Use a strong password, restrict access to trusted addresses or a private management network, and avoid publishing credentials in launch commands or logs.

## Server browser visibility

A server accepting direct connections is not necessarily discoverable in the public browser. Query-port configuration, Steam connectivity, and current Rust behavior matter. Validate using current official guidance and the live server logs.

For deeper diagnosis see [Troubleshooting](Troubleshooting).
