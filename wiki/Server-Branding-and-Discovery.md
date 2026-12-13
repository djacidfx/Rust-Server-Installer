# Server branding and discovery

[Home](Home) · [Networking](Networking-and-Connections) · [Community vs Modded](Community-vs-Modded-Servers)

## Player-facing basics

Choose a truthful, recognizable hostname. Describe map size, wipe policy, gameplay rules, rates, PvE/PvP status, and contact method. Keep a consistent identity across the game browser, community channels, and website.

Facepunch's [server setup guide](https://wiki.facepunch.com/rust/Creating-a-server) documents `server.hostname`, `server.description`, `server.url`, and `server.headerimage`. Verify current image format/size requirements before uploading assets.

## Discovery checklist

- Game UDP port and query UDP port are distinct and reachable.
- Steam connectivity is working.
- The server has completed startup and is not crashing.
- Public listing is intended; private servers need a different network policy.
- Community/Modded category reflects the actual plugin behavior.
- Server metadata is accurate and does not imply official endorsement.

## Example description

```text
Friendly weekend PvE | Monthly map wipes | Vanilla gathering
Rules and support: your-community-site.example
```

Replace the sample URL with a real one. If you use kits or altered gathering, don't claim vanilla gameplay.

## Why not listed?

A working direct connection is not proof of query-port reachability. Check Steam status, query port, category, client filters, server version, and public/private network restrictions. See [networking](Networking-and-Connections).

## Player trust

Post the wipe schedule, plugin list, moderation policy, donation policy, and a way to report problems. Don't promise 24/7 uptime on a machine you turn off to play other games.
