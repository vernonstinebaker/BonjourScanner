# BonjourScanner Backlog (Local Markdown Tracking)

Date Generated: 2025-09-13  
Last Updated: 2025-09-15  
Scope: Hardening, performance, concurrency, test coverage, developer experience.

## Definition of Done (Global)
- Builds clean (no new warnings/errors) on macOS + iOS simulator targets used by tests.
- Tests: new/changed logic covered; entire suite green.
- No blocking calls on main actor; async code follows Swift guidelines.
- Structured logging (no raw `print()` for runtime behavior).
- No sensitive data beyond MAC (MAC OK; consider future anonymization toggle).
- Public API surface documented when behavior changes; complex logic commented.
- Small, reviewable commits; main always green (trunk-based, no long-lived branches).
- No avoidable duplication; concurrency safety (actors / Sendable) validated.
- BACKLOG.md status table updated in same commit as code changes (advance status: pending -> in_progress -> done).
- Existing tests not removed without rationale + replacement.

## Status Legend
`pending` | `in_progress` | `blocked` | `done`

## Backlog Status Table
| Key    | Title                                           | P  | Status      | Owner | Last Update | Notes |
|--------|-------------------------------------------------|----|-------------|-------|-------------|-------|
| BJS-1  | Remove Thread.sleep in ARPService               | P0 | done        |       | 2025-09-13  | Completed: async-only ARP APIs, removed Thread.sleep |
| BJS-2  | Subnet Scan Cancellation (core)                 | P1 | done        |       | 2025-09-13  | Core + cancellation test scaffolding added |
| BJS-4  | DeviceMutation + View Store foundation          | P0 | done        |       | 2025-09-14  | Unified async mutation stream (no Combine bridge); incremental store complete |
| BJS-3  | AsyncSequence Device Deltas                     | P1 | done        |       | 2025-09-14  | Repository emits CRUD; store injects classificationUpdated; tests added |
| BJS-5  | Classification dedupe coordinator               | P1 | done        |       | 2025-09-14  | Implemented debounce (50ms), tests added; vendor + ARP main blocking reduced |
| BJS-6  | Async vendor lookup pipeline                    | P2 | done        |       | 2025-09-14  | VendorLookupService actor + async enrichment tests |
| BJS-7  | Log level system                                | P1 | done        |       | 2025-09-14  | Filtering + persistence tests added |
| BJS-8  | ARP log batching                                | P2 | pending     |       | -           | After BJS-7 |
| BJS-9  | Metrics overlay (basic)                         | P2 | pending     |       | -           | After BJS-7 |
| BJS-10 | IP heuristics centralization                    | P1 | done        |       | 2025-09-15  | Before BJS-18 |
| BJS-11 | Service label compiler                          | P2 | done        |       | 2025-09-15  | Done: unified compiler, overflow pills, configurable limit + settings redesign |
| BJS-12 | BonjourService resolve path tests               | P1 | done        |       | 2025-09-15  | Resolve + dedupe tests, stability adjustments (timeouts/readiness) |
| BJS-13 | Subnet scan cancellation test                   | P1 | done        |       | 2025-09-14  | Integration test active under ENABLE_EXTENDED_TESTS (BJS-13) |
| BJS-14 | Offline merge integrity tests                   | P2 | pending     |       | -           |         |
| BJS-15 | Performance baseline tests                      | P2 | pending     |       | -           |         |
| BJS-16 | ContentView modularization                      | P2 | pending     |       | -           |         |
| BJS-17 | Precomputed service pills cache                 | P3 | done        |       | 2025-09-15  | Synchronous cached compiler (hits/misses) |
| BJS-18 | Async method renaming cleanup                   | P3 | done        |       | 2025-09-15  | Removed redundant Async suffix methods; unified sync/async usage |
| BJS-19 | Sendable & isolation audit                      | P3 | in_progress |       | 2025-09-16  | ARPCache + SnapshotIO + @MainActor Bonjour/Logging; remaining cleanup tests pending |
| BJS-20 | ARP capability state surface                    | P2 | pending     |       | -           |         |
| BJS-21 | Network profile + iCloud sync info              | P3 | pending     |       | -           |         |
| BJS-22 | Metrics actor                                   | P2 | pending     |       | -           | After BJS-7 |
| BJS-23 | Update PLAN.md post-consolidation               | P2 | pending     |       | -           | After BJS-4/10 |
| BJS-24 | CONTRIBUTING.md (trunk workflow)                | P3 | pending     |       | -           | After core patterns stable |
| BJS-25 | Legacy Bonjour test rewrite                     | P1 | done        |       | 2025-09-15  | After BJS-3/4; replace skipped legacy tests |

---
## Item Details

### BJS-1 Remove Thread.sleep in ARPService (P0)
Goal: Eliminate synchronous blocking in ARP MAC/device discovery.
Acceptance:
- No `Thread.sleep` in project code (allowable only in tests if needed).
- `getMAC` & `discoverDevice` async-only; legacy sync annotated deprecated (if temporarily retained) or removed.
- Subnet scan uses async path exclusively.
- Test ensures MAC resolution not blocking main (time-bound expectation).
Tasks: 1A refactor getMAC, 1B refactor discoverDevice, 1C update AppModel, 1D add async non-block test.

### BJS-2 Subnet Scan Cancellation (Core) (P1)
Goal: Graceful cancellation mid-scan without leaked processes.
Acceptance:
- Scan loop checks `Task.isCancelled` and exits quickly (< one IP iteration latency).
- Spawned processes terminated when cancelled.
- Integration test (BJS-13) passes once written.
Tasks: 2A cancellable process helper, 2B integration cancel test (may align with BJS-13), 2C metrics deferred.

### BJS-3 AsyncSequence Device Deltas (P1)
Goal: Replace duplicate Combine subscriptions with single async delta stream.
Acceptance:
- Repository emits `DeviceMutation` deltas.
- UI layer consumes without rebuilding full map each event.
- Removed redundant sinks in `AppModel`.
Tasks: 3A mutation prototype, 3B snapshot adapter, 3C remove old sinks, 3D mutation application tests.

### BJS-4 DeviceMutation + View Store Foundation (P0)
Goal: Single source-of-truth snapshot built from mutations.
Acceptance:
- `DeviceMutation` enum in place.
- View-facing store rebuilds state incrementally.
- No unnecessary `getDevices()` full copies after each mutation.
Tasks: 4A enum + publish, 4B store rename/adapt, 4C classification single-device trigger, 4D remove full fetches, 4E allocation benchmark.

### BJS-5 Classification Dedupe Coordinator (P1)
Goal: Prevent redundant classification bursts.
Acceptance: Rapid (≤50 ms) repeated updates collapse to one classification per device key.
Tasks: actor with debounce set, test for 5 rapid updates.

### BJS-6 Async Vendor Lookup Pipeline (P2)
Goal: Non-blocking vendor enrichment.
Acceptance: OUI lookups occur off main; device vendor appended asynchronously; test verifies eventual enrichment.

### BJS-7 Log Level System (P1)
Goal: Structured log verbosity control.
Acceptance: `LogLevel` enum; filtering honored; all existing logs categorized.
Deferred: dedicated filtering test until after stabilization (or include as BJS-7C).

### BJS-8 ARP Log Batching (P2)
Goal: Reduce log noise by summarizing bursts.
Acceptance: Batch size config (default 10); flush on batch full or scan end; summary includes counts.

### BJS-9 Metrics Overlay (P2)
Goal: Lightweight runtime insight for debugging.
Acceptance: Overlay or footer shows key counters; toggled via UI control.

### BJS-10 IP Heuristics Centralization (P1)
Goal: DRY selection of best display IP + ordering.
Acceptance: Single utility used by Device, BonjourService, sorting logic; tests verify priority ordering.

### BJS-11 Service Label Compiler (P2)
Goal: Single logic for rendering service pills.
Acceptance: UI components use shared compiler; optional overflow handling.

### BJS-12 BonjourService Resolve Path Tests (P1)
Goal: Confidence in resolve dedupe/merge.
Acceptance: Stub NetService harness; tests for dedupe cooldown & existing device merge.

### BJS-13 Subnet Scan Cancellation Test (P1)
Goal: Validate cancellation mechanics.
Acceptance: Cancelling scan stops new device updates; ensure test executes fast (< couple seconds).

### BJS-14 Offline Merge Integrity Tests (P2)
Acceptance: `firstSeen` preserved; `lastSeen` cleared on offline merge; MAC not overwritten.

### BJS-15 Performance Baseline Tests (P2)
Acceptance: Synthetic 500 resolves processed under target mean classification latency (define threshold after measurement); baseline documented here.

### BJS-16 ContentView Modularization (P2)
Acceptance: Extracted filter state + list section; no functional regression.

### BJS-17 Precomputed Service Pills Cache (P3)
Acceptance: Reduced recomputation; instrumented before/after render count delta documented.

### BJS-18 Async Method Renaming Cleanup (P3)
Acceptance: Remove redundant `Async` suffixes; deprecation shims where needed; build free of related warnings (except intentionally deprecations).

### BJS-19 Sendable & Isolation Audit (P3)
Acceptance: Concurrency warnings resolved; `@unchecked Sendable` only with justification comment.

### BJS-20 ARP Capability State (P2)
Acceptance: Enum surfaced in UI (full/limited/unavailable) based on tool availability + error paths.

### BJS-21 Network Profile + iCloud Sync Info (P3)
Acceptance: Display active network prefix and last successful iCloud sync time.

### BJS-22 Metrics Actor (P2)
Acceptance: Actor maintains counters; integrated with overlay/logging.

### BJS-23 Update PLAN.md (P2)
Acceptance: PLAN.md reflects mutation-based flow diagram & new store naming; includes device classification extension steps.

### BJS-24 CONTRIBUTING.md (P3)
Acceptance: Document trunk-based workflow, commit format, test strategy, DoD summary.

### BJS-25 Legacy Bonjour Test Rewrite (P1)
Goal: Replace skipped legacy resolution/classification tests with mutation-stream aligned suite.
Acceptance:
- Removed XCTSkip markers from three legacy tests (classification update, resolve happy path, dedupe cooldown) and replaced by new tests.
- New tests validate: (1) mutation emission on resolve, (2) dedupe cooldown respects re-resolve after clear, (3) classification integration with mutation flow.
- No direct NetService stubbing; uses new async mutation API surface.
Tasks: 25A identify obsolete code paths, 25B design mutation test harness, 25C implement three replacement tests, 25D remove legacy artifacts.

---
## Dependencies (Simplified)
- BJS-1 → BJS-2, BJS-4, BJS-3
- BJS-4 → BJS-3, BJS-5, BJS-25
- BJS-3 → BJS-25
- BJS-7 → BJS-8, BJS-9, BJS-22
- BJS-10 → BJS-18
- BJS-2 → BJS-13

---
## Risks & Mitigations
| Risk | Impact | Mitigation | Related |
|------|--------|-----------|---------|
| Over-refactor data layer | Medium | Stage: 4A/4B before deeper changes | BJS-4 |
| Classification race conditions | High | Coordinator + stress test | BJS-5 |
| Log noise persists | Medium | Enforce levels + batching | BJS-7/8 |
| Process cancellation complexity | Medium | Cancellable wrapper + targeted test | BJS-2/13 |
| API churn warnings | Low | Deprecation shims, rename last | BJS-18 |

---
## Metrics (Post-Implementation Tracking)
- `resolveLatencyMS` (avg, p95)
- `arpDiscoverSuccessRate`
- `classificationRunsPerDevice`
- `logLinesPerMinute` (debug level)
- `memorySnapshotKB` (after synthetic 500 devices)

Add collection hooks during BJS-22; document baseline in this file.

---
## Trunk-Based Workflow
- Implement one backlog item (or logical sub-slice) per commit when feasible.
- Commit message: `BJS-<id>: <why-oriented summary>` (e.g., `BJS-10: Centralize IP heuristics to cut duplicate logic`).
- If partial progress required: include `Partial` in message; avoid leaving main red.
- Run build + tests locally before commit (consider pre-commit hook).
- Update status table in same commit as code change.

### Suggested Pre-Commit Checks (manual or hook)
- `xcodebuild -project BonjourScanner.xcodeproj -scheme BonjourScanner -sdk macosx -configuration Debug test`
- Grep for forbidden patterns: `Thread.sleep`, stray `print(` (non-test code).

---
## Open Questions
- Adopt `@Observable` macro early vs. after mutation stream? (Potential new item if decided.)
- Introduce `swift-format` or `SwiftLint`? (Add new item if chosen.)
- MAC anonymization option needed? (Security/compliance review.)

---
(End of Backlog)
