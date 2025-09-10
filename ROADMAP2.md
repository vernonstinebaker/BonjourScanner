# BonjourScanner ROADMAP (Backup Copy)
_Last Updated: 2025-09-10_

(This is a backup of ROADMAP.md to recover from tooling edit issues. Primary authoritative file should remain ROADMAP.md once committed.)

## 0. Purpose
Self-contained execution plan. After each discrete step: implement → build (no warnings) → update roadmap → commit. Enables continuity if context is lost.

## 1. Guiding Principles
- Incremental, low-risk changes
- Separation of concerns
- Deterministic, explainable heuristics before ML
- Tests precede structural refactors
- Minimal dependencies
- Prepare for observability & export

## 2. Milestone History
| Milestone | Date | Summary |
|-----------|------|---------|
| Bootstrap | earlier | Monolithic BonjourScanner. |
| Step 1 | 2025-09-10 | NetworkInfoService + interface priority heuristic; cleaned build. |
| Step 2 | 2025-09-10 | Pause / Resume / Refresh controls added; scanning decoupled. |

## 3. Current Sprint (Steps 1–4)
| Step | Goal | Status |
|------|------|--------|
| 1 | Interface selection heuristic | DONE |
| 2 | Pause/Resume/Refresh controls | DONE |
| 3 | Separation finalization + tests | NEXT |
| 4 | Living roadmap updates | ACTIVE |

## 4. Step 3 Tasks
- Centralize classifier (remove any legacy paths)
- Enforce ServiceNameFormatter usage everywhere
- Add baseline unit tests (formatter + classifier)

## 5. Future Phases (Summary)
- Core Decomposition (OUILoader, DeviceRepository, LoggingService, SnapshotStore)
- View Models (Devices, DeviceDetail)
- Persistence & Offline (snapshot load, passive mode)
- Network Enhancements (IPv6, interface labels)
- UX Enhancements (status indicator, export, filter chips)
- Advanced Classification (explainability, strategy plug-in, overrides)
- Testing Expansion (matrix, performance, concurrency, persistence, exporter)

## 6. Classification Signals (Priority)
1. Service signature combos
2. TXT model hints
3. Hostname regex
4. Vendor OUI tie-breaker
5. Fallback unknown

Confidence: high / medium / low / unknown

## 7. Risks
| Risk | Mitigation |
|------|------------|
| Legacy logic duplication | Remove after parity tests |
| UI logic bloat | Introduce view models |
| Performance regression (repo) | Benchmark & optimize |

## 8. Open Actions
| Priority | Action |
|----------|--------|
| P1 | Step 3 integration & tests |
| P2 | DeviceRepository design sketch |
| P3 | SnapshotStore schema |

## 9. Changelog Seed
Added network metadata, manual scan controls, structured service naming, foundational classification heuristics.

(End of backup file)
