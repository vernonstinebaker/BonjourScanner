# DESIGN.md — BonjourScanner

## Aesthetic Direction

BonjourScanner is a quiet, precision network utility built for macOS and iOS. It feels like a native Apple developer instrument — crisp typography, generous whitespace, calm neutral surfaces, and a restrained emerald/teal signal accent that highlights active connectivity without neon glare.

## Light & Dark Palettes

Both appearances are designed intentionally with strong contrast (WCAG AA or better):

| Token | Light Appearance | Dark Appearance | Purpose |
|---|---|---|---|
| `AppTheme.canvas` | System window/grouped background (`#F5F7F8` subtle cool tint) | Deep slate (`#0B1016` / system window background) | Primary backdrop |
| `AppTheme.surface` | Elevated pure white card (`#FFFFFF`) | Translucent charcoal glass (`#141B24` / thin material) | Cards, inspector sections |
| `AppTheme.subtleBorder` | `Color.primary.opacity(0.08)` | `Color.white.opacity(0.10)` | Hairline borders |
| `AppTheme.accent` | Deep emerald (`#0A7F5A`) | Luminous mint-emerald (`#10D995`) | Active/online indicator, primary tint |
| `AppTheme.offline` | Warm muted slate (`#6B7280`) | Muted slate (`#8E96A4`) | Offline device indicator |
| `AppTheme.warning` | Amber (`#B45309`) | Amber (`#F59E0B`) | Warnings, paused discovery |
| `AppTheme.destructive` | Crimson (`#B91C1C`) | Soft coral-red (`#F87171`) | Clear data actions |

## Typography & Numerals

- **Headings:** SF Pro Rounded semibold/bold for section titles and summary stat numbers.
- **Metrics, IPs, MACs, ports, counts:** Always `.monospacedDigit()` (and `.monospaced` for IP addresses, MAC addresses, service identifiers, and log lines) so columns align cleanly during live updates.
- **Micro-labels:** Uppercase tracked captions (10pt bold, tracking 0.6) matching the `llmchat-mac-settings-ui` system.

## Layout Architecture

- **macOS & regular-width iPad (`NavigationSplitView`):**
  - Leading column: compact summary stats strip (Devices, Online, Services + real iCloud / Local Snapshot status pill), filter chips (All / Online / Offline, Device Type menu, Vendor menu), and scrollable list of discovered device cards with inline `.searchable`.
  - Detail column: live `DeviceDetailView` inspector showing device header, classification confidence & reasoning, discovery timeline, categorized services, IP addresses (copyable), and service statistics. Empty selection shows a calm `ContentUnavailableView`.
  - Toolbar: Pause/Resume, Refresh, Save Snapshot, and Settings.
- **Compact iPhone (`NavigationStack`):**
  - Same summary strip, filter chips, and device cards; tapping a card pushes `DeviceDetailView`. Toolbar holds Pause/Resume, Refresh, Save, and Settings (opens adaptive sheet).

## Settings & About (`llmchat-mac-settings-ui`)

- **macOS:** Dedicated sidebar shell (`HStack` with fixed 210pt sidebar, hairline divider, content header + inset body) containing **General**, **Diagnostics**, **Storage**, and **About** panes using glass surfaces and uppercase micro-labels.
  - **General:** Service pill overflow cap stepper (4–30) with live preview.
  - **Diagnostics:** Log level threshold picker, capture toggle, copy/clear buttons, and scrollable monospaced live log viewer.
  - **Storage:** Real iCloud KV availability badge (never hardcoded), last sync timestamp, Save Offline Snapshot, Clear KV Store, Clear All Data (with confirmation dialog).
  - **About:** App name, tagline, MIT license notice, and fleet version string `YYYY.M.D (YYYYMMDDNN, <short-commit>)`.
- **iOS:** Clean grouped sheet presenting the same four sections and version display.

## Motion & Accessibility

- Respects `@Environment(\.accessibilityReduceMotion)` for scanning pulse indicators and selection transitions.
- Full VoiceOver labels, values, and hints on every interactive control, filter chip, stat tile, device card, and status dot.
- Native macOS keyboard shortcuts: `⌘R` Refresh, `⌘P` Pause/Resume, `⌘S` Save Snapshot, `⌘,` Settings.
- Every state has an intentional view: live discovering, paused, empty network, no matching filters, and offline devices.
