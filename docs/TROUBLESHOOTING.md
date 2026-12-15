# Troubleshooting

Start with the checks that change nothing: `doctor` lists PASS, WARN and FAIL lines and says what to do next, and `status` shows state, players, resources and warnings. On Ubuntu run `sudo rustctl doctor`; on Windows `./Manage-RustServer.ps1 doctor` (or the menu). `network` shows who can connect and what a firewall or router needs, and on Ubuntu contacts no outside service (on Windows, `diagnose` does the same job).

## The server does not start

| Sign | What to try |
|---|---|
| `status` says a restore, update, wipe or switch did not finish | Other commands refuse on purpose. Follow the message: `restore undo`, `rollback`, or `wipe` (see [backups and recovery](BACKUP_RECOVERY.md)). |
| A port is busy | Each server needs its own game, server list and reserved ports. Change one with `config set port N` (and `queryport`, `rcon`). Another program may hold it. |
| Not enough memory | Lower the player limit or map size (`config`, or a smaller preset). Check the logs. |
| Start asks for confirmation (Windows) | After a crash, closed window or restart, run `confirm` once you have checked the world. |
| A new Rust build and old plugins | The framework may not support the new build yet. `rollback` returns to the earlier installation and its saves. |

## Friends cannot connect

1. Is the server running (`status`)? A new world takes several minutes on first start.
2. `config show`: "Who can join" must be `0.0.0.0` for other computers; `127.0.0.1` is this computer only.
3. Open the game port and server list port (UDP) in the firewall and, from outside your home, forward them on the router. `network` prints exactly what is needed. UFW rules offered at setup allow inbound game traffic from any source.
4. Windows: run `diagnose`. A server list that does not show the server can take a while; connect by address first.

## Downloads fail

SteamCMD or Rust not downloading: check the internet connection and free disk space (an update needs 20 GiB free). Run the same setup or update command again; setup checks what was already downloaded, and an update stages a fresh validated copy. A plugin framework or map link that does not match its expected SHA-256 is refused on purpose.

## A command says it is refused

- "Stop the server first": backups, restores and settings saves need a stopped server.
- On Windows, "takes no further words": the command was given extra words it does not accept.
- A typed phrase was wrong: nothing was changed. The phrase is shown on screen each time.
- "Another management operation is running" (Windows) or "in progress" (Ubuntu): wait for it, or run `status`.

## Remote servers

`NAME status` in the remote client (`.\Remote-RustServer.ps1 NAME status` or `python3 remote/rustremote.py NAME status`) shows the state. A message saying what happened on the server is not known means the connection broke; look at it with `status` before repeating a change. A hosting panel answering 401 or 403 means the key or its rights are wrong; 404 means nothing was changed. See [remote maintenance](REMOTE.md).

## Asking for help

`support-report` writes a short text file built from a fixed list of facts. It leaves out passwords, Steam IDs, user names, public addresses and logs. Read it before sharing, then [open an issue](https://github.com/djacidfx/Rust-Server-Installer/issues) with your operating system, the step that failed and whether you use Oxide or Carbon.
