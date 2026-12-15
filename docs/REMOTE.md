# Remote server management (2.1.0)

Maintain a Rust server that is not on this computer: a rented Linux or Windows machine reached over SSH, or a game host that runs a Pterodactyl panel. **This part is new in 2.1.0 and has not been tried on any real host or panel.** The automated tests use stand-in programs only, and no result there counts as qualification.

There are two clients with the same profiles, checks and commands: `Remote-RustServer.ps1` for Windows (Windows PowerShell 5.1 or 7, in the Windows download) and `remote/rustremote.py` for any computer with Python 3.9 or later. Both need the `ssh` program for SSH profiles. Nothing is installed on the server, RCON is not used, and the host key and TLS checks of SSH and HTTPS are never turned off.

## What is implemented

| Profile type | For | How | Needs on the server |
|---|---|---|---|
| `ssh-linux` | Ubuntu VPS or dedicated server | OpenSSH, running the installed `rustctl` | This project's Ubuntu manager, and `sudo` for the account |
| `ssh-windows` | Windows VPS or dedicated server | OpenSSH Server, running the installed `Manage-RustServer.ps1` | This project's Windows manager, installed for that account |
| `pterodactyl` | Hosting on a Pterodactyl panel | HTTPS client API | A client API key (starts with `ptlc_`) |

A profile can only do what its type allows. Anything else is refused, with the reason, before anything is sent.

| Action | SSH profiles | Panel profile |
|---|---|---|
| `status`, `logs`, `snapshots`, `verify`, `check`, `doctor`, `network`, `players` | the manager's own command | `status` only |
| `start`, `stop`, `restart` | the manager's own command, with its verified save | a power signal; the panel does the rest and does not report whether the game saved |
| `backup`, `update`, `wipe`, `restore`, `cleanup`, `config`, `map`, `framework` | the manager's own command | `backup` (requests one) and `backups` (lists them) only |
| `plugins` | the manager's own command | lists the `.cs` files in the plugin folder |
| `plugin-put FILE.cs`, `plugin-delete NAME.cs` | use the manager's `plugins` command there | `plugin-put` sends one plain-text file of up to 1 MiB from this computer to the plugin folder and prints its SHA-256; `plugin-delete` removes one `.cs` file from that folder. Both need `CHANGE NAME` |
| `console LINE` | no; sign in with `ssh` yourself for the manager's console | yes, plain characters up to 200; the server does not say whether it understood |

## Using it

The easiest way is the guided setup, which asks in plain words which kind of server it is and what it needs, saves the profile with the same checks as `add`, asks for the panel key hidden where one is needed, and offers to look at the status:

```
.\Remote-RustServer.ps1 setup        (or: python3 remote/rustremote.py setup)
```

The commands it replaces:

```
.\Remote-RustServer.ps1 (or python3 remote/rustremote.py) add NAME ssh-linux   host=H user=U [port=22] [instance=default]
(either client) add NAME ssh-windows host=H user=U [port=22] root=C:\Users\U\AppData\Local\RustServer
(either client) add NAME pterodactyl url=https://panel.example.com server=8CHARID [framework=oxide|carbon]
(either client) key NAME
(either client) list
(either client) remove NAME
(either client) NAME ACTION [WORDS]
```

Examples: `NAME status`, `NAME backup`, `NAME restart`, `NAME verify -Snapshot ID` (Windows) or `NAME verify ID` (Linux). A profile name is lowercase letters, digits and hyphens; `list`, `add`, `remove`, `key` and `setup` are taken.

Accept an SSH host's key once by hand first (`ssh user@host`). The client runs `ssh -t`, so the manager on the other side asks its own questions and typed phrases, exactly as it does locally, and shows its own results. If the connection fails or breaks, the client says what happened on the server is not known and tells you to look at its status.

For a panel, create a client API key in the panel's account settings, then run `key NAME` and paste it at the hidden prompt. Every change through a panel asks you to type `CHANGE NAME` first. If a change request cannot be completed, or the panel answers with a server error, the message says it may still have happened.

## Safety rules the code keeps

- Profile values are checked: host names, account names, ports, instance names, Windows folders (no quotes, no trailing backslash, no `..`) and the panel address (plain `https`, no user, path or query).
- The remote command is built only from fixed pieces and words made of letters, digits, `.`, `_` and `-` (on Windows also `-Option` names). No word is passed through a shell as typed.
- Plugin files: the name must be letters, digits, `_` or `-` followed by `.cs`; the file must be an ordinary file (not a link), plain UTF-8 text, not empty, at most 1 MiB. The destination is always `/oxide/plugins` or `/carbon/plugins`, never a path you type. A plugin is a program that runs inside the game server, so the client shows its SHA-256 and the panel permissions of your key still decide whether the write is allowed. Whether the game loads it is not reported.
- The panel key goes only in the `Authorization` header of requests to the profile's own address. Redirects are refused. It is shown nowhere and never put on a command line.
- Profiles, keys and the audit log are files in `~/.config/rust-server-installer` (Python client) or `%LOCALAPPDATA%\WildCatRustRemote` (PowerShell client), or in `RUST_REMOTE_HOME`. With Python on Linux they are readable by your account only, and a key file with wider rights is refused. **The PowerShell client encrypts the key for your Windows account. The Python client on Windows keeps it as an ordinary file in your profile folder, protected only by Windows folder permissions and not encrypted, so use the PowerShell client there.**
- The audit log (`remote-audit.log`) records the time, profile, action and outcome of each attempt, never keys, words or console lines.

## Not implemented

AMP (its API calls can only be read from a running panel, and none was available to check against), plugin and backup download, backup restore and other files through a panel (only `.cs` plugin files in the one plugin folder of the chosen framework can be listed, sent or deleted), SFTP-only hosts, other control panels, saved scheduling, and menu entries. Windows and Linux remote hosts must already have the manager of this project; the client does not install it.

## Qualification still needed

A disposable Ubuntu host and a Windows host reached over SSH (including the default shell of Windows OpenSSH), and a disposable server on a real Pterodactyl panel. Record the results in the release issue as described in [real-system qualification](QUALIFICATION.md).
