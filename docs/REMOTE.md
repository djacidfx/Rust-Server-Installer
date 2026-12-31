# Remote server management (2.1.0)

Maintain a Rust server that is not on this computer: a rented Linux or Windows machine reached over SSH, or a game host that runs a Pterodactyl panel. **This part is new in 2.1.0 and has not been tried on any real host or panel.** The automated tests use stand-in programs only, and no result there counts as qualification.

There are two clients with the same profiles, checks and commands: `Remote-RustServer.ps1` for Windows (Windows PowerShell 5.1 or 7, in the Windows download) and `remote/rustremote.py` for any computer with Python 3.9 or later. Both need the `ssh` program for SSH profiles. Nothing is installed on the server, RCON is not used, and the host key and TLS checks of SSH and HTTPS are never turned off.

## What is implemented

| Profile type | For | How | Needs on the server |
|---|---|---|---|
| `ssh-linux` | Ubuntu VPS or dedicated server | OpenSSH, running the installed `rustctl` | This project's Ubuntu manager, and `sudo` for the account |
| `ssh-windows` | Windows VPS or dedicated server | OpenSSH Server, running the installed `Manage-RustServer.ps1` | This project's Windows manager, installed for that account |
| `pterodactyl` | Hosting on a Pterodactyl panel | HTTPS client API | A client API key (starts with `ptlc_`) |
| `sftp` | A host that only gives file access | OpenSSH `sftp` with a key | An SFTP account that signs in with an SSH key |
| `amp` | A server run by AMP (CubeCoders) | AMP's HTTPS API | An AMP account allowed to control the instance |

A profile can only do what its type allows. Anything else is refused, with the reason, before anything is sent.

| Action | SSH profiles | Panel profile |
|---|---|---|
| `status`, `logs`, `snapshots`, `verify`, `check`, `doctor`, `network`, `players` | the manager's own command | `status` only |
| `start`, `stop`, `restart` | the manager's own command, with its verified save | a power signal; the panel does the rest and does not report whether the game saved |
| `backup`, `update`, `wipe`, `restore`, `cleanup`, `config`, `map`, `framework` | the manager's own command | `backup` (requests one) and `backups` (lists them) only |
| `plugins` | the manager's own command | lists the `.cs` files in the plugin folder |
| `upload LOCAL-FILE /remote/path` | copy it there yourself with `scp` | sends one file (up to 1 MiB) after saving a copy of the one it replaces |
| `files [FOLDER]`, `download FILE`, `backup-download ID`, `backup-restore ID` | use the manager's own `restore` and `snapshots` there | `files` lists a folder; `download` and `backup-download` save one file or backup here (see below); `backup-restore` asks the panel to restore a backup |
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

## What can be done here

`NAME capabilities` checks what this one profile can do, changes nothing and lists each action as available, not available or unknown, with the reason. An action is unknown when only doing it would show the answer.

| Profile | What is read | What stays unknown |
|---|---|---|
| `ssh-linux`, `ssh-windows` | whether the manager is there, its version and revision; on Linux, whether `sudo` runs it without a password | whether each command succeeds; whether a named server exists. An older manager may not have every command |
| `pterodactyl` | the server's description (suspended, installing, backup limit), the permissions the panel lists for the key, the status, the top folder, the plugin folder and the backup list | whether an allowed action succeeds; everything permission-based when the panel lists no permissions |
| `sftp` | whether the server folder and the plugin folder are there | whether the account may write |
| `amp` | sign-in, status and the backup list (it asks for the password) | start, stop, restart, console and backup |

Over SSH the check never asks for anything and never accepts a new host key (`BatchMode=yes`, `StrictHostKeyChecking=yes`), so it needs a key that signs in without typing. The panel permission names come from the public source of the Pterodactyl panel (`/api/client/servers/ID` and its `meta.user_permissions`); a fork or another version may answer differently, which shows as unknown.

## When the outcome of a change is not known

Before a change is sent, the client notes it in `remote-pending.json` (action, remote path, size, SHA-256, backup id and where the old copy was saved; never console lines or keys). The note is dropped when the change finishes or is definitely refused. After a time-out, a lost connection, a server error or an interruption it stays.

`NAME recheck` reads what can be read about that change: for a file, whether it is there and, when the size matches, whether its SHA-256 is that of the file sent; for a delete, whether the file is gone; otherwise the status or the backup list. It says so when something cannot be read, such as a console line or a restore. The same check is shown automatically before the next change to that profile; on SSH profiles you then type `RETRY NAME`, and on the others the usual phrase. Over SSH the check runs the manager's `status`. On a Windows server that command, like any other of the manager's, can first finish recovering an interrupted update or rename of the manager, which changes files there. One note is kept per profile. A command that may only have looked, such as `plugins` or `config show`, leaves an earlier note in place. A file that matches, or a deleted file that is gone, settles the note; otherwise it stays until a later change to that server finishes.

## The menu

`menu` (`.\Remote-RustServer.ps1 menu` or `python3 remote/rustremote.py menu`) lists your saved servers by number, then lists what that kind of server can do in plain words, and asks for anything the choice needs. Actions that change something say so and still ask for the same typed phrase as the command line does, because every choice goes through the same code as `NAME ACTION`. On Windows it is also option 6 of the installer's first menu (`Start-Installer.bat`). `S` starts the guided setup; `Q` and an empty answer leave. A failed action is reported and the menu stays open.

## Servers run by AMP

An `amp` profile has the AMP address (https only), your AMP account name and, for an AMP that manages several servers, the instance id. It can `status`, `start`, `stop`, `restart`, `console LINE`, `backup` and `backups`. AMP's password is asked for (hidden) every time and is never stored, the way a panel key is for Pterodactyl; the client signs in, does the one thing and signs out. Changes ask you to type `CHANGE` and the profile name before the password is asked. Redirects are refused, and the Python client reads at most 4 MiB of an answer (the Windows client reads the answer whole). AMP itself serves plain http by default; this client only uses https, so AMP needs a real certificate or a reverse proxy in front of it, and a self-signed certificate is refused. `console LINE` is sent to AMP as typed, without the filter the local manager applies, so it can run any console command the AMP account may. **These calls were written from AMP's published API description and have not been checked against a running AMP**; an AMP that answers differently will show an error or an unknown state number rather than a guess.

## Hosts that only offer SFTP

An `sftp` profile has a host, an account, a port and a server folder (the top folder you may see, `/` by default) and a plugin framework. It can only `files`, `download`, `upload` (up to 64 MiB), `plugins`, `plugin-put` and `plugin-delete`; starting, stopping and everything else is refused with the reason, because nothing can be run there. The client runs OpenSSH `sftp` with `StrictHostKeyChecking=yes` and a batch it builds itself from checked paths, so connect once by hand first to learn and check the host key, and use an SSH key (the client never asks for or stores a password). Paths are plain parts under the profile's folder. Downloads follow the same rules as below (no overwriting, 64 MiB limit, SHA-256 printed); changes ask you to type `CHANGE` and the profile name. None of this has been tried on a real host.

## Files and backups through a panel

`backups` shows each backup's long id. `files FOLDER` lists a folder (an absolute path made of letters, digits, `.`, `_` and `-`, with no `..` part). `download FILE` and `backup-download ID` ask the panel for a one-time https address and save what it returns in a `downloads` folder under the client's own folder, with the date in the name, never over an existing file, up to 64 MiB for a file and 4 GiB for a backup, and print the SHA-256. The panel key is never sent to that address and redirects are refused. A panel you do not trust could name any https address, including one on your own network; the client sends no key there and keeps only what comes back, up to the limit, so use panels you trust. `backup-restore ID` first asks you to type `RESTORE` and the id; it then asks the panel to restore that backup. It never asks the panel to delete the existing files first, so files that are not in the backup stay; the panel needs the server to be stopped. None of this has been tried on a real panel.

## Putting a file back

`upload LOCAL-FILE /remote/path` works on `sftp` and `pterodactyl` profiles. It asks you to type `CHANGE` and the profile name, looks at what is at that path, and when a file is there, downloads a copy into your `downloads` folder first. If the copy cannot be made, or what is there is a folder, a link or a listing it cannot read, nothing is sent. It prints where the copy is; uploading that copy to the same path puts it back. Names that start with a dot are refused, because an SFTP listing does not show them, and so are names that start with a hyphen or end with a dot. On `sftp` it also refuses when the folder holds a name differing only in case, or has any line the client cannot read, and it treats a file as absent only when the host answers that the path is not found. A running server may not read the change until it restarts, and may write over it, so stop it first. This is not a verified backup and restore like the manager's own, and none of it has been tried on a real host or panel.

## Safety rules the code keeps

- SSH and SFTP are told not to forward your key agent or X11 (`ForwardAgent=no`, `ForwardX11=no`).
- Text from a panel is printed without control characters, and a listing in an unexpected shape is refused. On Linux and macOS, output of an SSH session keeps newlines, tabs, colours, cursor movement and erasing; window titles, clipboard writes, terminal queries and other control sequences are removed. **On Windows the output of an SSH session is not filtered:** `ssh` writes to the console itself, because it takes the window size from there. Connect only to computers you trust.
- A panel upload is not sent unless the safety copy has the size the panel lists. When a host does not say how long a download is, the client says that completeness could not be checked.
- On `sftp` profiles the server folder limits the paths you can type. It is not a security boundary: the server follows its own symbolic links inside that folder, so what the account may reach is decided by the host.
- Profile values are checked: host names, account names, ports, instance names, Windows folders (no quotes, no trailing backslash, no `..`) and the panel address (plain `https`, no user, path or query).
- The remote command is built only from fixed pieces and words made of letters, digits, `.`, `_` and `-` (on Windows also `-Option` names). No word is passed through a shell as typed.
- Plugin files: the name must be letters, digits, `_` or `-` followed by `.cs`; the file must be an ordinary file (not a link), plain UTF-8 text, not empty, at most 1 MiB. The destination is always `/oxide/plugins` or `/carbon/plugins`, never a path you type. A plugin is a program that runs inside the game server, so the client shows its SHA-256 and the panel permissions of your key still decide whether the write is allowed. Whether the game loads it is not reported.
- The panel key goes only in the `Authorization` header of requests to the profile's own address. Redirects are refused. It is shown nowhere and never put on a command line.
- Profiles, keys and the audit log are files in `~/.config/rust-server-installer` (Python client) or `%LOCALAPPDATA%\WildCatRustRemote` (PowerShell client), or in `RUST_REMOTE_HOME`. With Python on Linux they are readable by your account only, and a key file with wider rights is refused. **The PowerShell client encrypts the key for your Windows account. The Python client on Windows keeps it as an ordinary file in your profile folder, protected only by Windows folder permissions and not encrypted, so use the PowerShell client there.**
- The audit log (`remote-audit.log`) records the time, profile, action and outcome of each attempt, never keys, words or console lines.

## Not implemented

Restoring a backup, files and downloads through AMP; other control panels (a panel is only added when its interface can be honestly checked); saved scheduling; and uploading a folder or several files at once. On Ubuntu, `bash ubuntu-install.sh --remote` (without sudo) opens the remote menu from the extracted folder. Windows and Linux remote hosts must already have the manager of this project; the client does not install it.

## Other panels (checked 15 December 2026)

- Pelican Panel started as a fork of Pterodactyl, and its own documentation says Pterodactyl API keys keep working after a migration. Its API reference is shown only inside a running panel after sign-in, so I could not read the client endpoints from public documentation. I have not added a profile type for it. A Pelican panel may work with the `pterodactyl` profile; if you try it, tell me the result (qualification row 9.13). It is not a supported panel until that is recorded.
- PufferPanel documents OAuth2 with a `/oauth2/token` endpoint and bearer tokens, but its public documentation lists no status, power, console, file or backup endpoints. I have not added it.
- TCAdmin, Multicraft, Nitrado and GPortal: I have not found official public API documentation that I could verify, so none is supported.

## Qualification still needed

A disposable Ubuntu host and a Windows host reached over SSH (including the default shell of Windows OpenSSH), and a disposable server on a real Pterodactyl panel. Record the results in the release issue as described in [real-system qualification](QUALIFICATION.md).
