# Remote maintenance threat model (2.1.0 preview)

This covers the two remote clients, `remote/rustremote.py` (**py**) and `windows/Remote.ps1` with `Remote-RustServer.ps1` (**ps**). Read it with [remote maintenance](REMOTE.md) before you point either one at a server you care about. The feature is experimental and has not been tried on a real host or panel.

Line numbers are for commit `e067ff3`. "Stand-in" means the behaviour was also tried against a local stand-in on Linux, not a real host; everything else comes from reading the code. Nothing here was tried on Windows.

## Before you decide

- Only connect to hosts and panels you trust. Whoever runs one controls your server, what you see and what you download.
- On Windows, what an SSH session prints is **not filtered**.
- A safety copy is checked by size only. Keep your own backup of anything important.
- Use a panel key and an account with only the rights you need, and check the profile name before you type a confirmation.
- On Windows use the PowerShell client. The Python client does not encrypt the panel key.

## What is protected

- **Credentials:** the panel client key, the AMP password and session, and your SSH keys and `sudo` password.
- **The remote server:** its world, settings, plugins and running state.
- **This computer:** your files and your terminal.
- **Copies and records:** downloaded files and backups, saved profiles, the note of unfinished changes (`remote-pending.json`) and the audit log. Downloads can hold passwords and player data.

## Trust boundaries

1. You and the client: typed words, menu choices, local files.
2. The client and its folder (`~/.config/rust-server-installer`, `%LOCALAPPDATA%\WildCatRustRemote` or `RUST_REMOTE_HOME`).
3. The client and OpenSSH (`ssh`, `sftp`), which uses your own SSH settings, agent and known hosts.
4. This computer and the network.
5. The client and the host or panel. Everything that comes back is untrusted.

Out of scope: someone who already controls your account or computer, the security of OpenSSH, TLS or the panel itself, and whether the copy of this program you downloaded is genuine.

## Network attacker

| Threat | Mitigation |
|---|---|
| Read or change panel or AMP traffic | HTTPS only (py:205, ps:118) with certificate checks on (py:376, 482, 760; the ps client leaves the system's checks on). Stand-in: an untrusted certificate is refused before the key is sent. |
| Redirect the key or password elsewhere | Redirects are refused (py:364, 376, 760; ps:328, 690). Stand-in: confirmed for a panel request in both clients. |
| Read the key from a download link | Download requests carry no key and follow no redirect (py:474-482, ps:401-408). |
| Pose as an SFTP host | `StrictHostKeyChecking=yes`: an unknown or changed key is refused (py:597, ps:522). |
| Pose as an SSH host | **Partly.** `capabilities` refuses an unknown or changed key (py:911, ps:842). Commands do not set host key checking (py:311, ps:255), so your SSH settings decide. With the usual default, an unknown key is asked about and a changed one refused. Check the fingerprint the first time. |

## Hostile or compromised host or panel

| Threat | Mitigation |
|---|---|
| Send terminal control codes from a panel or SFTP host | Names and messages are filtered and counts must be numbers (py:102-119, 607, 857; ps:36-55, 543, 786). Stand-in: a size holding a control code is refused. |
| Send terminal control codes over SSH | **On Linux and macOS, partly:** titles, clipboard writes and terminal questions are removed; colours, cursor movement and erasing stay, so the host can still redraw your screen (py:315-361, ps:267-307). Stand-in: confirmed in both clients. **On Windows not mitigated:** output is shown as it is, after a notice (py:345-347, ps:290-294). |
| Ask for passwords or phrases over SSH | **Not mitigated.** The session is interactive. A false prompt from the host looks like a real one. |
| Use your forwarded SSH agent or X11 | Both are turned off for `ssh` and `sftp` (py:307-311, 597; ps:21, 255, 522). Your other SSH settings still apply. |
| Point a download at another address, including one on your network | Plain `https` only, no key, no redirect (py:477-482, ps:403-408). **The address itself is not restricted.** |
| Fill your disk or memory | File and backup downloads are limited (py:499, 564-592; ps:422, 531-539). Python reads at most 4 MiB of a panel or AMP answer (py:379, 765). **Not mitigated:** the ps client's panel and AMP answers, very long SFTP listings, and the output of an SSH check. |
| Write a download outside the download folder, or over a file | The name comes from your checked path or a checked backup id, gets a date, and an existing file is not replaced (py:465, 491, 674-675; ps:415-417, 562). |
| Give a cut-off or wrong safety copy before an upload | The copy must have the listed size or nothing is sent (py:543-547, 727; ps:491-496, 655). Stand-in: confirmed for a panel in both clients. **Not mitigated:** content of the right size that is wrong. |
| Cut off a download | A download shorter than its declared length is refused (py:505, ps:427). With no declared length, a panel download is only marked as unchecked (py:515, ps:459). |
| Hide the file that an upload replaces | SFTP refuses when a listing cannot be read or names differ only in case (py:631-654, ps:599-620). **A dishonest host can still misreport.** A panel's listing is believed as sent. |
| Answer in an unexpected form | The action stops with a message (py:115-119, 1198-1202; ps:44-55, 1191-1193). |
| Take the AMP password or panel key | **Not mitigated** once you connect: the panel you named receives it. |
| Lie about status, results, rights or backups | **Not mitigated.** This includes what `capabilities` and `recheck` report. Check important results another way. |
| Put harmful content in a download | The client does not run or unpack it. **You must treat it as untrusted.** |
| Follow links out of the SFTP profile folder | **Not mitigated.** The folder limits what you can type (py:465, 613), not what the host does. |

## Other users of this computer

| Threat | Mitigation |
|---|---|
| Read the key, profiles, notes, log or downloads (Linux) | The client folder is made yours only before an action is logged, and files the Python client writes are owner-only (py:124-144, 160-167, 189, 491). A key file others can read is refused (py:283). |
| The same on Windows, ps client | The key is encrypted for your Windows account (ps:209, 222). Profiles, notes, log and downloads rely on the folder's Windows permissions; **the client sets none**, which matters if you move `RUST_REMOTE_HOME` to a shared folder. |
| The same on Windows, py client | **Not mitigated.** The key is not encrypted and no permissions are set. |
| See secrets on a command line | The key and AMP password are typed hidden and sent only in the request (py:373, 1152, 1217, 1357; ps:328-329, 704, 1033). |
| Run their own `ssh` or `sftp` in place of yours | **Not mitigated.** The clients use the one found on your system's program path; on Windows the current folder is not searched. |

Programs running as you can use everything you can, including the encrypted key. The audit log is an ordinary file that you, or such a program, can edit.

## Mistaken operator

| Threat | Mitigation |
|---|---|
| Change the wrong panel, SFTP or AMP server | Type `CHANGE NAME` first (py:1162-1163, ps:1158-1159). The phrase names the profile, **not the action or file**. A panel restore asks for the backup id (py:1160-1161, ps:1156-1157). |
| Stop or restart the wrong SSH server | **Not mitigated.** The client normally asks nothing for SSH profiles, and the manager's `stop` and `restart` ask for no phrase. Some other manager commands do. |
| Run something the profile type cannot do | Refused before anything is sent (py:1140-1141, ps:1142). |
| Inject a command or path through a typed word | Only checked words and plain paths are accepted (py:291-303, 465-471; ps:241-251, 393-398). Stand-in: confirmed for the Python client. |
| Lose a file by uploading over it | `upload` saves a copy first (see the limit above). The file can also change between the copy and the write: **not mitigated**. |
| Lose a plugin with `plugin-put` or `plugin-delete` | **Not mitigated.** Neither keeps a copy. |
| Restore the wrong backup | The restore does not delete files first (py:559, ps:512), but it does replace files with the backup's versions. |
| Believe a failed change did nothing, or send it again blindly | An unfinished change is noted, and what can be read about it is shown before the next one (py:172-200, 1154-1159; ps:57-86, 1145-1154). SSH profiles then ask for `RETRY NAME`. **Only one note is kept per profile**, and it cannot settle everything. |
| Change something while only checking | `capabilities` only reads (py:909-1045, ps:839-957). `recheck` over SSH runs the manager's `status`, which on Windows can first finish an interrupted update of the manager. |
| Need to know later what was done | Attempts are logged with profile, action and outcome (py:160-167, 1164-1204; ps:233-238, 1161-1194). **Not logged:** which file or backup, profile and key changes, or cancelled confirmations. |
