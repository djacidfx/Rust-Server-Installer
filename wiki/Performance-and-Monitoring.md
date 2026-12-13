# Performance and monitoring

[Home](Home) · [Modded operations](Modded-Server-Operations) · [Troubleshooting](Troubleshooting)

A server with 200 plugins and no baseline is not “optimized.” It's an experiment with a player count.

## Establish a baseline

Record Rust build, OS, CPU, **free RAM**, disk type, map size, entity count, player count, plugins, and server log error rate. Test with vanilla first where practical. Change **one variable at a time** and keep results.

## Monitor

- CPU utilization and saturation, not just average percentage.
- Memory use, swapping, and out-of-memory events.
- Disk free space, write latency, and log growth.
- Network throughput, packet loss, and player latency.
- World save duration and startup time.
- Plugin exceptions, long-running hooks, repeated timers, and database operations.
- Backup duration, success rate, and restore test age.

## Ubuntu diagnostics

Run these on the **host shell**, not in the Rust console:

```bash
free -h
df -h
uptime
ss -lunp
journalctl --since "1 hour ago" --no-pager
```

Some commands need appropriate permissions; `journalctl` may include unrelated services, so filter to your server service when known. Do not publish logs without sanitizing credentials.

## Windows diagnostics

Use Task Manager or Resource Monitor for CPU/RAM/disk; PowerShell `Get-Process` and `Get-NetUDPEndpoint` can help inspect processes and UDP bindings. Verify which process owns a port before changing settings.

## Typical bottlenecks

Large maps increase memory and world-generation costs. Many NPC/event plugins can increase CPU load. Excessive logging or frequent saves can stress disks. Slow plugin databases may cause intermittent lag. Network problems can resemble server lag; test them separately.

## Change discipline

1. Back up and record a baseline.
2. Make one change.
3. Reproduce the same workload.
4. Compare metrics and player experience.
5. Keep or revert the change.

**Avoid random “performance flags” copied from outdated forum posts.** Unsupported startup flags do not become effective because they look technical.
