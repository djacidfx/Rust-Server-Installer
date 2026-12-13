# Security and administrators

[← Networking](Networking-and-Connections) · [Backups →](Backups-and-Recovery)

## Granting administrator rights

From the server console, use your own **17-digit SteamID64**:

```text
ownerid 12345678901234567 "Admin Name"
writecfg
```

For a moderator:

```text
moderatorid 12345678901234567 "Moderator Name"
writecfg
```

Replace the example SteamID with the real account ID. Reconnect if permissions do not take effect immediately. Grant the minimum access needed.

## RCON protection

- Generate a long, unique password.
- Restrict network access to trusted administration locations.
- Do not commit secrets to the repository or share them in bug reports.
- Protect generated configuration and process invocation details.
- Rotate credentials after accidental exposure.
- Disable remote administration if you do not use it.

## Host hardening

Run the game process with the least privileges supported by the platform. Keep Windows/Ubuntu security updates current, limit firewall openings, and do not run downloaded mods as an administrator without understanding their privileges.

## Plugins and frameworks

Oxide/uMod and Carbon compatibility varies by Rust version. Obtain frameworks/plugins from trusted publishers, inspect their permissions and dependencies, and test updates on a disposable server first. A plugin that runs code on your server is not “just a config file.”

## Incident checklist

If an administrator credential leaks: restrict access, rotate the secret, inspect logs, remove unauthorized permissions, validate world/config integrity, and restore a known-good backup if needed. Record the event without reposting the secret.

## Least privilege applies to automation

A scheduled backup or wipe task should operate only on the intended server and files. Never grant global filesystem permissions just to make a script stop complaining.
