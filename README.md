# BonjourScanner

A fast, lightweight network discovery and device identification app for macOS, iPadOS, and iOS built with **Swift 6**, **SwiftUI**, and **@Observable**.

BonjourScanner discovers Bonjour/mDNS services over an async event stream, enriches devices on macOS with ARP and IEEE OUI vendor lookup, classifies devices (Mac, Apple TV, HomePod, Network Printer, File Server, HomeKit Accessory, Raspberry Pi, and more) with confidence and reasoning, and persists snapshots locally with optional iCloud Key-Value sync.

## Screenshots

All screenshots use built-in synthetic RFC 5737 fixtures (`--demo-fixtures`).

| macOS (Dark) | macOS (Light) |
| --- | --- |
| ![BonjourScanner macOS Dark](docs/screenshots/macos-main-dark.png) | ![BonjourScanner macOS Light](docs/screenshots/macos-main-light.png) |

| iPadOS (Dark) | Settings & About (macOS) |
| --- | --- |
| ![BonjourScanner iPad Dark](docs/screenshots/ipad-main-dark.png) | ![BonjourScanner Settings About](docs/screenshots/macos-settings-about-dark.png) |

| iOS (Light) | iOS (Dark) |
| --- | --- |
| ![BonjourScanner iOS Light](docs/screenshots/ios-main-light.png) | ![BonjourScanner iOS Dark](docs/screenshots/ios-main-dark.png) |

## Features

- **Async Bonjour/mDNS discovery:** `BonjourBrowser` emits an `AsyncStream<BonjourEvent>` with resolve deduplication and cooldown handling.
- **ARP & OUI enrichment (macOS):** Reads the routing table via `sysctl` and parses a once-cached IEEE `oui.csv` database off the main actor.
- **Explainable device classification:** Strategy-based `DeviceClassifier` evaluates model hints, hostname patterns, service signatures, and vendor combinations with confidence levels (`High`, `Medium`, `Low`, `Unknown`).
- **Adaptive Light & Dark UI:**
  - `NavigationSplitView` on macOS and iPadOS with auto-selected detail inspector, live search, status/type/vendor filters, `+N` multi-IP badges, copyable IP and MAC chips with checkmark confirmation, and relative timestamps.
  - Compact `NavigationStack` on iPhone with floating search clearance and high-contrast emerald accents.
  - `SettingsView` with General, Diagnostics (live filterable log viewer with copy/clear), Storage (honest iCloud vs Local status), and About (fleet version stamp `YYYY.M.D (YYYYMMDDNN, <commit>)`).
- **Accessibility & keyboard support:** VoiceOver labels/values/hints, Reduce Motion pulse gating, and macOS shortcuts (`⌘R` Refresh, `⌘P` Pause/Resume, `⌘S` Save Snapshot, `⌘,` Settings).
- **Synthetic fixture mode:** Launch with `--demo-fixtures` (or `--demo-empty`) to explore every UI state without scanning a live network.

## Architecture

- **`BonjourCore` (SwiftPM, Foundation + Observation only, Swift 6 strict concurrency):**
  - `AppModel` & `AppModel+Discovery` (`@MainActor @Observable`): orchestrates offline load, ARP scan, Bonjour discovery, and synthetic fixture loading.
  - `DeviceStore` & `DeviceStore+Integration` (`@MainActor @Observable`) + `DeviceRepository` (`actor`): single source of truth with incremental mutation stream.
  - `DeviceListModel` (`Sendable`): pure search, filter, sort, and stat aggregation logic.
  - `BonjourBrowser` / `BonjourService`: event-stream mDNS browse and resolution.
  - `ARPService` / `ARPWorker` / `ARPTableParser` / `OUILoader`: async subnet scanning, routing-table ARP parser, and cached OUI database.
  - `DeviceClassifier` / `DeviceClassifier+Strategies` / `DeviceClassificationService`: strategy-based classification with Task debounce.
  - `ServiceNameFormatter` / `ServiceLabelCompiler`: human-readable service labels (including Media Remote and Time Machine) with thread-safe bounded cache.
  - `ICloudKeyValueStore` / `DeviceSnapshotStore`: real `ubiquityIdentityToken` availability check with atomic local JSON snapshot fallback.
  - `DemoFixtures`: deterministic RFC 5737 synthetic devices and logs.
- **`BonjourScanner` (SwiftUI app target):** Thin multi-platform presentation layer importing `BonjourCore`, with `AppTheme`, `AppVersion`, `DeviceDetailViewModel`, `ContentView`, `DeviceCardView`, `DeviceDetail*`, and `SettingsView`.

## Build, Lint & Test

Requires Xcode 27+ (Swift 6).

```bash
# Lint and format check
make lint

# Core library unit tests (Swift Testing)
make test-core

# Build macOS & iOS Simulator
make check

# App unit tests (macOS & iOS Simulator)
make test-mac
make test-ios
```

### Signing setup

Team IDs are never committed. Copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` (gitignored) and set `DEVELOPMENT_TEAM = <YOUR_TEAM_ID>`, or pass `DEVELOPMENT_TEAM=...` to `xcodebuild`.

### Demo launch flags

- `--demo-fixtures`: loads 8 synthetic RFC 5737 devices and sample diagnostic logs (skips live network scan).
- `--demo-empty`: starts with an empty device list (skips live network scan).
- `--demo-light` / `--demo-dark`: previews Light or Dark appearance on macOS.
- `--demo-settings-general` / `--demo-settings-diagnostics` / `--demo-settings-storage` / `--demo-settings-about`: opens Settings directly to a specific section.

## Limitations & Notes

- **ARP & subnet scanning** rely on macOS tools (`sysctl`, `/usr/sbin/arp`, `/sbin/ping`) and are unavailable on iOS/iPadOS. Inside App Sandbox, ARP subprocesses may be restricted and degrade gracefully to Bonjour-only discovery.
- **iCloud KV sync** activates only when signed into iCloud with matching entitlements; otherwise the app persists snapshots locally via `DeviceSnapshotStore`.
- **IPv6** addresses are collected and displayed, while subnet scanning focuses on IPv4 local networks.
- Live LAN hardware discovery, VPN environments, and physical-device iCloud sync require manual testing on real devices (see `NEEDS_HUMAN.md`).

## License

MIT License — see [LICENSE](LICENSE).

## Acknowledgments

- IEEE OUI registry for MAC vendor identification
- Apple Bonjour / mDNS frameworks
- SwiftUI & Swift 6 strict concurrency
