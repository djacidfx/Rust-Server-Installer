# Remote server management (2.1.0 design)

Status: design. Nothing here is offered until implemented, reviewed and marked in the feature tables. Simulated tests never count as qualification.

## What it is

A client on the owner's own computer that keeps named server profiles and does the maintenance each place permits. It installs nothing on a restricted host, needs no administrator rights locally, and does not use RCON.

| Profile type | For | Transport | Needs on the server |
|---|---|---|---|
| `ssh-linux` | VPS or dedicated Ubuntu | OpenSSH | This project's manager, and sudo for it |
| `ssh-windows` | VPS or dedicated Windows | OpenSSH Server | This project's manager, installed for that account |
| `pterodactyl` | Managed game hosting on a Pterodactyl panel | HTTPS client API | A client API key (`ptlc_`) |
| `sftp` | Hosting that gives files only | OpenSSH sftp | Nothing |

AMP is not implemented in the first version: its API calls are listed only by a running panel's own `/API` page, and none is available to verify against. It can be added when one is.

## Capabilities

Each profile type has a fixed capability set. A command outside it is refused with the reason and what to do instead (usually "use your host's control panel").

| Capability | ssh-linux | ssh-windows | pterodactyl | sftp |
|---|---|---|---|---|
| Status and resources | yes | yes | yes | no |
| Logs | yes | yes | no | log files only |
| Start, stop, restart | yes, verified save | yes | yes, save sent but not confirmed | no |
| Console command | yes | yes | yes, sent not confirmed | no |
| Settings, presets, maps, wipes | the remote manager's own | the remote manager's own | no (first version) | no |
| Backups | manager snapshots | manager snapshots | panel backups: list, create, download, restore | download a copy |
| Plugins | the remote manager's own | the remote manager's own | list, upload, remove | list, upload, remove |

## Security rules

- SSH uses the system `ssh` and `sftp`, with their own host key checking. Nothing turns it off, and no password or key passphrase is read or stored by this project.
- Host, user, port, instance and path values are validated, may not begin with `-`, and are passed as separate arguments. The remote command is built from a fixed list; nothing the user types is run as shell text, except a console command, which is quoted and checked by the same rules as the local `console`.
- Panel addresses must be `https` with a valid certificate; redirects are not followed, so a key never goes elsewhere.
- A panel key is typed at a hidden prompt, stored protected (Windows DPAPI; on Linux a file only that user can read), and never printed, logged, or put on a command line.
- Every change names the profile and server and needs a typed phrase. Destructive steps make a backup first and stop if it does not succeed.
- A connection lost during a change is reported as "outcome unknown" with how to check. A change is never repeated automatically. Reads may be retried.
- An audit file records time, profile, action and outcome, never secrets or file contents.

## Command

`python3 remote/rustremote.py` (Python 3.9 or later, on Windows too). A PowerShell client with the same commands is planned and is not implemented yet.

```
remote add NAME ssh-linux   host=H user=U [port=22] [instance=default]
remote add NAME ssh-windows host=H user=U [port=22] root=C:\Users\U\AppData\Local\RustServer
remote add NAME pterodactyl url=https://panel.example.com server=8CHARID
remote key NAME                 hidden prompt; stored for that profile only
remote list | remove NAME
remote NAME ACTION [WORDS]      for example: remote vps status, remote vps backup, remote panel restart
```

SSH profiles run the manager's own command in an interactive session (`ssh -t`), so its prompts, typed phrases and verified saves are exactly the local ones. Accept the host's key once by hand first (`ssh user@host`); the client never changes host key checking. A connection that breaks is reported as outcome unknown. Panel profiles ask for `CHANGE NAME` before any change and report only what the panel reports.

## Order of work

1. Profiles, capability table and `ssh-linux` / `ssh-windows`.
2. `pterodactyl`: status, power, console, backups.
3. Files: plugins over `pterodactyl` and `sftp`.

## Qualification needed

A disposable Ubuntu host and a Windows host reached over SSH, and a disposable server on a real Pterodactyl panel. Until then every transport is tested only against stand-ins.
