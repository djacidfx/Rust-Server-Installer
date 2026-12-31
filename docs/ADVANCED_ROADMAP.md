# Advanced capabilities roadmap (proposed)

I am tracking **proposals**, not committing to delivery dates or claiming shipped features. I will continue to use the authoritative release gates in [issue #66](https://github.com/djacidfx/Rust-Server-Installer/issues/66), Update Center [#131](https://github.com/djacidfx/Rust-Server-Installer/issues/131), and the existing post-release roadmap [#65](https://github.com/djacidfx/Rust-Server-Installer/issues/65).

Updated 2026-12-31: 2.0.0 is a frozen, qualified candidate awaiting signing and publication. It is not published. None of the ADV items is approved.

| Stage | Priority | Work | Gate |
|---|---|---|---|
| 2.0.0 (frozen, unpublished) | Release | No ADV items. Signing and publication, including the Update Center production feed | #66 and my approval |
| 2.0.1 approved scope (#65) | Approved | Editor additions and search, custom map fingerprint check, map caching, change-history ordering, complete uninstall. Implemented on the development branch; not released as 2.0.1 | Review, local checks, real-system qualification, my approval |
| After 2.0.0, safety assessment | P0 investigation | ADV-001 transaction coordination; ADV-002 recovery drills; ADV-003 compatibility checks | No assessment is recorded yet. A confirmed data-loss, security or correctness defect gets its own fix |
| 2.0.1 proposals (not approved) | P1 | ADV-004 to 008, ADV-016, ADV-020, ADV-023, ADV-028 | Acceptance into scope first, then design review, platform parity assessment, tests, docs |
| 2.1.0 approved scope (#65) | Approved | Remote maintenance. In development (#166 and #167 open); not tried on a real host or panel | Real host and panel trials, independent review, my approval |
| 2.1.0+ proposals | P1/P2 | ADV-009 to 015, ADV-017 to 019, ADV-021, ADV-022, ADV-024 to 027 | Capability matrix, secure remote-host model, independent review |

## My next engineering steps
1. I have added an implemented / partly / not implemented status for each finding to the register. I will map each one to specific code, tests and issues, and mark deferred or not applicable where that applies.
2. For ADV-001–003, I will build threat and failure-mode scenarios covering concurrent operations, interrupted writes, restore integrity and Rust/framework/plugin compatibility. Record reproducible defects in separate targeted issues.
3. I will reconcile historical open issues (#6, #17, #19, #20, #28, #50) without bulk closing or rewriting evidence.
4. I will break accepted proposals into small implementation issues only after design acceptance; include platform-specific acceptance tests, documentation and regression gates.
5. I will update the README, handbook and Wiki only after features ship and are qualified.

I have documented the details in my [full findings register](ADVANCED_FEATURE_AUDIT_2026-12-19.md).
