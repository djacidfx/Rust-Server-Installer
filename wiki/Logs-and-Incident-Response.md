# Logs, incidents and diagnosing server failures

[Home](Home) · [Troubleshooting](Troubleshooting) · [Security](Security-and-Administrators)

## Collect useful evidence

Record the time and time zone, OS, Rust build, installed framework and plugins, server identity, operation attempted, exact error, and whether players were connected. Keep relevant startup, application, service, framework, and network logs.

**Sanitize before sharing:** RCON secrets, API tokens, private IPs, player identifiers where unnecessary, paid plugin files, and personal data. Do not paste an entire configuration file publicly without reviewing it.

## Incident severity

**Critical:** Lost/corrupt world, unauthorized administrative access, exposed credentials, destructive job targeting the wrong identity. **High:** Server unavailable, update rollback failure, failed backup before scheduled wipe. **Medium:** Plugin crashes, listing failure, performance regression. **Low:** Cosmetic display or documentation issue.

## First response

1. Stop any scheduled destructive jobs.
2. Preserve current logs and a copy of the affected files.
3. If compromise is suspected, restrict management access and rotate credentials.
4. Identify the last known-good backup and matching build/framework versions.
5. Reproduce safely on a disposable instance.
6. Restore only after confirming the correct target identity and backup integrity.
7. Document the cause and prevention step.

## Plugin troubleshooting sequence

Disable newly added plugins **one at a time** on a test server, check compilation/dependency errors, verify permission names, compare configuration to plugin documentation, and inspect disk/memory pressure. Avoid “fixing” one bad plugin by granting administrator privileges to everything.

## Reporting to WildCat Studio

Use the [issue tracker](https://github.com/djacidfx/Rust-Server-Installer/issues). Include reproducible steps and sanitized evidence. A screenshot of an error is useful; a screenshot containing your RCON password is an entirely different kind of report.
