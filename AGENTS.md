# AGENTS.md

This file contains build/test commands and code style guidelines for the BonjourScanner project.

## Build Commands

### iOS/macOS Build

```bash
xcodebuild -project BonjourScanner.xcodeproj -scheme BonjourScanner -sdk iphonesimulator -configuration Debug build
```

### macOS Build

```bash
xcodebuild -project BonjourScanner.xcodeproj -scheme BonjourScanner -sdk macosx -configuration Debug build
```

## Test Commands

### Run Unit Tests

```bash
xcodebuild -project BonjourScanner.xcodeproj -scheme BonjourScanner -sdk iphonesimulator -configuration Debug test
```

### Run UI Tests

```bash
xcodebuild -project BonjourScanner.xcodeproj -scheme BonjourScanner -sdk iphonesimulator -configuration Debug test -testPlan BonjourScannerUITests
```

## Code Style Guidelines

- Use Swift standard naming conventions
- Prefer structs over classes where possible
- Use computed properties for derived values
- Keep functions short and focused
- Use descriptive variable names
- Add comments for complex logic
- Follow the existing code style in the project

## Testing Framework

The project uses the built-in XCTest framework for unit tests.

## Platform Specific Notes

- The app supports both iOS and macOS
- ARP functionality is only available on macOS
- Use #if os(macOS) for platform-specific code

## Security Considerations

- Do not log sensitive information
- Validate inputs to prevent injection attacks
- Use secure coding practices

## Performance Considerations

- Minimize UI updates on main thread
- Use background queues for network operations
- Cache OUI data for performance

## Test Environment Behavior

To keep unit tests deterministic and avoid unintended UI / background side effects, the app entry point (`BonjourScannerApp`) detects when it is running under XCTest using the `XCTestConfigurationFilePath` environment variable. When present, the app:

- Presents an empty `EmptyView()` instead of the full `ContentView`.
- Skips calling `appModel.start()` and suppresses menu command registration.
- Avoids saving offline data on scene phase changes.

Implications for tests:
- Tests should instantiate `AppModel` directly when needed and call `__test_shutdown()` after use to terminate background tasks.
- UI-dependent integration tests (if added) must explicitly disable or work around this guard (e.g., by launching without the XCTest environment) to exercise full app lifecycle.

## Polling Helpers

A polling utility (`waitFor` / `waitForSync`) is available in `BonjourScannerTests/TestWait.swift` to replace fixed `Task.sleep` calls. Prefer these helpers for awaiting asynchronous conditions to reduce flakiness.

This file ensures consistency across different development sessions and provides quick reference for common operations.

## Skills

Apple-published agent skills are installed in `~/.agents/skills/` (exported from Xcode 27 with `xcrun agent skills export`) and are auto-discovered by OpenCode. Load the relevant skill before working in its area — do not rely on training memory for these topics.

- **`swiftui-whats-new-27`** — SDK 27 SwiftUI changes. **Read before fixing any SwiftUI compile error after an SDK bump** — `@State` became a macro and the obvious fix is wrong (`references/state-macro.md`). Also `reorderable()` drag-to-reorder, `swipeActions()` outside `List`, toolbar overflow/visibility, `sheet(item:)` dialogs, `AsyncImage` caching.
- **`swiftui-specialist`** — Idiomatic SwiftUI — dataflow, `@Observable` invalidation, Environment/`@Entry`, animation, `ForEach`/`List` row identity, localization, soft-deprecated APIs.
- **`uikit-app-modernization`** — UIKit multi-window modernization — `UIScreen.main`, `interfaceOrientation`, app/scene lifecycle, safe-area inset updates.
- **`device-interaction`** — Verify UI on device or simulator — screenshots, UI hierarchy, touch interactions. Use when asked to confirm a UI change actually works.
- **`modernize-tests`** — Modernize tests — migrate XCTest to Swift Testing and adopt current patterns (`@Suite`, `@Test`, `#expect`).
- **`audit-xcode-security-settings`** — Audit and enable Xcode security build settings — compiler warnings, static analyzer checkers, Enhanced Security (pointer authentication, memory tagging, typed allocators, checked pointer arithmetic).

## Xcode project format

`BonjourScanner.xcodeproj` uses the Xcode 27.2 JSON project format (`project.xcproj`, not
`project.pbxproj`) — the preferred format across this workspace. `project.xcproj` is the
source of truth: edit it directly (hierarchical JSON, no UUID wrangling), then canonicalize
with `xcprojformatter --update BonjourScanner.xcodeproj`. For build settings,
targets, and groups prefer the `xcodeproj` CLI. Full reference: the workspace root `AGENTS.md`.


<!-- FLEET-STANDARDS-BEGIN -->
## Fleet Standards & Alignment (2026-12-29)

Reference repositories: `~/Programming/Swift/AGENTS.md`, `~/Programming/Swift/LLMChat`, `~/Programming/Swift/llmserverplus`, `~/Programming/Swift/Stationhouse`, and `~/Programming/Swift/fleet-docs`.

### Visibility & Privacy
- **Visibility tier:** Public + Portfolio-eligible (verify Gitea → GitHub mirror; add to portfolio if ready)
- **Source of truth:** Gitea (`orangepi`) with GitHub push mirror (`sync_on_commit: true`, `interval: "8h0m0s"`).
- **Portfolio:** Eligible for `~/Programming/Websites/portfolio` — follow `portfolio/AGENTS.md` and `portfolio/PLAN.md` (use synthetic fixtures only, never expose private hostnames/IPs/Gitea/local paths).
- **License:** MIT (add `LICENSE` if missing and no upstream conflict).
- **Redaction:** Never expose private hostnames, LAN/Tailscale IPs, team IDs, tokens, or personal paths.
- **Current remotes:** `git@orangepi:vds/BonjourScanner.git`

### Skills to Consult
Load the relevant skills from `~/.agents/skills/` before editing code or tests:
`swiftui-specialist`, `swiftui-whats-new-27`, `modernize-tests`, `audit-xcode-security-settings`, `device-interaction`, `llmchat-mac-settings-ui` (for macOS Settings screens).

### Architecture & Code Style
- **Swift 6 strict concurrency**; target SDK 27 / current macOS & iOS deployment targets where feasible.
- **State management:** `@MainActor @Observable` (avoid `ObservableObject` and Combine for new/migrated state).
- **UI-free core logic:** Keep reusable parsers, models, networking, and DTOs Foundation-only (e.g., `<App>Kit` SwiftPM library) with zero SwiftUI/UIKit imports.
- **Testing:** Prefer **Swift Testing** (`@Suite`, `@Test`, `#expect`) following a strict TDD loop (Red → Green → Refactor) plus mutation checks on critical invariants.
- **Lint & format:** Match sibling Swift repos with `.swiftlint.yml` (`swiftlint --strict`) and `.swiftformat` (`swiftformat --lint`). One primary type per file; no force-unwraps in production code.
- **Authoritative plan:** Keep `PLAN.md` (including its Session Recovery & Status Ledger) updated at every milestone.
- **UI testing & screenshots:** Skip macOS/iOS UI tests (`*UITests` / `*MacUITests`) and interactive Simulator launches on the headless build host (to avoid taking over the screen); run UI tests and screenshot capture on the remote desktop Mac over SSH, staging in `/tmp`, and shut down booted simulators immediately afterward.

### Xcode Project, Signing & Versioning
- **Xcode project format:** Xcode 27.2 JSON `project.xcproj` (never `project.pbxproj`, never XcodeGen). Canonicalize with `xcprojformatter --update` after edits; use `xcodeproj` CLI for settings/targets/groups.
- **Signing:** Never commit `DEVELOPMENT_TEAM` in the project file. Use `Config/Signing.xcconfig` (`#include? "Local.xcconfig"`), a gitignored `Config/Local.xcconfig` symlink to `/Users/vds/Config/Local.xcconfig`, and a committed `Config/Local.xcconfig.example` placeholder (see `fleet-docs/docs/xcode-local-xcconfig.md`).
- **App versioning (`Inject Git Version`):** Conditional build phase writing `CFBundleShortVersionString` = `YYYY.M.D`, `CFBundleVersion` = `YYYYMMDDNN`, and `GitCommit` = short hash **only when changed** (preserving the incremental CodeSign seal). Display all three in Settings/About (see `fleet-docs/docs/app-versioning.md`). Deploy macOS bundles with `ditto` and verify `codesign --verify --deep --strict`.
<!-- FLEET-STANDARDS-END -->
