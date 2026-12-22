# Update Center: design and trust model

Version 2.0.0. This document is the contract for both implementations.

## Scope

The Update Center updates the installer's own management software. It never updates, reinstalls or restores the Rust game, SteamCMD, Oxide, Carbon, plugins or world data; those keep their existing commands.

## Trust model

A download is trusted only through a **signed update index**. HTTPS and checksums from the same server are not enough.

- The publisher signs the exact bytes of `update-index.json` with an RSA key of at least 3072 bits (RSASSA-PKCS1-v1_5, SHA-256). The base64 signature is `update-index.json.sig`.
- The index names every release archive by URL, size and SHA-256. A verified index plus a matching archive hash authenticates the archive.
- Public keys and the index addresses come from `update-trust.json`, installed with the manager: `{"format":1,"keys":[{"id":"...","n":"<hex modulus>","e":65537}],"sources":["https://..."]}`.
- **A build with no keys fails closed:** online and offline Update Center installs are refused with an explanation. The existing manual upgrade from a package the administrator extracted is unaffected.
- The private key belongs to the maintainer and is kept offline. It is never in this repository, in CI or on a server. The production keys, `wildcat-1` and `wildcat-2` (RSA-3072, SHA-256), have been created and their public halves ship in the packages. The owner's remaining actions are signing the release index offline, publishing it at the update address and restoring and verifying the encrypted backups of the private keys.
- Key rotation: a release may carry a new `update-trust.json`; it is accepted only as part of an archive authenticated by a currently trusted key. A signed release whose trust file holds no keys is refused.
- A manual upgrade never replaces installed keys with those of a package of the same or an older revision, including after a rollback. An installation that has no keys takes the first ones a package brings.
- The keys in force are those of the highest revision that holds keys. On Windows that is the highest of the copy that is running, the keys the Update Center recorded, and the copy each server of the account runs (only from a folder private to the account, and not while an interrupted update of it waits to be put right). A copy of a lower revision never wins, and a copy without keys never removes them.
- Keys count with the revision of the release they arrived with, never with that of newer code they were later placed beside. On Windows, where keys are carried over to newer code (a manual upgrade from a package without keys, or the copy that the scheduled task runs keeping its keys across a refresh), `update-trust.revision` beside them records the revision they came with and the SHA-256 of the trust file it speaks for, and the lower of that and the code's revision counts. A manual upgrade from a package without keys carries over the keys in force, or the server's own if those came with a newer release. A mark that does not match the trust file beside it is ignored; a damaged one makes those keys count as revision 0.
- On Windows, a manual upgrade, a new install or a clone that brings keys of a higher revision also records them and refreshes the copy that the scheduled Update Center task runs when that copy's code is older, so unattended runs stop trusting keys that release removed. This waits up to about five seconds for another Update Center operation of the same account; if that one is still running, the next Update Center command records them instead. Where the Update Center has never been used, nothing is recorded.
- The copy that the scheduled task runs is never replaced by code of a lower revision, whether by an install, a manual upgrade or setting a schedule from an older package.
- Downloaded content is never executed, imported or dot-sourced before the signature, size, hash and archive checks have all passed.

## Index format

```json
{
  "format": 1,
  "product": "wildcat-rust-server-installer",
  "sequence": 7,
  "published": "2027-01-10T12:00:00Z",
  "expires": "2027-07-10T12:00:00Z",
  "channels": {"stable": "2.0.0", "recommended": "2.0.0", "beta": null, "alpha": null},
  "next_source": null,
  "releases": [{
    "version": "2.0.0",
    "revision": 13,
    "config_schema": 1,
    "notes": "Plain text, at most 4000 characters.",
    "notes_url": "https://...",
    "assets": {
      "windows": {"url": "https://...", "mirrors": ["https://..."], "size": 123, "sha256": "<64 hex>", "restart_required": false, "restart_reason": ""},
      "ubuntu": {"url": "https://...", "mirrors": ["https://..."], "size": 123, "sha256": "<64 hex>", "restart_required": false, "restart_reason": ""}
    }
  }]
}
```

Rules, identical on both platforms:

1. Verify the signature over the raw bytes before parsing. Index at most 1 MiB, signature at most 4 KiB.
2. Reject unknown `format`, wrong `product`, missing or mistyped fields, non-HTTPS URLs. `published` and `expires` are UTC in exactly the form `2027-01-10T12:00:00Z`; a time without `Z`, with an offset or with fractions of a second is refused, in Windows PowerShell 5.1 and PowerShell 7 alike.
3. Remember the highest accepted `sequence`; reject a lower one (replay). Reject an index past `expires`, except for an explicit local-archive install, which warns instead.
4. `next_source` is `null` or an `https://` index URL. From a verified index it becomes the source for later checks and is recorded in the update history. This is how distribution can move to another repository without reinstalling.
5. `revision` is a monotonic integer (the manager's `ManagementRevision` / `MANAGER_REVISION`). One rule decides whether a release is offered, and both managers apply it identically, for the channel, for a version chosen by hand and for an offline `from` / `-File` install: a release is offered only if its `version` is newer than the installed one in Semantic Versioning order (a prerelease comes before its release, and `2.0.0-rc.10` is after `2.0.0-rc.9`) **and** its `revision` is higher than the installed revision. The same version and revision is "current". A lower version or a lower revision is a downgrade and is refused. Every other combination (a newer version with the same revision, or the same version with a higher revision) is not offered and is refused when asked for by name; fix the numbering and publish again. Returning to the previous version is done only through rollback. A version that is not in Semantic Versioning form is refused. The cases are in `tests/fixtures/update-rule-cases.json`, which both test suites run.
6. `config_schema` higher than the running manager understands is allowed only if the new release ships the migration; lower than the installed settings' schema is refused.
7. `mirrors` is optional on an asset (format 1 is unchanged). It lists fallback download addresses for the same archive: a list of at most 4 `https://` addresses, each at most 2000 characters, written under the same character rules as `url` and without a user name or a `#` fragment, none repeated and none equal to `url`. An empty list is the same as no field. Anything else in `mirrors` makes the whole index unusable, on both platforms and in the signing tool, exactly as a bad `url` does. A mirror is not trusted: the signed `size` and `sha256` decide whether the bytes it supplies are accepted (see "Download addresses").

## Channels and discovery

- Channels: `stable`, `recommended` (recommended prerelease), `beta`, `alpha`, plus manual choice of any version listed in the index.
- The default channel is `recommended`. The channel changes only when the administrator changes it. A channel whose version is `null` or not newer reports that and does nothing.
- GitHub's "latest release" endpoint is never used.
- Default sources, tried in this order, each with its signature beside it at the same URL plus `.sig`:
  1. `https://raw.githubusercontent.com/djacidfx/Rust-Server-Installer/update-index/v1/update-index.json`
  2. `https://wildcatstudio.us/rust-server-installer/update/v1/update-index.json`
- A saved `next_source` is tried first. If an address is down, answers 404, times out or serves an index that fails the signature, sequence or expiry check, the failure is reported and the next address is tried. An index from either address is verified the same way: the same keys, the same replay rule and the same expiry. Only the signature is trusted, never the address. If every address fails, `check` changes nothing and lists each address with its error.

## Transaction

1. **Lock.** One update at a time per machine (Ubuntu) or per user (Windows); a second attempt is refused.
2. **Recover.** If a journal from an interrupted update exists, finish or undo it first. Every Update Center command does this.
3. **Download** to private staging, HTTPS only including redirects, to `*.partial` with range resume, capped at the signed size. Check free disk space first. Servers keep running. The asset's `url` is tried first, then each of its `mirrors` in order (see "Download addresses").
4. **Verify** size and SHA-256 against the index, whichever address supplied the bytes.
5. **Extract** into a new private directory, refusing absolute paths, drive letters, `..`, backslashes, symlinks, duplicate or case-colliding names, more than 5,000 entries or 512 MiB expanded. Require exactly one top folder, and every file to match `MANIFEST.sha256` with no extras. `SOURCE.txt` must name the indexed version.
6. **Preflight** version, platform, revision, schema, and `restart_required`.
7. **Journal** the intended changes and copies of everything that will be replaced, flushed to disk.
8. **Activate** by rename within the same filesystem. Only management files listed for the platform are touched.
9. **Health check** the activated manager (it parses, reports the expected version and reads the existing settings read-only).
10. **Commit** the journal, or on any failure before commit restore the previous files.

A crash or power loss before commit is undone by step 2; after commit nothing is undone automatically.

A problem after the commit, for example while keeping the previous copy for rollback, does not undo anything: the update is reported as installed with a follow-up warning, is not recorded as failed, and the next Update Center command finishes the bookkeeping. Servers stopped for the update are started again as usual.

On Ubuntu the success message says whether the settings files were converted by a migration; otherwise it says that no setting was changed.

## Download addresses (primary and mirrors)

There are two independent places to get the same signed release:

| Source | Serves | Role |
| --- | --- | --- |
| GitHub (the `update-index` branch and the Releases page) | `update-index.json`, `update-index.json.sig` and the archives | Primary. Each asset's `url` points at the GitHub release asset. |
| The website, `https://wildcatstudio.us/rust-server-installer/update/v1/` | The same `update-index.json` and `.sig` bytes, and a copy of each archive | Secondary. Each asset lists its copy of the archive in `mirrors`. It needs only static file hosting. |

Both sources serve the identical signed index bytes. Because the index is signed as a whole, the website address of each archive is part of the signed index: the release index lists the website archive address in `mirrors` for every archive, and the index published on both sources is the same file. The two mechanisms cover different failures:

- **`mirrors` cover an archive host that is down while an index source is still reachable.** A manager that has read the index tries `url` (GitHub) first and falls back to the website copy of the archive.
- **A second index source covers raw GitHub being down.** A manager finds the index at each address in `sources` of its trust file, in order (after a saved `next_source`). The shipped `update-trust.json` lists the GitHub raw address first and the website address second (see "Default sources"), so a manager that has this trust file can read the index from the website when raw GitHub is down. A manager whose trust file lists only GitHub cannot, and for it `mirrors` alone do not help. With both mechanisms in place, neither source needs the other to be available.

How a manager uses the addresses, identically on Ubuntu and Windows:

- It tries `url`, then each mirror in the order listed. It moves to the next address when one cannot be reached, answers with an error, sends fewer or more bytes than the signed `size`, or sends bytes whose SHA-256 differs from the signed one.
- Every other check is the same whichever address supplied the bytes: the archive manifest, `SOURCE.txt` naming the indexed version, the version and revision rule, the sequence and expiry of the index. A mirror therefore needs no trust, and cannot supply anything the signature does not cover.
- It never moves to a mirror after the index itself failed verification: a bad signature, a replayed or expired index or an invalid index stops everything before any archive address is used.
- A download is never continued from one address to another while the manager runs: the partial file is deleted before the next address is tried, and the next address starts from the first byte. A run that fails at every address deletes its partial file, so nothing is left half-way and nothing is changed; the failure message names each address with the reason it failed, shortened to 200 characters with control characters removed. (With no mirrors, the partial file is kept for resuming, as before.) After a crash or a power loss in the middle of a download from a fallback address, a leftover partial file may remain; the next run resumes it from the first address, and only the final size and SHA-256 decide whether the result is accepted. A mismatch deletes it and the next address starts from zero.
- Every failed address is recorded in the update history, and so is the address that supplied the archive that was installed (`The archive came from ...` on Ubuntu, `archive came from ...` on Windows). An offline install (`from FILE.zip`) uses no address and ignores `mirrors`.
- Redirects keep the HTTPS-only rule for every address.
- When an asset has fallback addresses, all addresses of one archive together may take 30 minutes (`UC_DOWNLOAD_SECONDS` on Ubuntu, `$UpdateDownloadSeconds` on Windows, changeable only in the code). When it runs out, the current address fails and the remaining ones are reported as not tried. With a single address nothing changes: that download is bounded only by the per-read timeouts (60 seconds on Ubuntu, 30 seconds to connect and 60 seconds per read on Windows).

A manager from before this field existed reads only the fields it knows. It ignores `mirrors` on both platforms (an Ubuntu manager of the previous revision was checked against an index with `mirrors`, including invalid ones) and downloads from `url` only, with its previous behaviour; the same holds for an older copy of the signing tool, which would sign such an index without checking the field. Such managers never shipped publicly.

## Running servers

A management update does not stop, start or restart a game server. If the signed asset says `restart_required`, the Update Center shows `restart_reason` and refuses to continue while any server runs unless the administrator confirms; it then uses the existing save-checked stop, or waits for a scheduled window. Unattended updates never stop a server.

On Windows, where each server has its own copy of the scripts, every check that could leave a server unchanged runs before that server is stopped for such a release: folder privacy, the health check of the new scripts, other maintenance, the version and settings schema, open launchers and files held by other programs. A server that fails one of them is reported as left unchanged and is not stopped. A scheduled run records each server it leaves alone, and why, in the history once rather than every day. If something changes while it stops and the update is then not installed, it is started again and reported as restarted but not updated, with the notice `manager-update-restarted-unchanged`.

On Ubuntu one installation serves every server. Its checks run before any server is stopped and again with the locks held after the stop. If the second check refuses the update or the install fails, it is reported as a failed install, the files are put back, and the servers that were stopped are started again once they are whole; a server found running again makes the update wait instead.
Turning down that confirmation cancels the install before anything changes. It is recorded as cancelled, not as a failed install, sends no failure notification, and does not stop automatic installation from installing that version later once no server is running.

## Data that is never touched

Server settings and credentials, identities and worlds, player data, roles, plugins and their data, backups, wipe and backup schedules, startup registrations, remote profiles, notification settings and history. Rollback restores management files (and reverses a settings migration from its own saved copy). It never restores world data.

Rolling back a settings migration on Ubuntu: the previous manager is tried before activation only against settings it is not about to get back, and the final health check covers every server. Settings of a server removed or renamed since the update are left out, so no removed server is brought back. A server added or renamed since then keeps the newer format; if the previous version cannot read it, the rollback stops and nothing changes. An interrupted update's journal is checked by the shape of each settings path, not by which servers are registered at that moment.

## Commands

`update-center` opens the menu. Subcommands on both platforms: `check`, `status`, `notes [VERSION]`, `install [VERSION]`, `from FILE.zip` (expects `update-index.json` and `.sig` beside the file; on Ubuntu the file must not be a symbolic link, and no more than the size read from the opened file is copied into staging), `channel [NAME]`, `schedule [HH:MM|off]`, `auto [on|off]`, `notifications [on|off]`, `rollback`, `history`, `diagnose`. Notifications and automatic installation are both **off** until turned on. With notifications off and no schedule, nothing contacts the network unless the administrator asks.

The existing `update` command keeps its meaning: it updates the Rust game.

## State

- Ubuntu: `/etc/rust-dedicated/update/` (root-owned): settings, highest sequence, journal, history, retained previous manager and unit files. One manager serves all instances.
- Windows: `%LOCALAPPDATA%\WildCat Studio\RustServerUpdates\` for settings, staging and history; each server's `management` folder keeps its own previous copy and journal entry. One update covers every server owned by the current user; a server that cannot be updated safely right now is reported and left unchanged.

## Requirements

- Windows: installing an update, online or from a file, needs .NET Framework 4.7.2 or later under Windows PowerShell 5.1, because the archive check reads `ZipArchiveEntry.ExternalAttributes` to refuse links and special files. Windows 10 version 1803 and later, Windows 11 and Windows Server 2019 and later include it; Windows Server 2016 needs .NET Framework 4.8 installed first. On an older framework the Update Center says so before anything is downloaded and changes nothing. PowerShell 7 always has it.

## Scheduling a release that needs a restart

`schedule-restart VERSION HH:MM` approves one version, pinned to its archive hash, for one run at the chosen time. Only that run may stop servers. `schedule-restart off`, a rollback, or a missed window cancels the approval. A time missed while the computer was off (or, on Windows, while nobody was signed in) is not caught up. On Ubuntu, once the time has passed, status shows that the update has not started instead of showing it as still to come. One hour after the approved time the next Update Center command or scheduled run withdraws the approval (on Windows, together with its task), records it in the history and says how to choose a new time; on Ubuntu it also sends a waiting notification if notifications are on. On Ubuntu this uses `rust-manager-restart.{service,timer}`, unattended installs use `rust-manager-update.{service,timer}`, and `rust-manager-recover.service` undoes an unfinished update at boot.

## Publishing a signed release (maintainer)

The production keys already exist and their public halves ship in the 2.0.0 packages. Do not generate replacements for an existing release line. Keep the private key and its passphrase out of the repository, CI and chat, and keep a second copy somewhere safe.

1. Create the key: `openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -aes-256-cbc -out release-signing.pem`
2. Create a second key the same way, `release-spare.pem`, with its own passphrase. It signs nothing until it is needed. Without it, a lost or stolen signing key cannot be replaced through the Update Center.
3. Print both public halves: `python3 tools/sign_update_index.py public release-signing.pem wildcat-1 release-spare.pem wildcat-2`
4. Put that output in both `ubuntu/update-trust.json` and `windows/update-trust.json`, through a reviewed pull request, before building the release that should be able to update itself.

For each release:

1. Build the archives with `tools/package.py` and note their sizes and SHA-256 values.
2. Write `update-index.json` with a higher `sequence`, an `expires` date and the new release entry. Each archive's `url` is its GitHub release address, and its `mirrors` lists the website address of the same archive (under the website address above). Upload the archives to the website before publishing the index.
3. On the offline signing workstation, compare the index digest, both archive hashes, manifest, sizes, versions and channel selection against the reviewed build. Use `python3 tools/sign_update_index.py sign release-signing.pem update-index.json --expected-spki APPROVED_SHA256` with the independently approved public fingerprint. The tool signs only an index that both managers accept and that has not expired. For every field it applies the stricter of the two managers' rules, because a manager refuses the whole index over one field it cannot read: versions in Semantic Versioning form such as `2.0.0` or `2.0.1-beta.2` (numbers of at most six digits, at most 64 characters), `revision` and `config_schema` at most 999999999, `restart_reason` at most 1000 characters and notes at most 4000 (characters outside the Basic Multilingual Plane count twice), addresses of at most 2000 characters with an ordinary host name and no quotes, angle brackets or backslashes, no field name that is empty or repeated with other capitals, no `NaN`, `Infinity` or number too large to read, no nesting deeper than six levels (index, releases, a release, its assets, an asset, its mirrors list), no `mirrors` field spelled with capitals (the managers refuse that too), and no `notes` or `restart_reason` that is only a date and time such as `2026-12-17T10:00:00Z` (PowerShell 7.0 to 7.4 reads that as a date, not text). It also refuses the public test key from `tests/fixtures`, for `sign` and for `public`. `sign` further refuses a key whose public half is not in both shipped `update-trust.json` files, because no installed manager would accept what it signs; run it from a checkout or package of the release being signed. `--allow-unlisted-key` skips that check and exists only for the automated tests. The six levels are a signing-time rule of the tool: neither manager enforces a fixed depth, and each refuses only an index that its own JSON parser cannot read.
4. Independently verify the detached signature against the approved public key and the exact index bytes. Recheck the sequence, expiry and both ZIP hashes. After the release gates pass, publish the archives, verify downloads, then publish matching index and signature pairs on the primary and independent recovery sources. Verify both sources with certificate checks enabled.

## Signing keys: backup, rotation, revocation and recovery (maintainer)

**Backup.** Keep each private key encrypted, in at least two places that do not fail together, for example two USB drives kept in different locations. Keep the passphrases apart from the drives. Keep the spare key on different media from the signing key, so that one theft does not take both. Test a backup by signing a scratch file with it and verifying the signature.

**Planned rotation**, with K1 signing and K2 the spare:

1. Create K3 as the new spare.
2. Build a release with a higher `revision` whose trust files list K2 and K3.
3. Announce it in an index still signed by K1, or signed by K2. Installations trust both until they install that release.
4. Keep signing with K2. An installation changes its keys only when it installs a release, so do not remove K2 from later trust files until installations have had a long time to move; one that still trusts only K1 and K2 cannot read an index signed by K3.

**Revocation after a theft or suspected theft of K1:**

1. Stop using K1. Secure the GitHub account and remove anything you did not publish.
2. Build a clean release, higher `revision`, trust files without K1 (K2 plus a new spare).
3. Publish its index signed by K2, with a `sequence` well above the last one you published. This reaches installations that have accepted nothing from the thief. It may never reach one that has: a thief can publish a `sequence` of any size, and can set a `next_source` of their own.
4. Tell administrators directly, through the releases page and website, what happened and between which dates. An installation keeps trusting K1 until it installs the clean release, through the Update Center or a manual upgrade, and whoever holds K1 and can answer its update checks can offer it code until then. Ask them to turn automatic installation off now. On Windows a manual upgrade to the clean release also updates the keys of the scheduled task.
5. **A machine that installed anything signed by the stolen key is compromised.** That code ran with the manager's rights, root on Ubuntu, and may have replaced the keys, the Update Center and anything else. A manual upgrade or another update is not recovery, and may keep the thief's keys. Such a machine has to be rebuilt from a verified package on a clean system, with passwords and tokens changed, world data checked before it is carried over, and no Update Center state or management files reused.

**Recovery:**

- Signing key lost, spare safe: do a planned rotation signed by the spare.
- Passphrase forgotten: the same as losing that key. There is no reset.
- Both keys lost, with no sign that anyone else has them: the Update Center cannot help. Create new keys, ship them in a new package with a higher `revision`, and ask administrators to do one manual upgrade from a package they verify themselves.
- Both keys stolen: as above for new keys, and step 5 of revocation for every machine that installed anything signed by them.
- You signed an index with a mistaken, very high `sequence`: sign the next one higher. Numbers never go back down.

## Moving releases to another repository (maintainer)

An installation looks for the index first at a saved `next_source`, then at each address in its trust file's `sources`, in order. The address is not trusted; only the signature is. That allows a move without reinstalling, in this order:

1. **Before the first signed release**, decide the addresses. The shipped trust files already list two in `sources`, the second on a domain the owner controls and independent of this repository keeping its name or staying public. Keep at least two, with at least one of that kind. This is the only protection for an installation that never checks for updates during the move.
2. Publish the same signed index and `.sig` at the new address and confirm both download without signing in.
3. Sign a new index with a higher `sequence` and `next_source` set to the new address. Publish it at the new address first, then at the old one: an installation that has seen this `sequence` refuses a lower one, so both addresses must serve it, and every later index goes to both. Installations that check while it is valid save the new address. An expired index moves nobody, so keep re-signing it.
4. Publish a release whose trust files list the new address first and the old one second.
5. Keep the old address serving a valid index for as long as older installations matter, at least a year. Only then make the old repository private or remove the branch.

Archive URLs are inside the signed index, so they can point at the new repository from step 2 onward. Published archives are never rebuilt or replaced for a move. 2.0.0-rc.1 and rc.2 have no Update Center and are unaffected; they upgrade manually from wherever the package is published.
