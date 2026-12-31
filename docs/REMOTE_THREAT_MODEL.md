# Remote maintenance threat model (2.1.0 preview)

This covers the two remote clients, `remote/rustremote.py` (**py**) and `windows/Remote.ps1` with `Remote-RustServer.ps1` (**ps**). Read it with [remote maintenance](REMOTE.md) before you point either one at a server you care about. The feature is experimental and has not been tried on a real host or panel.

Line numbers are for commit `bcd6ed4`. "Stand-in" means the behaviour was also tried against a local test server on Linux, not a real host; everything else comes from reading the code. Nothing here was tried on Windows.

## Before you decide

- Only connect to hosts and panels you trust. Whoever runs one controls your server, what you see and what you download.
- After `upload` to a panel, open the saved copy and check that it is complete. The client does not check it.
- Use a panel key and an account with only the rights you need, and check the profile name before you type a confirmation.
- On Windows use the PowerShell client. The Python client does not encrypt the panel key.

## What is protected

- **Credentials:** the panel client key, the AMP password and session, and your SSH keys and `sudo` password.
- **The remote server:** its world, settings, plugins and running state.
- **This computer:** your files and your terminal.
- **Copies and records:** downloaded files and backups, saved profiles and the audit log. Downloads can hold passwords and player data.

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
| Read or change panel or AMP traffic | HTTPS only (py:136, ps:32) with certificate checks on (py:255, 618; the ps client leaves the system's checks on). Stand-in: an untrusted certificate is refused before the key is sent. |
| Redirect the key or password elsewhere | Redirects are refused (py:243, 255, 618; ps:189, 528). Stand-in: confirmed for a panel request in both clients. |
| Read the key from a download link | Download requests carry no key and follow no redirect (py:344-350, ps:256-263). |
| Pose as an SFTP host | `StrictHostKeyChecking=yes`: an unknown or changed key is refused (py:460, ps:364). |
| Pose as an SSH host | **Partly.** The client does not set host key checking (py:236, ps:167), so your SSH settings decide. With the usual default, an unknown key is asked about and a changed one refused. Check the fingerprint the first time. |

## Hostile or compromised host or panel

| Threat | Mitigation |
|---|---|
| Send terminal control codes | SFTP listings and errors and most panel names are filtered (py:83, 470, 572; ps:385). **Not mitigated:** anything shown by an `ssh` session, and some values in panel listings, such as sizes and backup ids (py:322, 392, 705; ps:235, 322, 620). Stand-in: a control code in a size was passed through. |
| Ask for passwords or phrases over SSH | **Not mitigated.** The session is interactive. A false prompt from the host looks like a real one. |
| Use your forwarded SSH agent or other SSH settings | **Not mitigated.** The client does not turn agent forwarding off. Do not enable it for these hosts. |
| Point a download at another address, including one on your network | Plain `https` only, no key, no redirect (py:346-350, ps:256-260). **The address itself is not restricted.** |
| Fill your disk or memory | File and backup downloads are limited (py:366-367, 436-447; ps:275, 376-381). Python reads at most 4 MiB of a panel or AMP answer (py:258, 621). **Not mitigated:** the ps client's panel and AMP answers, and very long SFTP listings. |
| Write a download outside the download folder, or over a file | The name comes from your checked path or a checked backup id, gets a date, and an existing file is not replaced (py:335, 358-359, 537-539; ps:268-270, 404). |
| Give a cut-off or wrong safety copy before an upload | SFTP: the copy must match the listed size (py:590, ps:497). Panel: a download shorter than its own declared length is refused (py:373, ps:280). **Not mitigated:** a panel copy is not compared with the listed size. Stand-in: a short answer without a length was kept as the copy and the file was replaced, in both clients. |
| Hide the file that an upload replaces | SFTP refuses when a listing cannot be read or names differ only in case (py:494-517, ps:441-462). **A dishonest host can still misreport.** A panel's listing is believed as sent. |
| Answer in an unexpected form | Usually the action stops with a message. **Not always:** some panel answers cause a Python error report instead. |
| Take the AMP password or panel key | **Not mitigated** once you connect: the panel you named receives it. |
| Lie about status, results or backups | **Not mitigated.** Check important results another way. |
| Put harmful content in a download | The client does not run or unpack it. **You must treat it as untrusted.** |
| Follow links out of the SFTP profile folder | **Not mitigated.** The folder limits what you can type (py:335, 476), not what the host does. |

## Other users of this computer

| Threat | Mitigation |
|---|---|
| Read the key, profiles, log or downloads (Linux) | The client folder is made yours only before an action is logged, and files the Python client writes are owner-only (py:89-109, 125-132, 359). A key file others can read is refused (py:213). |
| The same on Windows, ps client | The key is encrypted for your Windows account (ps:122, 135). Profiles, log and downloads rely on the folder's Windows permissions; **the client sets none**, which matters if you move `RUST_REMOTE_HOME` to a shared folder. |
| The same on Windows, py client | **Not mitigated.** The key is not encrypted and no permissions are set. |
| See secrets on a command line | The key and AMP password are typed hidden and sent only in the request (py:252, 743, 805, 908; ps:189-190, 540, 627). |
| Run their own `ssh` or `sftp` in place of yours | **Not mitigated.** The clients use the one found on your system's program path. |

Programs running as you can use everything you can, including the encrypted key. The audit log is an ordinary file that you, or such a program, can edit.

## Mistaken operator

| Threat | Mitigation |
|---|---|
| Change the wrong panel, SFTP or AMP server | Type `CHANGE NAME` first (py:730-731, ps:741-742). The phrase names the profile, **not the action or file**. A panel restore asks for the backup id (py:727-729, ps:739-740). |
| Stop or restart the wrong SSH server | **Not mitigated.** The client asks nothing for SSH profiles, and the manager's `stop` and `restart` ask for no phrase. Some other manager commands do. |
| Run something the profile type cannot do | Refused before anything is sent (py:722, ps:735). |
| Inject a command or path through a typed word | Only checked words and plain paths are accepted (py:221-233, 335-341; ps:154-164, 248-253). Stand-in: confirmed for the Python client. |
| Lose a file by uploading over it | `upload` saves a copy first (see the limit above). The file can also change between the copy and the write: **not mitigated**. |
| Lose a plugin with `plugin-put` or `plugin-delete` | **Not mitigated.** Neither keeps a copy. |
| Restore the wrong backup | The restore does not delete files first (py:421-422, ps:353-354), but it does replace files with the backup's versions. |
| Believe a failed change did nothing | Unclear failures say the change may have happened (py:260-265, 455, 755; ps:196, 757). |
| Need to know later what was done | Attempts are logged with profile, action and outcome (py:125, 732-757; ps:146, 744-759). **Not logged:** which file or backup, profile and key changes, or cancelled confirmations. |
