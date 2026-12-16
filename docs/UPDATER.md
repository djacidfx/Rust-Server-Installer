# Update Center: design and trust model

Status: in development for 2.0.0-rc.3. This document is the contract for both implementations.

## Scope

The Update Center updates the installer's own management software. It never updates, reinstalls or restores the Rust game, SteamCMD, Oxide, Carbon, plugins or world data; those keep their existing commands.

## Trust model

A download is trusted only through a **signed update index**. HTTPS and checksums from the same server are not enough.

- The publisher signs the exact bytes of `update-index.json` with an RSA key of at least 3072 bits (RSASSA-PKCS1-v1_5, SHA-256). The base64 signature is `update-index.json.sig`.
- The index names every release archive by URL, size and SHA-256. A verified index plus a matching archive hash authenticates the archive.
- Public keys and the initial index URL come from `update-trust.json`, installed with the manager: `{"format":1,"keys":[{"id":"...","n":"<hex modulus>","e":65537}],"sources":["https://..."]}`.
- **A build with no keys fails closed:** online and offline Update Center installs are refused with an explanation. The existing manual upgrade from a package the administrator extracted is unaffected.
- The private key belongs to the maintainer and is kept offline. It is never in this repository, in CI or on a server. Creating it is an owner action and a release dependency.
- Key rotation: a release may carry a new `update-trust.json`; it is accepted only as part of an archive authenticated by a currently trusted key.
- Downloaded content is never executed, imported or dot-sourced before the signature, size, hash and archive checks have all passed.

## Index format

```json
{
  "format": 1,
  "product": "wildcat-rust-server-installer",
  "sequence": 7,
  "published": "2027-01-10T12:00:00Z",
  "expires": "2027-07-10T12:00:00Z",
  "channels": {"stable": null, "recommended": "2.0.0-rc.3", "beta": "2.0.1-beta.2", "alpha": "2.1.0-alpha.2"},
  "next_source": null,
  "releases": [{
    "version": "2.0.0-rc.3",
    "revision": 12,
    "config_schema": 1,
    "notes": "Plain text, at most 4000 characters.",
    "notes_url": "https://...",
    "assets": {
      "windows": {"url": "https://...", "size": 123, "sha256": "<64 hex>", "restart_required": false, "restart_reason": ""},
      "ubuntu": {"url": "https://...", "size": 123, "sha256": "<64 hex>", "restart_required": false, "restart_reason": ""}
    }
  }]
}
```

Rules, identical on both platforms:

1. Verify the signature over the raw bytes before parsing. Index at most 1 MiB, signature at most 4 KiB.
2. Reject unknown `format`, wrong `product`, missing or mistyped fields, non-HTTPS URLs.
3. Remember the highest accepted `sequence`; reject a lower one (replay). Reject an index past `expires`, except for an explicit local-archive install, which warns instead.
4. `next_source` is `null` or an `https://` index URL. From a verified index it becomes the source for later checks and is recorded in the update history. This is how distribution can move to another repository without reinstalling.
5. `revision` is a monotonic integer (the manager's `ManagementRevision` / `MANAGER_REVISION`). A lower revision than installed is an incompatible downgrade and is refused; returning to the previous version is done only through rollback.
6. `config_schema` higher than the running manager understands is allowed only if the new release ships the migration; lower than the installed settings' schema is refused.

## Channels and discovery

- Channels: `stable`, `recommended` (recommended prerelease), `beta`, `alpha`, plus manual choice of any version listed in the index.
- The default channel is `recommended`. The channel changes only when the administrator changes it. A channel whose version is `null` or not newer reports that and does nothing.
- GitHub's "latest release" endpoint is never used.
- Default source: `https://raw.githubusercontent.com/djacidfx/Rust-Server-Installer/update-index/v1/update-index.json` (signature beside it, same URL plus `.sig`).

## Transaction

1. **Lock.** One update at a time per machine (Ubuntu) or per user (Windows); a second attempt is refused.
2. **Recover.** If a journal from an interrupted update exists, finish or undo it first. Every Update Center command does this.
3. **Download** to private staging, HTTPS only including redirects, to `*.partial` with range resume, capped at the signed size. Check free disk space first. Servers keep running.
4. **Verify** size and SHA-256 against the index.
5. **Extract** into a new private directory, refusing absolute paths, drive letters, `..`, backslashes, symlinks, duplicate or case-colliding names, more than 5,000 entries or 512 MiB expanded. Require exactly one top folder, and every file to match `MANIFEST.sha256` with no extras. `SOURCE.txt` must name the indexed version.
6. **Preflight** version, platform, revision, schema, and `restart_required`.
7. **Journal** the intended changes and copies of everything that will be replaced, flushed to disk.
8. **Activate** by rename within the same filesystem. Only management files listed for the platform are touched.
9. **Health check** the activated manager (it parses, reports the expected version and reads the existing settings read-only).
10. **Commit** the journal, or on any failure before commit restore the previous files.

A crash or power loss before commit is undone by step 2; after commit nothing is undone automatically.

## Running servers

A management update does not stop, start or restart a game server. If the signed asset says `restart_required`, the Update Center shows `restart_reason` and refuses to continue while any server runs unless the administrator confirms; it then uses the existing save-checked stop, or waits for a scheduled window. Unattended updates never stop a server.

## Data that is never touched

Server settings and credentials, identities and worlds, player data, roles, plugins and their data, backups, wipe and backup schedules, startup registrations, remote profiles, notification settings and history. Rollback restores management files (and reverses a settings migration from its own saved copy). It never restores world data.

## Commands

`update-center` opens the menu. Subcommands on both platforms: `check`, `status`, `notes [VERSION]`, `install [VERSION]`, `from FILE.zip` (expects `update-index.json` and `.sig` beside the file), `channel [NAME]`, `schedule [HH:MM|off]`, `auto [on|off]`, `notifications [on|off]`, `rollback`, `history`, `diagnose`. Notifications and automatic installation are both **off** until turned on. With notifications off and no schedule, nothing contacts the network unless the administrator asks.

The existing `update` command keeps its meaning: it updates the Rust game.

## State

- Ubuntu: `/etc/rust-dedicated/update/` (root-owned): settings, highest sequence, journal, history, retained previous manager and unit files. One manager serves all instances.
- Windows: `%LOCALAPPDATA%\WildCat Studio\RustServerUpdates\` for settings, staging and history; each server's `management` folder keeps its own previous copy and journal entry. One update covers every server owned by the current user; a server that cannot be updated safely right now is reported and left unchanged.

## Scheduling a release that needs a restart

`schedule-restart VERSION HH:MM` approves one version, pinned to its archive hash, for one run at the chosen time. Only that run may stop servers. `schedule-restart off`, a rollback, or a missed window cancels the approval. On Ubuntu this uses `rust-manager-restart.{service,timer}`, unattended installs use `rust-manager-update.{service,timer}`, and `rust-manager-recover.service` undoes an unfinished update at boot.

## Publishing a signed release (maintainer)

One-time, on an offline or otherwise trusted computer. Keep the private key and its passphrase out of the repository, CI and chat, and keep a second copy somewhere safe.

1. Create the key: `openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -aes-256-cbc -out release-signing.pem`
2. Print its public half: `python3 tools/sign_update_index.py public release-signing.pem wildcat-1`
3. Put that output in both `ubuntu/update-trust.json` and `windows/update-trust.json`, through a reviewed pull request, before building the release that should be able to update itself.

For each release:

1. Build the archives with `tools/package.py` and note their sizes and SHA-256 values.
2. Write `update-index.json` with a higher `sequence`, an `expires` date and the new release entry.
3. Sign it: `python3 tools/sign_update_index.py sign release-signing.pem update-index.json`
4. Publish the archives first, check they download, then publish the index and `.sig` on the `update-index` branch under `v1/`.

To revoke a key, release a trust file without it, signed by a key that is still trusted. If every trusted key is lost or compromised, administrators need a manual upgrade from a package they verify themselves.
