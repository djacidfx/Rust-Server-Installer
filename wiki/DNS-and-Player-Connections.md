# Custom domain names, DNS, and player connections

[Home](Home) · [Networking](Networking-and-Connections) · [Branding](Server-Branding-and-Discovery)

A memorable domain helps players find your server after an IP change. DNS does **not** open firewall ports, bypass CGNAT, or make an offline server reachable.

## Recommended DNS records

Facepunch documents an **A** record pointing to your public IPv4 address and a **SRV** record using service `_rust`, protocol `_udp`, and your actual game port. The exact DNS control-panel fields differ by provider.

**Illustrative only:**

```text
play.example.invalid.                 A    203.0.113.10
_rust._udp.play.example.invalid.   SRV    0 5 28015 play.example.invalid.
```

The example IP and domain are documentation-only and will not connect to a real server. Replace both with your own values. Do not create multiple competing SRV entries for the same server name.

## Verify

1. Confirm the A record resolves to the correct public IP.
2. Confirm the SRV record advertises the **game UDP** port, not the query or RCON port.
3. Check DNS propagation and TTL.
4. Test actual game connectivity from a different network.
5. Confirm the server query UDP port is also reachable if public discovery is intended.

Facepunch also documents `server.favoritesEndpoint` for using the DNS name when players favorite a server. Set it to the **A-record hostname**, not `_rust._udp...`, and confirm behavior with the current server build.

[Official Facepunch DNS guide](https://wiki.facepunch.com/rust/dns-records).
