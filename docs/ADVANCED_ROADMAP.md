# Advanced capabilities roadmap (proposed)

This document tracks **proposals**, not committed delivery dates or shipped features. The authoritative current release gates remain [issue #66](https://github.com/djacidfx/Rust-Server-Installer/issues/66), Update Center [#131](https://github.com/djacidfx/Rust-Server-Installer/issues/131), and the existing post-release roadmap [#65](https://github.com/djacidfx/Rust-Server-Installer/issues/65).

| Stage | Priority | Candidates | Gate |
|---|---|---|---|
| RC3 completion | Release blocking only | Existing qualification and Update Center work; no automatic feature expansion | Evidence on exact candidate SHA, independent review, owner approval |
| Stable 2.0.0 safety assessment | P0 investigation | ADV-001 transaction coordination; ADV-002 recovery drills; ADV-003 compatibility checks | Escalate to release blocker only if confirmed data-loss/security/correctness defect |
| 2.0.1 candidate | P1 | ADV-004–008, ADV-016, ADV-020, ADV-023, ADV-028 | Design review, platform parity assessment, tests, docs |
| 2.1.0+ | P1/P2 | ADV-009–015, ADV-017–019, ADV-021–022, ADV-024–027 | Capability matrix, secure remote-host model, independent review |

## Immediate engineering triage
1. Map every finding to current code, tests and issues. Classify **already implemented / partial / missing / deferred / not applicable**.
2. For ADV-001–003, build threat and failure-mode scenarios covering concurrent operations, interrupted writes, restore integrity and Rust/framework/plugin compatibility. Record reproducible defects in separate targeted issues.
3. Reconcile historical open issues (#6, #17, #19, #20, #28, #50) without bulk closing or rewriting evidence.
4. Break accepted proposals into small implementation issues only after design acceptance; include platform-specific acceptance tests, documentation and regression gates.
5. Update README/handbook/Wiki only as features actually ship and are qualified.

See [full findings register](ADVANCED_FEATURE_AUDIT_2026-12-19.md).
