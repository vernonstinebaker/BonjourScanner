# Decisions Log — BonjourScanner

## 2026-12-29

1. **iOS Simulator selection (`iPhone 17` / `iPad Pro 13-inch (M5)`, iOS 27.3):**
   The preferred `iPhone 17 Pro Max, iOS 26.0` simulator runtime is not installed in Xcode 27.3 (`27C47`). We use `iPhone 17` and `iPad Pro 13-inch (M5)` on iOS 27.3 for builds, tests, and screenshots.

2. **Consolidating UI-free code into `BonjourCore`:**
   `BonjourScanner/` retained stale duplicate copies of core files already present in `BonjourCore/Sources/BonjourCore/`, and `DeviceListModel.swift` stayed in the app target while `BonjourCore/Tests` referenced it. Moving `DeviceListModel.swift` into `BonjourCore` and removing all duplicates gives a clean Foundation + Observation-only core library with zero UI imports.

3. **Keep `ServiceChipColor.swift` in `BonjourScanner/Views/`:**
   Because `serviceChipColor(for:)` returns `SwiftUI.Color`, it belongs in the app UI layer (`BonjourScanner/Views/ServiceChipColor.swift`). The duplicate `BonjourScanner/Models/ServiceChipColor.swift` is removed.

4. **Synthetic fixtures via launch arguments (`--demo-fixtures` / `--demo-empty`):**
   To capture realistic screenshots and exercise all UI states without exposing real private hostnames, LAN/Tailscale IPs, or MAC addresses, the app supports `--demo-fixtures` (RFC 5737 IPs `192.0.2.x`/`198.51.100.x` and locally administered `02:xx:...` MACs) and `--demo-empty` launch arguments (also env vars `BONJOURSCANNER_DEMO_FIXTURES=1` / `BONJOURSCANNER_DEMO_EMPTY=1`). These skip live network scanning so runs are deterministic and privacy-safe.

5. **Minimum deployment targets (`iOS 17`, `macOS 14` for `BonjourCore`, `26.0` for app):**
   `BonjourCore/Package.swift` is bumped from swift-tools-version 5.9 / `.iOS(.v16), .macOS(.v13)` to swift-tools-version 6.0 / `.iOS(.v17), .macOS(.v14)` to support Swift 6 strict concurrency and `@Observable` natively.

6. **Settings design & About version display:**
   macOS Settings adopts the `llmchat-mac-settings-ui` visual system (sidebar navigation, glass surfaces, uppercase tracked section headers, stat cards, live debug log viewer, and About displaying `YYYY.M.D (YYYYMMDDNN, <short-hash>)` from `Inject Git Version`).

7. **Xcode project file maintenance:**
   Per workspace rules, `BonjourScanner.xcodeproj/project.xcproj` is modified strictly via `$(xcrun --find xcodeproj)` and canonicalized with `$(xcrun --find xcprojformatter) --update`, never hand-edited.
