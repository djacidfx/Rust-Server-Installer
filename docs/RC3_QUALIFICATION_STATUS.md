# RC3 qualification status

**RC3 is unreleased.** I still recommend the [published RC2 prerelease](https://github.com/djacidfx/Rust-Server-Installer/releases/tag/v2.0.0-rc.2) for testing. I have not approved RC3 for publication. I track the remaining work in [release readiness #66](https://github.com/djacidfx/Rust-Server-Installer/issues/66).

## Live upgrades on 19–20 December 2026

I tested a manual upgrade from the published RC2 archives (commit `f7982e96aae985e7738298a63ddb556acb8f7b38`) to [#150](https://github.com/djacidfx/Rust-Server-Installer/pull/150) at `1a56b4d4fa11ea8e0843d60c4f0e2b38130fdd01`. These results are **provisional pending independent review**. I used disposable guests running real Rust Dedicated Servers. Both Windows shells used the same Windows archives in separate guests.

| Guest | RC2 archive SHA-256 | RC3 test archive SHA-256 | Result |
|---|---|---|---|
| Windows 11, standard account, Windows PowerShell 5.1 and PowerShell 7.6.11 | `f53c4f831ab5c32dae9ae60a167ab2dc82b095f14280502459a852ba671e2927` | `fe2a4db40c45791a828507f9a40eb393b3bdff1893e5146028b4f3d0c16e103a` | Passed |
| Ubuntu 24.04 | `347e6d964b9c3d374ff8a8a6a866643a295fb186152f77878b3a889b189c02dd` | `e3e56cc916b9caa1ddc82a66cd6952ba413dee1cafedf0de33a668e8c2a04fce` | Passed |

On both systems I verified the installed manager and public verification file against the package. The world, settings and plugin files stayed unchanged. Startup and backup schedules remained configured. The server started with the retained Oxide plugin, saved on stop and restored the original world from the RC2 backup. I did not test a production-signed update or a player connection in these trials.

The package trusts either public key, `wildcat-1` or `wildcat-2`. I used disposable keys for signature tests. The native Windows PowerShell 5.1 and PowerShell 7.6.11 Update Center tests used simulated updates at `1107791684d46f4188d5233f45f98cf61c3c32f1`. The next commit corrected an Ubuntu test fixture. The Windows code and test script were unchanged.

## Additional checks on the same #150 archives

I verified the following results against the saved reports. Independent review is pending.

| Real-system check | Ubuntu 24.04 | Windows 11 PowerShell 5.1 | Windows 11 PowerShell 7.6.11 |
|---|---|---|---|
| Clean installation and start, restart and saved stop | Passed | Passed | Passed |
| Windows launcher opens and exits on request | Inapplicable | Passed | Passed |
| Manual upgrade from published RC1 and restore of its backup | Passed | Passed | Passed |
| Manual upgrade from published RC2 and restore of its backup | Passed | Passed | Passed |
| Interrupted update and rollback | 8 passed | 8 passed | 8 passed |
| Separate offline update and ordinary rollback | Passed | Passed | Passed on retry |
| Manager update with two running servers | Passed | Passed on four-core retest, earlier failures below | Passed |
| Installation and maintenance selection | 9 passed | 9 passed | 9 passed |
| HTTPS resume and scheduled Update Center activation | Passed | Passed | Passed |

For the Update Center trials I added a disposable verification key to the starting revision 11 test package and signed an offline index with the matching temporary key. I left the revision 12 archives unchanged. In each environment I tested a manager process kill at the health check and three virtual power cuts at journal creation, the health check and commit. I repeated these four cases during rollback. That gives **24 interruption cases** across three environments. These are separate from the earlier trials below.

Recovery preserved the starting manager before commit and the target manager after commit. I verified the world files, settings, backups, journal cleanup and saved shutdown after a fresh start. Rollback restored revision 11 and retained the newer world and revision 12 trust file. The earlier test signer stayed retired.

The first Windows offline trial timed out waiting for the guest agent while creating the clean checkpoint. It never reached installation. A fresh guest passed with unchanged limits. All three offline trials rejected an unrelated signer and a one-byte change to the archive.

## Windows PowerShell 5.1 two-server retest

**I retained the earlier failures.** In three runs the update took 97.449, 79.518 and 146.402 seconds. The game saves every 60 seconds. Four files changed on each server, including three save files. My second run missed its comparison window because the test used the wrong shell identifier. After I corrected the test, all four paths on each server also changed during 100 seconds without an update. That overlap does not establish who wrote the files during activation. I kept all three failures. See [two-server isolation #28](https://github.com/djacidfx/Rust-Server-Installer/issues/28).

In a fourth Windows PowerShell 5.1 trial on 20 December I recorded file access during activation. The update took 62.754 seconds. On both servers all four changed paths also changed during the 100-second control. The Windows audit showed write or delete access by the matching RustDedicated process on all four paths and no other observed writer. That points to normal autosaves overlapping the comparison. The strict comparison still failed. I found no evidence of manager corruption, but the trace cannot establish that every write was observed.

The original guest presented four single-core sockets. Windows reported two usable logical processors. In a fresh guest with the same four virtual CPUs presented as one socket, Windows and PowerShell saw all four. The first activation took 14.157 seconds with no world differences. The audit query failed on the empty event window before I could verify the remaining checks. I kept that failed run.

I corrected the observer to require audit events from both games during the control and to evaluate activation separately. The full retest passed. Four paths per world changed during the control. Activation took 16.873 seconds, with no audited writes and no changes to either complete world. Both games saved on stop. I kept the same save interval and all file comparisons. This result applies to the four-core profile. The slower profile still overlaps autosaves.

In the completed passing runs on all three environments both games kept their process identities and UDP listeners. Settings and backups matched. The full world hashes also matched on Ubuntu and PowerShell 7. Ubuntu also saved during service shutdown and reboot. No player was connected.

## Supplemental checks on 20 December

The nine checks per environment cover clean installation, backup and restore with export and retention, daily backups, manual and scheduled wipes, Oxide plugin management, migration to Carbon and return to vanilla, configuration repair and automatic game updates. The game was current. I lowered the recorded build number by one in each disposable guest to simulate availability. The native scheduler, backup, update to build 27502668 and restart were real. I did not observe two different Steam builds.

For the separate Update Center check, I used a disposable signer and an isolated HTTPS service in each guest. I interrupted the transfer at 1 MiB. With automatic installation off, the scheduled check left the manager and partial download alone. With installation on, the native scheduler resumed at byte 1048576 and installed the unchanged revision 12 package. I verified trust, process continuity, listeners, settings, backups and a saved stop. This tests the revision 11 downloader. Production hosting, mirror recovery and an online upgrade starting from revision 12 remain unverified.

## Earlier evidence and corrections

I keep the following results with [#139](https://github.com/djacidfx/Rust-Server-Installer/pull/139) at `82bf205705dc0ab9b82641de48503f9a1d049a9b`. Its review recorded acceptance with notes. That review does not cover #150 or approve a release.

- The first Ubuntu RC2 upgrade trial timed out at startup. The test created a root-owned plugin directory. I corrected the test to let the game initialize Oxide first and verified the retry. The later RC2 trials above used that correction.
- On each platform I interrupted an update from manager revision 11 to 12 and a rollback from 12 to 11. Each direction covered a process interruption at the health check and three power cuts, at journal creation, at the health check and after commit. That gives eight update cases and eight rollback cases across both platforms. Before commit, recovery kept the starting revision. After commit, it kept the target revision. The world, settings and verified backup survived.
- The first Windows rotation run failed when the test passed extra arguments to the scheduled wrapper. I kept that failure and verified the retry using the wrapper's documented interface. The disposable signing tests rejected a retired key and malformed signatures. I track the key rotation trials and retests in [Update Center #131](https://github.com/djacidfx/Rust-Server-Installer/issues/131).

## Additional trials on December 21

On #150 at `1a56b4d4fa11ea8e0843d60c4f0e2b38130fdd01`, I verified game updates and rollback with Oxide 2.0.8159 and Carbon production_build on Ubuntu 24.04.5 and Windows 11 using Windows PowerShell 5.1 and PowerShell 7.6.11. I checked the world, settings, plugin source and data. The first Ubuntu Oxide run timed out. I corrected how the test account creates plugin directories and the focused retry passed. The Carbon release tag can change.

I traced the observed Unity certificate failures to a network block page. Local server startup succeeded while those requests failed. I still need a licensed player to verify online behavior during final qualification. See [certificate troubleshooting](OPERATIONS.md#if-the-server-reports-a-certificate-error).

## Before I approve publication

- [ ] Record the final integrated commit, archive hashes, environments, commands and redacted results for the [real-system procedure](QUALIFICATION.md). Repeat interruption, rollback and data preservation checks on those exact packages.
- [ ] Complete the remaining platform matrix, including permissions, cancellation, disk pressure, connected updates and unattended scheduling. Verify plugin settings and data separately from plugin loading.
- [ ] Check the startup message, UDP listeners, local console response and an actual player join separately. Easy Anti-Cheat blocked the Ubuntu client trial. Use a compatible licensed client to verify joining, player rights and persistence. The latest clean installs recorded Unity TLS or certificate messages on both platforms. Keep validation enabled while investigating network filtering.
- [ ] Verify update and wipe safeguards, finish the required local checks and obtain independent acceptance of the exact revisions. Keep production signing and publication on hold until I authorize each step.

## Reading the guides

The [offline handbook](../Rust_Server_Administrator_Handbook.html), [Windows guide](../windows/README.md) and [Ubuntu guide](../ubuntu/README.md) in this branch describe the unpublished RC3 candidate. For [RC2](https://github.com/djacidfx/Rust-Server-Installer/releases/tag/v2.0.0-rc.2), use the guides in its download. Read the [release notes](../RELEASE_NOTES.md) and [system requirements](SYSTEM_REQUIREMENTS.md) before installing.
