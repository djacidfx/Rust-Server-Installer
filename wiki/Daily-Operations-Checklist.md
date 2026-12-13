# Daily, weekly, and monthly operations

[Home](Home) · [Updates](Updates-and-Maintenance) · [Backups](Backups-and-Recovery)

## Daily (5–10 minutes)

- Check server availability and a real client connection if possible.
- Review recent crash/error logs and mod framework startup.
- Verify last backup **completed successfully** and destination has space.
- Check disk, memory, CPU, and unusual network traffic.
- Review moderation incidents and staff access changes.
- Confirm the next wipe/update time and time zone.

## Weekly

- Read Rust and framework release notes.
- Review plugin updates and dependencies.
- Inspect backup retention and test one recent archive.
- Check firewall/RCON exposure and any unexpected admin grants.
- Compare performance metrics to the baseline.
- Confirm the public description and wipe policy are accurate.

## Monthly / before a major wipe

- Restore a full backup into a disposable instance.
- Review and rotate exposed or aging credentials.
- Audit plugin inventory, paid licenses, and abandoned dependencies.
- Verify scheduled maintenance handles missed jobs and overlapping tasks safely.
- Review hosting costs and capacity.

## Maintenance announcement template

```text
Server maintenance: [date/time + timezone]
Expected downtime: [duration]
Changes: [Rust update / plugin update / map wipe / blueprint wipe]
Backup completed: [yes/no]
Status updates: [community channel]
```

A scheduled task that silently deletes a world is not “automation.” It is a surprise event.
