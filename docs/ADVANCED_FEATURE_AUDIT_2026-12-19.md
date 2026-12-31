# Advanced feature and quality-of-life audit — 2026-12-19

**Status:** I am recording these proposals for investigation and planning. I am not claiming that a capability is absent or release-qualified. I require independent review, local checks, real-system qualification and my final approval before release.

**Updated 2026-12-31:**

- 2.0.0 is a frozen, qualified candidate (`e1d38166`, [PR #159](https://github.com/djacidfx/Rust-Server-Installer/pull/159)) awaiting signing and publication. It is not published. No third release candidate was published; 2.0.0-rc.2 is still the recommended download. [Issue #66](https://github.com/djacidfx/Rust-Server-Installer/issues/66) records what the qualification covered and what remains unverified.
- The Update Center is implemented in that unpublished 2.0.0. Its production signed feed is unverified.
- The 2.0.0 features are frozen. No assessment of ADV-001 to 003 is recorded, so I have moved them after 2.0.0. That move is not a finding that they are safe or unnecessary.
- The approved 2.0.1 scope in [#65](https://github.com/djacidfx/Rust-Server-Installer/issues/65) is the editor additions and search, the custom map fingerprint check, map caching, change-history ordering and complete uninstall. The ADV items proposed for 2.0.1 below are not part of that scope.
- Remote maintenance for 2.1.0 has been implemented on development branches, with further changes in open pull requests [#166](https://github.com/djacidfx/Rust-Server-Installer/pull/166) and [#167](https://github.com/djacidfx/Rust-Server-Installer/pull/167). It has not been tried on a real host or panel.
- The repository has 19 open issues.

## Scope and evidence
I reviewed the public README, docs/PLATFORMS.md, docs/OPERATIONS.md, docs/QUALIFICATION.md, release notes and the 18 open issues returned by GitHub on December 19, 2026. This is my feature-gap and integration audit, **not a line-by-line source-code or exploit audit**. I will confirm existing implementation and tests before creating implementation tickets. I will not advertise proposed features as shipped.

## Release policy
- **2.0.0:** The feature set is frozen. What remains is signing, publication and my approval, tracked in #66. No ADV item is added to it. A verified security, data-loss or correctness defect would be handled under #66.
- **2.0.1:** The approved scope is in #65. I may propose preflight and resource guidance, readiness, Server Doctor, drift and change preview work (ADV items) for it, but none of that is approved.
- **2.1.0+:** I plan to consider multi-server orchestration, migration, templates and delegated operations. Remote maintenance is already approved in #65 and is separate from these proposals. I will retain the #65 RCON security gate.

## Findings register

The status column is my reading of the unpublished 2.0.0 source and guides on 2026-12-31. It is not a qualification result and does not cover development branches. "Partly" means related behavior exists, not that the proposal is met. None of these is approved as an ADV item, whatever its status.

| ID | Priority | Proposal | Existing coordination | Suggested disposition | Status in 2.0.0 |
|---|---|---|---|---|---|
| RSI-ADV-001 | P0 | Unified maintenance transaction coordinator | Existing #131, #20, #28 | After 2.0.0; assess for defects | Partly: operation locks and recovery journals, not one coordinator |
| RSI-ADV-002 | P0 | Recovery drills and recovery objectives | Existing #20 | After 2.0.0; larger automation deferred | Not implemented: backup verification only; no recovery drills or objectives |
| RSI-ADV-003 | P0 | Update compatibility advisor | Existing #131, #65 | After 2.0.0; full advisor later | Partly: framework versions shown with compatibility warnings; no advisor |
| RSI-ADV-004 | P1 | Resource and capacity forecasting | Existing #19, prerequisites docs | 2.0.1 proposal | Partly: disk space checks and memory warnings; no forecasting |
| RSI-ADV-005 | P1 | End-to-end readiness states | Existing #17, #66 | 2.0.1 proposal; qualification first, UI later | Partly: process, ports, startup and console checks; no client-joined state |
| RSI-ADV-006 | P1 | Configuration drift detection | Existing #19 | 2.0.1 proposal | Partly: checks of specific files; no general drift detection or diff |
| RSI-ADV-007 | P1 | Rule-based diagnostic workflows | Existing #17, #19 | 2.0.1 proposal | Partly: Server Doctor; no symptom trees |
| RSI-ADV-008 | P1 | Coordinated maintenance policies | Existing #20, #131 | 2.0.1 proposal | Partly: scheduled wipes and update windows with warnings; no single policy |
| RSI-ADV-009 | P1 | Plugin dependency and conflict inventory | Existing #50, #65 | 2.1.0+ | Partly: plugin list, enable and disable; no dependency or conflict detection |
| RSI-ADV-010 | P1 | Multi-server resource orchestration | Existing #28 | 2.1.0+ | Partly: port and folder separation between servers; no resource budgets |
| RSI-ADV-011 | P1 | Reproducible server templates | #19, #28 | 2.1.0+ | Partly: presets, saved configurations and clone; no versioned templates |
| RSI-ADV-012 | P1 | Guided server migration | #28, #65 | 2.1.0+ | Partly: export, import, archive and clone; no guided migration between systems |
| RSI-ADV-013 | P1 | Secret lifecycle management | #21, #65 | 2.1.0+ (security review) | Partly: webhook address stored privately and left out of reports; no full lifecycle |
| RSI-ADV-014 | P1 | Delegated administrator permissions | #65 | 2.1.0+ | Not implemented: in-game owner and moderator roles are not delegated administration |
| RSI-ADV-015 | P1 | Structured administrative audit log | #21, #65 | 2.1.0+ | Partly: settings and update history; no actor-based audit log |
| RSI-ADV-016 | P1 | Change-impact preview | #20, #131 | 2.0.1 proposal | Partly: previews and confirmation phrases for some actions |
| RSI-ADV-017 | P2 | Alert correlation and suppression | #50 | 2.1.0+ | Partly: limits on repeated notices; no correlation |
| RSI-ADV-018 | P2 | Performance baselines | #50 | 2.1.0+ | Partly: player and server FPS history; no baselines |
| RSI-ADV-019 | P2 | Plugin performance profiling | #50 | 2.1.0+ | Not implemented: no plugin profiling |
| RSI-ADV-020 | P1 | World and save integrity prechecks | #20 | 2.0.1 proposal | Partly: backup verification and save confirmation; no world integrity precheck |
| RSI-ADV-021 | P2 | Map preview and planning | #18, #65 | 2.1.0+ | Partly: saved maps, seeds and rotation; no map preview |
| RSI-ADV-022 | P2 | Rust+ companion setup assistant | #17 | 2.1.0+ | Not implemented: Rust+ stays disabled; no setup assistant |
| RSI-ADV-023 | P2 | Server listing assistant | #17 | 2.0.1 proposal or 2.1.0+ | Partly: port and network reports; no listing assistant |
| RSI-ADV-024 | P2 | Notification templates and routing | #50 | 2.1.0+ | Not implemented: one webhook with fixed messages |
| RSI-ADV-025 | P2 | Headless automation interface | #19 | 2.1.0+ | Partly: command-line commands; no dry-run or machine-readable interface |
| RSI-ADV-026 | P2 | Accessibility and localization | #19, #66 | 2.1.0+ (incremental) | Partly: plain display mode and keyboard use; English only, screen reader use unverified |
| RSI-ADV-027 | P2 | Maintenance history dashboard | #131 | 2.1.0+ | Partly: update and settings history; no dashboard |
| RSI-ADV-028 | P2 | Privacy-reviewed support bundle | #19, #21 | 2.0.1 proposal or later | Partly: support report of selected facts, nothing is sent; no logs and no consent-based export |

## Investigation and acceptance guidance

### RSI-ADV-001 — Unified maintenance transaction coordinator
**Priority:** P0 · **Related:** Existing #131, #20, #28 · **Disposition:** After 2.0.0; assess for defects

**What I want investigated:** Coordinate update, wipe, backup, restore, rollback, framework and scheduled jobs through durable per-server state machines; define locking, cancellation, commit points, restart recovery and cross-server isolation.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-002 — Recovery drills and recovery objectives
**Priority:** P0 · **Related:** Existing #20 · **Disposition:** After 2.0.0; larger automation deferred

**What I want investigated:** Isolated test-restore with save/world/plugin/identity verification; track evidenced recovery point/time objectives; distinguish checksums from successful restores.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-003 — Update compatibility advisor
**Priority:** P0 · **Related:** Existing #131, #65 · **Disposition:** After 2.0.0; full advisor later

**What I want investigated:** Record Rust/framework/plugin version and source, distinguish verified/unknown compatibility, preview impacts and stage safe updates; never infer compatibility from version alone.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-004 — Resource and capacity forecasting
**Priority:** P1 · **Related:** Existing #19, prerequisites docs · **Disposition:** 2.0.1 proposal

**What I want investigated:** Forecast RAM, disk for staging/backups, CPU pressure, I/O and per-server budgets using measurements; advisory not guarantees.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-005 — End-to-end readiness states
**Priority:** P1 · **Related:** Existing #17, #66 · **Disposition:** 2.0.1 proposal; qualification first, UI later

**What I want investigated:** Separate process running, ports listening, query responding, initialized and real-client joined; record evidence and startup timeline.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-006 — Configuration drift detection
**Priority:** P1 · **Related:** Existing #19 · **Disposition:** 2.0.1 proposal

**What I want investigated:** Detect manual changes to configuration/plugins, distinguish generated files, offer reviewed diff and safe reconciliation.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-007 — Rule-based diagnostic workflows
**Priority:** P1 · **Related:** Existing #17, #19 · **Disposition:** 2.0.1 proposal

**What I want investigated:** Extend Server Doctor with evidence-based symptom trees, redacted reports and confidence qualifiers; no unsupported certainty.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-008 — Coordinated maintenance policies
**Priority:** P1 · **Related:** Existing #20, #131 · **Disposition:** 2.0.1 proposal

**What I want investigated:** Player-aware maintenance windows, warnings, DST/missed-run behavior, bounded retries and emergency escalation.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-009 — Plugin dependency and conflict inventory
**Priority:** P1 · **Related:** Existing #50, #65 · **Disposition:** 2.1.0+

**What I want investigated:** Detect known dependencies/conflicts and unknowns; optional reversible quarantine; preserve plugin data.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-010 — Multi-server resource orchestration
**Priority:** P1 · **Related:** Existing #28 · **Disposition:** 2.1.0+

**What I want investigated:** Host-wide resource budgets, staggered starts, global port reservation and coordinated schedules.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-011 — Reproducible server templates
**Priority:** P1 · **Related:** #19, #28 · **Disposition:** 2.1.0+

**What I want investigated:** Validated, versioned templates without secrets; dry-run before applying.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-012 — Guided server migration
**Priority:** P1 · **Related:** #28, #65 · **Disposition:** 2.1.0+

**What I want investigated:** Export/import with OS-specific paths, permissions, identity, service and data validation.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-013 — Secret lifecycle management
**Priority:** P1 · **Related:** #21, #65 · **Disposition:** Security review

**What I want investigated:** Protected storage, redaction, rotation and credential scoping for webhooks/remote management.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-014 — Delegated administrator permissions
**Priority:** P1 · **Related:** #65 · **Disposition:** 2.1.0+

**What I want investigated:** Least-privilege actions and capability boundaries; not equivalent to in-game moderators.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-015 — Structured administrative audit log
**Priority:** P1 · **Related:** #21, #65 · **Disposition:** 2.1.0+

**What I want investigated:** Record actor, target, operation, outcome and safe metadata without secrets.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-016 — Change-impact preview
**Priority:** P1 · **Related:** #20, #131 · **Disposition:** 2.0.1 proposal

**What I want investigated:** Before destructive action list affected servers/files/data, backup state, reversibility and downtime.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-017 — Alert correlation and suppression
**Priority:** P2 · **Related:** #50 · **Disposition:** 2.1.0+

**What I want investigated:** Deduplicate incidents, rate-limit notifications and preserve escalation.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-018 — Performance baselines
**Priority:** P2 · **Related:** #50 · **Disposition:** 2.1.0+

**What I want investigated:** Compare FPS, player load and resource trends with known-good periods.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-019 — Plugin performance profiling
**Priority:** P2 · **Related:** #50 · **Disposition:** 2.1.0+

**What I want investigated:** Use available evidence to attribute resource impact; never invent per-plugin measurements.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-020 — World and save integrity prechecks
**Priority:** P1 · **Related:** #20 · **Disposition:** 2.0.1 proposal

**What I want investigated:** Check expected files, size anomalies and backup availability without assuming full semantic validity.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-021 — Map preview and planning
**Priority:** P2 · **Related:** #18, #65 · **Disposition:** 2.1.0+

**What I want investigated:** Map metadata, seed presets and storage implications with verified provenance.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-022 — Rust+ companion setup assistant
**Priority:** P2 · **Related:** #17 · **Disposition:** 2.1.0+

**What I want investigated:** Guide optional Rust+ ports, authentication and network exposure without enabling by default.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-023 — Server listing assistant
**Priority:** P2 · **Related:** #17 · **Disposition:** 2.0.1 proposal or 2.1.0+

**What I want investigated:** Validate hostname, tags, query-port readiness and client-visible status.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-024 — Notification templates and routing
**Priority:** P2 · **Related:** #50 · **Disposition:** 2.1.0+

**What I want investigated:** Separate owner/moderator channels, severity, rate limits and privacy.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-025 — Headless automation interface
**Priority:** P2 · **Related:** #19 · **Disposition:** 2.1.0+

**What I want investigated:** Validated dry-run CLI, machine-readable output, idempotence and safe unattended boundaries.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-026 — Accessibility and localization
**Priority:** P2 · **Related:** #19, #66 · **Disposition:** Incremental

**What I want investigated:** Plain text, screen readers, keyboard-only, locale-ready messages and novice usability tests.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-027 — Maintenance history dashboard
**Priority:** P2 · **Related:** #131 · **Disposition:** 2.1.0+

**What I want investigated:** Durable history of update/wipe/restore outcomes with correlation IDs.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

### RSI-ADV-028 — Privacy-reviewed support bundle
**Priority:** P2 · **Related:** #19, #21 · **Disposition:** 2.0.1 proposal or later

**What I want investigated:** Redacted logs, environment details and consent-based export.

**Acceptance gate:** I will first identify existing implementation and tests, document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. I require independent review and my approval before release.

## Issue reconciliation
- #6, #17, #19, #20, #28 and #50 include historical original Setup.bat / rc.1 descriptions. I will reconcile each checklist against current source and tested head; I will not close issues based on README claims alone.
- #65 already owns the post-2.0.0 roadmap, the approved 2.0.1 scope and remote maintenance; I will not duplicate those proposals.
- #66 remains the sole release-qualification source of truth; I will not treat provisional reports as accepted evidence.
- #131 owns Update Center trust, signing and transactional work. That work is implemented in the unpublished 2.0.0; signing and the production feed remain open. I want ADV-001 and ADV-003 to build on its design, not compete with it.

## Mandatory safeguards
I will not allow silent global package/firewall changes, automatic destructive repair, secrets in diagnostics, unsupported compatibility claims, public RCON exposure, signature-verification bypasses or releases based only on planning artifacts. I require reviewed pull requests and compliance with protected `main`.
