# BonjourScanner ROADMAP
_Last Updated: 2025-09-10_

## 0. Purpose
Self-contained execution plan. After each discrete step: implement → build (no warnings) → update this file → commit. Enables continuity even if session context is lost.

## 1. Guiding Principles
- Small, safe increments (avoid big-bang rewrites)
- Separation of concerns (discovery, classification, formatting, persistence, UI)
- Deterministic & explainable heuristics before any ML exploration
- Tests precede risky structural changes
- Minimal dependencies (prefer stdlib / system frameworks)
- Observability & export readiness (logs, snapshot persistence)

## 2. Milestone History
| Milestone | Date | Summary |
|-----------|------|---------|
| Bootstrap (pre-refactor) | earlier | Monolithic BonjourScanner handled all responsibilities. |
| Step 1 | 2025-09-10 | Added NetworkInfoService; interface priority (Wi‑Fi en0 > other en* > eth* > others); removed stale nested ServiceInfo references; build cleaned. |
| Step 2 | 2025-09-10 | Added Pause / Resume / Refresh UI controls (ContentView) wired to scanner; decoupled from lifecycle; build verified. |

## 3. Current Sprint (Steps 1–4)
| Step | Goal | Status | Acceptance Criteria |
|------|------|--------|---------------------|
| 1 | Interface selection heuristic | DONE | Correct prioritized IPv4 chosen; clean build. |
| 2 | Pause / Resume / Refresh controls | DONE | Buttons toggle state; refresh restarts only when not paused. |
| 3 | Finalize separation + baseline tests | DONE | Classifier centralized; formatter authoritative; unit tests pass. |
| 4 | Maintain living roadmap | ACTIVE | Updated after each step. |

## 4. Step 3 Detailed Tasks
### 3.a DeviceClassifier Integration
- Remove any legacy/duplicate classify paths in BonjourScanner.
- Preserve confidence escalation semantics.
- Attach reasoning string to each device (for UI / export).
- Update BonjourScanner to use DeviceClassifier.classify() exclusively.

### 3.b ServiceNameFormatter Enforcement
- Audit for ad-hoc display name logic and replace with formatter.
- Ensure consistent naming across: standard ports, alternate ports, AirPlay, IPP/Printer, SSH, SMB, HTTP(S).
- Update all service display logic to use ServiceInfo.displayName.

### 3.c Baseline Unit Tests
| Area | Cases |
|------|-------|
| ServiceNameFormatter | HTTP 80 vs 8080; HTTPS 443 vs 8443; SSH 22; AirPlay; IPP/Printer; generic fallback. |
| DeviceClassifier | HomePod (AirPlay+RAOP+HAP); Apple TV (AirPlay + model hint); Printer (IPP + _printer._tcp); Mac (hostname + vendor); Unknown fallback; confidence precedence. |
| BonjourScanner | Device creation, service resolution, MAC/vendor lookup, classification application. |

### 3.d Code Quality Gates
- Run linting and type checking after changes
- Ensure zero new warnings introduced
- Verify all tests pass before commit |

### 3.d Implementation Details
- Update BonjourScanner.applyClassification() to use DeviceClassifier.classify()
- Remove any duplicate classification logic in BonjourScanner
- Ensure ServiceInfo.displayName is used throughout UI components
- Add unit tests for BonjourScanner device creation and classification
- Test edge cases: devices with no services, unknown services, mixed service types

### 3.e Completion Gate
- All above tests green.
- Zero new warnings.
- Code builds successfully on both macOS and iOS targets.
- ROADMAP updated / committed.

**Definition of Done for All Steps:**
Before committing any code changes, the application MUST build successfully without any errors or warnings. This ensures code quality and prevents regressions.

## 5. Step 4: Architecture Preparation
| Step | Goal | Status |
|------|------|--------|
| 4.1 | Extract DeviceRepository (actor-based) | DONE |
| 4.2 | Add LoggingService with ring buffer | DONE |
| 4.3 | Implement SnapshotStore for persistence | DONE |
| 4.4 | Create view models for UI separation | DONE |
| 4.5 | Fix code formatting and warnings | DONE | Resolved all warnings: 19 formatting issues in BonjourScanner.swift + 4 Swift 6 isolation warnings in SnapshotStore

## 7. Post-Sprint Phases
### Phase A: Core Decomposition ✅ COMPLETED
Component | Responsibility | Status | Notes
----------|----------------|--------|------
OUILoader | Parse oui.csv → vendor map | ✅ Done | Thread-safe class with concurrent queue
DeviceRepository | Thread-safe device mutations | ✅ Done | Actor-based repository integrated into BonjourScanner
LoggingService | Ring buffer logs | ✅ Done | Already integrated with 400 message capacity
SnapshotStore | Persist last scan snapshot | ✅ Done | JSON persistence with save/load methods

### Phase B: View Models ✅ COMPLETED
- DevicesViewModel (search/filter/sort + derived counts) ✅ Done
- DeviceDetailViewModel (service grouping, icon logic, formatting) ✅ Done
- Integration into ContentView and DeviceDetailView ✅ Done

### Phase C: Network & Address Enhancements
- IPv6 best address display + toggle.
- Interface label per IP (en0, en1, etc.).

### Phase D: Persistence & Offline
- Snapshot load on launch; stale indicator until live updates.
- Passive mode (no auto scan until user triggers).

### Phase E: UX Enhancements
- Status indicator (Scanning / Paused / Refreshing).
- JSON export (devices + services + reasoning + timestamp).
- Dynamic filter chips (device type, vendor, service type).

### Phase F: Advanced Classification
- Signal contribution breakdown (explainability list).
- Strategy plug-in (heuristic vs optional ML).
- User override JSON for persistent custom labels.

### Phase G: Testing Expansion
Area | Goal
-----|-----
Matrix Classification | Exhaust service permutations.
Performance | 500 synthetic devices under time budget.
Concurrency | Stress DeviceRepository for race detection.
Persistence | Snapshot round-trip fidelity tests.
Exporter | JSON schema backward compatibility.

### Phase H: Quality & Tooling
- Optional SwiftFormat / lint after structural stabilization.
- Diagnostics overlay (device/service counts, memory estimate).

## 8. Classification Heuristic Snapshot
Priority order (strong → weak):
1. Service signatures (AirPlay+RAOP+HAP → HomePod; IPP + _printer._tcp → Printer)
2. Model TXT hints (model / deviceModel)
3. Hostname regex (macbook|imac|iphone|ipad|appletv|homepod)
4. Vendor OUI tie-breaker
5. Fallback Unknown

Confidence mapping:
- High: canonical combo / ≥2 strong signals
- Medium: strong + weak
- Low: single weak or partial
- Unknown: no signals

## 9. Testing Strategy Overview
Stage | Scope | Trigger
------|-------|-------
Baseline | Formatter + classifier | Step 3
Core | Repository + snapshot + exporter | After Phase A/C
Expansion | Matrix + performance + concurrency | After stable core
Continuous | Fast subset (future CI) | Every commit

## 10. Risks & Mitigations
| Risk | Impact | Mitigation |
|------|--------|------------|
| Legacy classification remnants | Conflicts / incorrect output | Centralize & delete after parity tests. |
| UI logic bloat | Hard refactors later | Introduce view models early. |
| Repo indirection slowdown | Perceived lag | Benchmark before/after; optimize or revert. |
| Incomplete OUI coverage | Misclassification bias | Graceful "Unknown Vendor" fallback. |
| Premature ML scope creep | Delayed core stability | Gate with explicit milestone & ROI. |

## 11. File Ownership (Current)
File | Role
-----|-----
BonjourScanner.swift | Discovery orchestration + aggregation
ServiceInfo.swift | Immutable service model
ServiceNameFormatter.swift | Pure naming logic
DeviceClassifier.swift | Classification heuristics
NetworkInfoService.swift | SSID + primary IP selection
ContentView.swift | UI (logic to move to view models)
ROADMAP.md | Planning / tracking
AGENTS.md | Build/test commands + code style guidelines

## 11.5 AGENTS.md Purpose
AGENTS.md serves as a reference for coding agents (such as opencode) that may work on this repository. It contains:
- Build and test commands for the Xcode project
- Code style guidelines and conventions
- Platform-specific development notes
- Testing framework information
- Security and performance considerations

This file ensures consistency across different development sessions and provides quick reference for common operations.

## 12. Workflow Rules
1. Select smallest actionable task.
2. Add/adjust tests first if behavior changes.
3. Implement.
4. Build (no warnings; justify unavoidable ones).
5. Run linting and type checking (if available).
6. Run tests → all green.
7. Update ROADMAP (status, date, next step).
8. Commit using conventional message: `feat|refactor|test|docs(scope): summary`.
9. Avoid bundling unrelated work.
10. Create/update AGENTS.md for new agent sessions.

## 13. Open Action Items
Priority | Action | Status
---------|--------|-------
P0 | Create AGENTS.md with build/test commands and style guidelines | Done
P0 | Merge ROADMAP2.md into ROADMAP.md and remove backup | Done
P1 | Step 3: Centralize classifier (remove legacy) | Done
P1 | Step 3: Add baseline tests (formatter + classifier) | Done
P1 | Step 3: Enforce ServiceNameFormatter usage | Done
P2 | Remove dead classifyDevice branches | Done
P2 | Draft DeviceRepository design (actor vs queue) | Pending
P3 | SnapshotStore schema sketch | Pending

## 14. Glossary
Term | Definition
Service Signature | Sorted set of service types a device exposes
Signal | Individual heuristic (service combo, hostname match, vendor, model)
Confidence | unknown / low / medium / high classification strength
Snapshot | Persisted JSON (devices + services + metadata)

## 15. Deferred / Nice-To-Have
- Theme customization
- CSV / Markdown export
- Animated diff transitions
- Accessibility audit (VoiceOver coverage)

## 16. Changelog Seed
Added network metadata display, manual scan controls (pause/resume/refresh), structured service naming, foundational classification heuristics.

## 17. Protocol Compliance
- Step 1: Complete & committed
- Step 2: Complete & recorded here
- AGENTS.md: Created with build/test commands and style guidelines
- ROADMAP2.md: Merged into ROADMAP.md and removed
- Step 3: Completed - centralized classifier, enforced ServiceNameFormatter, added comprehensive unit tests
- Step 4: Completed - extracted DeviceRepository (actor-based), added LoggingService with ring buffer, implemented SnapshotStore for persistence, created view models for UI separation
- Code formatting: Fixed 19 warnings in BonjourScanner.swift by properly formatting long lines, adding consistent spacing, and breaking up complex expressions
- Swift 6 compatibility: Resolved 4 actor isolation warnings in SnapshotStore by removing actor and using data transfer objects
- Phase A: Completed - Core Decomposition with OUILoader, DeviceRepository integration, LoggingService integration, and SnapshotStore integration
- Phase B: Completed - View Models with enhanced DevicesViewModel (search/filter/sort), DeviceDetailViewModel (service grouping, icon logic), and full UI integration

---
Append future milestone notes below with date + summary.
