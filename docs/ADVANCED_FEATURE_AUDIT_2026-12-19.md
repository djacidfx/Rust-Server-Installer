# Advanced feature and quality-of-life audit — 2026-12-19

**Status:** Planning and investigation only; not a claim of missing implementation or release-qualified behavior. **Owner approval, independent review, local checks and real-system qualification remain required.**

## Scope and evidence
Reviewed public README, docs/PLATFORMS.md, docs/OPERATIONS.md, docs/QUALIFICATION.md, release notes and the 18 open issues returned by GitHub on December 19, 2026. This is a feature-gap and integration audit, **not a line-by-line source-code or exploit audit**. Confirm existing implementation and tests before creating implementation tickets. Do not advertise proposed features as shipped.

## Release policy
- **RC3:** Complete already approved Update Center, interruption/rollback, Windows/Ubuntu real-system and client checks, accessibility, documentation, independent review and owner release decision. Add scope only if a verified security/data-loss/correctness defect requires it.
- **Stable 2.0.0 safety assessment:** Investigate ADV-001–003 for interactions with current operations; classify actual defects separately from optional enhancements.
- **2.0.1 candidate:** Prioritize preflight/resource guidance, evidence-based readiness, Server Doctor, drift and safe change previews after RC3.
- **2.1.0+:** Multi-server orchestration, remote-host capabilities, migration, templates and delegated operations. Keep existing #65 remote/RCON security gates.

## Findings register

| ID | Priority | Proposal | Existing coordination | Suggested disposition |
|---|---|---|---|---|
| RSI-ADV-001 | P0 | Unified maintenance transaction coordinator | Existing #131, #20, #28 | Review for release blocker only if actual correctness risk is demonstrated |
| RSI-ADV-002 | P0 | Recovery drills and recovery objectives | Existing #20 | Investigate before stable release; larger automation deferred |
| RSI-ADV-003 | P0 | Update compatibility advisor | Existing #131, #65 | Safety review before stable release; full advisor later |
| RSI-ADV-004 | P1 | Resource and capacity forecasting | Existing #19, prerequisites docs | 2.0.1 candidate |
| RSI-ADV-005 | P1 | End-to-end readiness states | Existing #17, #66 | Qualification first; UI later |
| RSI-ADV-006 | P1 | Configuration drift detection | Existing #19 | 2.0.1 candidate |
| RSI-ADV-007 | P1 | Rule-based diagnostic workflows | Existing #17, #19 | 2.0.1 candidate |
| RSI-ADV-008 | P1 | Coordinated maintenance policies | Existing #20, #131 | 2.0.1 candidate |
| RSI-ADV-009 | P1 | Plugin dependency and conflict inventory | Existing #50, #65 | 2.0.1/2.1.0 candidate |
| RSI-ADV-010 | P1 | Multi-server resource orchestration | Existing #28 | 2.1.0 candidate |
| RSI-ADV-011 | P1 | Reproducible server templates | #19, #28 | 2.1.0+ |
| RSI-ADV-012 | P1 | Guided server migration | #28, #65 | 2.1.0+ |
| RSI-ADV-013 | P1 | Secret lifecycle management | #21, #65 | Security review |
| RSI-ADV-014 | P1 | Delegated administrator permissions | #65 | 2.1.0+ |
| RSI-ADV-015 | P1 | Structured administrative audit log | #21, #65 | 2.1.0+ |
| RSI-ADV-016 | P1 | Change-impact preview | #20, #131 | 2.0.1 candidate |
| RSI-ADV-017 | P2 | Alert correlation and suppression | #50 | 2.1.0+ |
| RSI-ADV-018 | P2 | Performance baselines | #50 | 2.1.0+ |
| RSI-ADV-019 | P2 | Plugin performance profiling | #50 | 2.1.0+ |
| RSI-ADV-020 | P1 | World and save integrity prechecks | #20 | 2.0.1 candidate |
| RSI-ADV-021 | P2 | Map preview and planning | #18, #65 | 2.1.0+ |
| RSI-ADV-022 | P2 | Rust+ companion setup assistant | #17 | 2.1.0+ |
| RSI-ADV-023 | P2 | Server listing assistant | #17 | 2.0.1/2.1.0 |
| RSI-ADV-024 | P2 | Notification templates and routing | #50 | 2.1.0+ |
| RSI-ADV-025 | P2 | Headless automation interface | #19 | 2.1.0+ |
| RSI-ADV-026 | P2 | Accessibility and localization | #19, #66 | Incremental |
| RSI-ADV-027 | P2 | Maintenance history dashboard | #131 | 2.0.1+ |
| RSI-ADV-028 | P2 | Privacy-reviewed support bundle | #19, #21 | 2.0.1+ |

## Investigation and acceptance guidance

### RSI-ADV-001 — Unified maintenance transaction coordinator
**Priority:** P0 · **Related:** Existing #131, #20, #28 · **Disposition:** Review for release blocker only if actual correctness risk is demonstrated

**Proposed behavior / investigation:** Coordinate update, wipe, backup, restore, rollback, framework and scheduled jobs through durable per-server state machines; define locking, cancellation, commit points, restart recovery and cross-server isolation.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-002 — Recovery drills and recovery objectives
**Priority:** P0 · **Related:** Existing #20 · **Disposition:** Investigate before stable release; larger automation deferred

**Proposed behavior / investigation:** Isolated test-restore with save/world/plugin/identity verification; track evidenced recovery point/time objectives; distinguish checksums from successful restores.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-003 — Update compatibility advisor
**Priority:** P0 · **Related:** Existing #131, #65 · **Disposition:** Safety review before stable release; full advisor later

**Proposed behavior / investigation:** Record Rust/framework/plugin version and source, distinguish verified/unknown compatibility, preview impacts and stage safe updates; never infer compatibility from version alone.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-004 — Resource and capacity forecasting
**Priority:** P1 · **Related:** Existing #19, prerequisites docs · **Disposition:** 2.0.1 candidate

**Proposed behavior / investigation:** Forecast RAM, disk for staging/backups, CPU pressure, I/O and per-server budgets using measurements; advisory not guarantees.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-005 — End-to-end readiness states
**Priority:** P1 · **Related:** Existing #17, #66 · **Disposition:** Qualification first; UI later

**Proposed behavior / investigation:** Separate process running, ports listening, query responding, initialized and real-client joined; record evidence and startup timeline.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-006 — Configuration drift detection
**Priority:** P1 · **Related:** Existing #19 · **Disposition:** 2.0.1 candidate

**Proposed behavior / investigation:** Detect manual changes to configuration/plugins, distinguish generated files, offer reviewed diff and safe reconciliation.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-007 — Rule-based diagnostic workflows
**Priority:** P1 · **Related:** Existing #17, #19 · **Disposition:** 2.0.1 candidate

**Proposed behavior / investigation:** Extend Server Doctor with evidence-based symptom trees, redacted reports and confidence qualifiers; no unsupported certainty.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-008 — Coordinated maintenance policies
**Priority:** P1 · **Related:** Existing #20, #131 · **Disposition:** 2.0.1 candidate

**Proposed behavior / investigation:** Player-aware maintenance windows, warnings, DST/missed-run behavior, bounded retries and emergency escalation.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-009 — Plugin dependency and conflict inventory
**Priority:** P1 · **Related:** Existing #50, #65 · **Disposition:** 2.0.1/2.1.0 candidate

**Proposed behavior / investigation:** Detect known dependencies/conflicts and unknowns; optional reversible quarantine; preserve plugin data.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-010 — Multi-server resource orchestration
**Priority:** P1 · **Related:** Existing #28 · **Disposition:** 2.1.0 candidate

**Proposed behavior / investigation:** Host-wide resource budgets, staggered starts, global port reservation and coordinated schedules.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-011 — Reproducible server templates
**Priority:** P1 · **Related:** #19, #28 · **Disposition:** 2.1.0+

**Proposed behavior / investigation:** Validated, versioned templates without secrets; dry-run before applying.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-012 — Guided server migration
**Priority:** P1 · **Related:** #28, #65 · **Disposition:** 2.1.0+

**Proposed behavior / investigation:** Export/import with OS-specific paths, permissions, identity, service and data validation.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-013 — Secret lifecycle management
**Priority:** P1 · **Related:** #21, #65 · **Disposition:** Security review

**Proposed behavior / investigation:** Protected storage, redaction, rotation and credential scoping for webhooks/remote management.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-014 — Delegated administrator permissions
**Priority:** P1 · **Related:** #65 · **Disposition:** 2.1.0+

**Proposed behavior / investigation:** Least-privilege actions and capability boundaries; not equivalent to in-game moderators.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-015 — Structured administrative audit log
**Priority:** P1 · **Related:** #21, #65 · **Disposition:** 2.1.0+

**Proposed behavior / investigation:** Record actor, target, operation, outcome and safe metadata without secrets.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-016 — Change-impact preview
**Priority:** P1 · **Related:** #20, #131 · **Disposition:** 2.0.1 candidate

**Proposed behavior / investigation:** Before destructive action list affected servers/files/data, backup state, reversibility and downtime.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-017 — Alert correlation and suppression
**Priority:** P2 · **Related:** #50 · **Disposition:** 2.1.0+

**Proposed behavior / investigation:** Deduplicate incidents, rate-limit notifications and preserve escalation.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-018 — Performance baselines
**Priority:** P2 · **Related:** #50 · **Disposition:** 2.1.0+

**Proposed behavior / investigation:** Compare FPS, player load and resource trends with known-good periods.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-019 — Plugin performance profiling
**Priority:** P2 · **Related:** #50 · **Disposition:** 2.1.0+

**Proposed behavior / investigation:** Use available evidence to attribute resource impact; never invent per-plugin measurements.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-020 — World and save integrity prechecks
**Priority:** P1 · **Related:** #20 · **Disposition:** 2.0.1 candidate

**Proposed behavior / investigation:** Check expected files, size anomalies and backup availability without assuming full semantic validity.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-021 — Map preview and planning
**Priority:** P2 · **Related:** #18, #65 · **Disposition:** 2.1.0+

**Proposed behavior / investigation:** Map metadata, seed presets and storage implications with verified provenance.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-022 — Rust+ companion setup assistant
**Priority:** P2 · **Related:** #17 · **Disposition:** 2.1.0+

**Proposed behavior / investigation:** Guide optional Rust+ ports, authentication and network exposure without enabling by default.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-023 — Server listing assistant
**Priority:** P2 · **Related:** #17 · **Disposition:** 2.0.1/2.1.0

**Proposed behavior / investigation:** Validate hostname, tags, query-port readiness and client-visible status.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-024 — Notification templates and routing
**Priority:** P2 · **Related:** #50 · **Disposition:** 2.1.0+

**Proposed behavior / investigation:** Separate owner/moderator channels, severity, rate limits and privacy.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-025 — Headless automation interface
**Priority:** P2 · **Related:** #19 · **Disposition:** 2.1.0+

**Proposed behavior / investigation:** Validated dry-run CLI, machine-readable output, idempotence and safe unattended boundaries.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-026 — Accessibility and localization
**Priority:** P2 · **Related:** #19, #66 · **Disposition:** Incremental

**Proposed behavior / investigation:** Plain text, screen readers, keyboard-only, locale-ready messages and novice usability tests.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-027 — Maintenance history dashboard
**Priority:** P2 · **Related:** #131 · **Disposition:** 2.0.1+

**Proposed behavior / investigation:** Durable history of update/wipe/restore outcomes with correlation IDs.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

### RSI-ADV-028 — Privacy-reviewed support bundle
**Priority:** P2 · **Related:** #19, #21 · **Disposition:** 2.0.1+

**Proposed behavior / investigation:** Redacted logs, environment details and consent-based export.

**Acceptance gate:** Identify existing implementation and tests first; document affected Windows/Ubuntu paths, data-safety boundaries, negative tests and user-visible documentation. Require independent review and owner acceptance before release.

## Issue reconciliation
- #6, #17, #19, #20, #28 and #50 include historical original Setup.bat / rc.1 descriptions. Reconcile each checklist against current source and tested head; do not close on README claims alone.
- #65 already owns post-2.0.0 roadmap and remote administration; do not duplicate those proposals.
- #66 remains the sole release-qualification source of truth; provisional reports do not equal accepted evidence.
- #131 owns Update Center trust, signing and transactional work; ADV-001/003 should integrate with its design, not compete.

## Mandatory safeguards
No silent global package/firewall changes, no automatic destructive repair, no secrets in diagnostics, no unsupported compatibility claims, no public RCON exposure, no bypass of signature verification, and no direct release from planning artifacts. New work must respect protected `main` and use reviewed PRs.
