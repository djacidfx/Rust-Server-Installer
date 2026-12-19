# RC3 qualification status — development evidence

> **Unreleased candidate; not an RC3 download or release approval.** I am keeping the published **2.0.0-rc.2** documentation and warnings intact. Results below are reports from the ongoing Codex qualification session, not my independently accepted release evidence. I will update this tracker only after checking the corresponding logs, artifact hashes, exact candidate commit and independent review.

## Evidence reported on 2026-12-19

| Area | Reported result | Acceptance status |
|---|---|---|
| Windows published RC2 → RC3 upgrade | Codex reported successful real Rust server upgrade on Windows 11 using PowerShell 7.6.11, with existing Oxide plugin, world, settings and backup retained | **Provisional**; exact candidate SHA, archive hash, logs and reviewer sign-off required |
| Ubuntu published RC2 → RC3 upgrade | Codex reported a successful retry following an initial failure; plugin, world, settings and backup retained | **Provisional**; retain initial failure, correction, retest logs and reviewer sign-off |
| Windows interrupted update recovery | Codex reported four interruption conditions and successful recovery; newer Update Center file inspected | **Provisional**; verify exact starting revision and installed revision |
| Ubuntu interrupted update recovery | Codex reported four interruption conditions, including before/after commit-point behavior | **Provisional**; verify exact starting revision and installed revision |
| Cross-platform rollback cases | Codex reported 16 recovery cases across Windows and Ubuntu | **Provisional**; reconcile case inventory and distinct conditions before accepting total |
| Retired signing key / malformed signature | Codex reported rejected invalid signatures and retired keys | **Provisional**; review trust-root and key-handling evidence without exposing secrets |

## Required before I approve publication

- [ ] Record the exact **RC3 source commit SHA**, candidate artifact hashes, signing-key identifiers (public only), environment, dates and test commands.
- [ ] Attach redacted Windows and Ubuntu test logs and identify which observations used a real Rust server rather than test doubles.
- [ ] Preserve the Ubuntu initial failure, root cause, corrective commit and successful retry; confirm the fix was tested on the final candidate.
- [ ] Independently review upgrade preservation and backup/restore integrity, including plugin settings/data, identity, worlds and scheduling.
- [ ] Verify clean installation and lifecycle on both platforms, not just upgrades; distinguish port listening, query response and actual client join.
- [ ] Complete required Windows PowerShell 5.1 and 7 paths, permissions, non-admin behavior, cancellation, disk pressure and recovery scenarios as specified in [qualification procedure](QUALIFICATION.md).
- [ ] Confirm networking, in-game player join, owner/moderator permissions, update/wipe safety and any outstanding release blockers in [release readiness #66](https://github.com/djacidfx/Rust-Server-Installer/issues/66).
- [ ] Obtain independent reviewer acceptance and my explicit publication approval. I will not publish RC3 based on this tracker alone.

## Publication and synchronization

The [offline HTML handbook](../Rust_Server_Administrator_Handbook.html), [Windows guide](../windows/README.md), [Ubuntu guide](../ubuntu/README.md), [platform matrix](PLATFORMS.md), [release notes](../RELEASE_NOTES.md) and README describe the **published RC2** release unless explicitly labeled otherwise. The online handbook, Wiki, website product page and existing downloadable RC2 archives are **separate publication surfaces**; this source-repository change does not update or verify those surfaces. I will reconcile them with the exact release artifact before approving RC3.

### Prerequisite guidance

Before installation, I recommend [system requirements and read-only preflight checks](SYSTEM_REQUIREMENTS.md). The optional [Windows](../windows/Test-Prerequisites.ps1) and [Ubuntu](../ubuntu/check-prerequisites.sh) preflight scripts are repository tools and should not be represented as included in previously published RC2 ZIP archives without inspecting those archives. They do not automatically install dependencies.
