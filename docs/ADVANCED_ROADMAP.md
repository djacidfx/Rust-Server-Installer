# Advanced capabilities roadmap (proposed)

I am tracking **proposals**, not committing to delivery dates or claiming shipped features. I will continue to use the authoritative release gates in [issue #66](https://github.com/djacidfx/Rust-Server-Installer/issues/66), Update Center [#131](https://github.com/djacidfx/Rust-Server-Installer/issues/131), and the existing post-release roadmap [#65](https://github.com/djacidfx/Rust-Server-Installer/issues/65).

| Stage | Priority | Candidates | Gate |
|---|---|---|---|
| RC3 completion | Release blocking only | Existing qualification and Update Center work; no automatic feature expansion | Evidence on exact candidate SHA, independent review, owner approval |
| Stable 2.0.0 safety assessment | P0 investigation | ADV-001 transaction coordination; ADV-002 recovery drills; ADV-003 compatibility checks | Escalate to release blocker only if confirmed data-loss/security/correctness defect |
| 2.0.1 candidate | P1 | ADV-004–008, ADV-016, ADV-020, ADV-023, ADV-028 | Design review, platform parity assessment, tests, docs |
| 2.1.0+ | P1/P2 | ADV-009–015, ADV-017–019, ADV-021–022, ADV-024–027 | Capability matrix, secure remote-host model, independent review |

## My next engineering steps
1. I will map every finding to current code, tests and issues. Classify **already implemented / partial / missing / deferred / not applicable**.
2. For ADV-001–003, I will build threat and failure-mode scenarios covering concurrent operations, interrupted writes, restore integrity and Rust/framework/plugin compatibility. Record reproducible defects in separate targeted issues.
3. I will reconcile historical open issues (#6, #17, #19, #20, #28, #50) without bulk closing or rewriting evidence.
4. I will break accepted proposals into small implementation issues only after design acceptance; include platform-specific acceptance tests, documentation and regression gates.
5. I will update the README, handbook and Wiki only after features ship and are qualified.

I have documented the details in my [full findings register](ADVANCED_FEATURE_AUDIT_2026-12-19.md).
