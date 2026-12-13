# Rust server console — essential command reference

[Home](Home) · [RCON](RCON-and-Remote-Administration) · [Security](Security-and-Administrators)

**Where commands go:** A trusted interactive Rust server console or authenticated RCON session. Do **not** type these into Windows Command Prompt, Bash, or the in-game client F1 console unless a particular command is explicitly supported there.

| Command | Purpose | Caution |
| --- | --- | --- |
| `status` | Inspect current players/server status | Availability/output may vary |
| `server.save` | Request a world save | Verify save completion in logs |
| `ownerid <SteamID64> "Name"` | Grant owner | Requires valid 17-digit ID |
| `moderatorid <SteamID64> "Name"` | Grant moderator | Use least privilege |
| `writecfg` | Persist supported configuration/admin changes | Verify file and restart behavior |
| `kick <player> "reason"` | Disconnect player | Identify the correct player |
| `ban <player> "reason"` | Ban player | Verify identifier and appeal policy |
| `find <term>` | Discover matching variables/commands | Check command help for exact syntax |
| `quit` | Stop server | Confirm save behavior and use managed graceful stop when available |

**Command syntax and availability may change by Rust build.** Use `find` and current [Facepunch documentation](https://wiki.facepunch.com/rust/Creating-a-server) to confirm before use. Never run a destructive command from a copied example without understanding its target.

## Typical first-admin sequence

```text
ownerid 7656119XXXXXXXXXX "Server Owner"
writecfg
status
```

Replace the SteamID64 with your own; reconnect as needed.

## What about plugin commands?

Oxide/uMod and Carbon register their own commands and permissions. See [plugin permissions](Plugin-Permissions-and-Commands). A plugin command is not automatically a built-in Rust command.

## Emergency operations

Before restarting, updating, or wiping: notify players, save, confirm save completion, stop gracefully, and create a backup. See [updates](Updates-and-Maintenance) and [backups](Backups-and-Recovery).
