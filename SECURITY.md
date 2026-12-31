# Security and recovery

Keep the machine firewall enabled. The wizard should run in an ordinary Windows account. Ubuntu elevates package and service administration but runs SteamCMD and Rust as a dedicated account. Never install into an existing server tree or a directory controlled by another user. Keep the trusted scripts private and inspect them before execution.

The installer uses anonymous Steam access. It does not need a personal Steam password. The locally generated private configuration is not proof of functioning RCON. Build 27241826 reported RCON disabled when given server.cfg alone. The installer never supplies that credential in the process command line. Keep remote administration closed. Do not publish server.cfg, player records, raw logs, backups, diagnostic archives or private addresses.

Stop before offline work. Treat copies and previous installations as sensitive. SHA-256 detects accidental changes when the manifest is trustworthy. It does not protect a backup from an attacker who can replace the manifest too. Store a separately protected copy, limit access and practice recovery in isolation.

Supported versions: 2.0.0 is supported. Earlier pre-releases (2.0.0-rc.1 and 2.0.0-rc.2) are not, and the 2.0.1 beta and 2.1.0 alpha previews are not supported for production.

For a suspected security issue, use private vulnerability reporting on GitHub when available or contact [WildCat Studio](https://wildcatstudio.us/) for a private channel first. Provide only sanitized version, operating system, action and outcome. Never post credentials or personal server data in public issues.
