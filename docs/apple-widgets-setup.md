# THUdo Apple WidgetKit Setup Guide (iOS & macOS — v2)

All SwiftUI WidgetKit sources, `Info.plist`, and `.entitlements` files are self-contained and mirrored 1:1 under `ios/ThudoWidgets/` and `macos/ThudoWidgets/`. Both `macos/Runner.xcodeproj/project.pbxproj` and `ios/Runner.xcodeproj/project.pbxproj` already have the `ThudoWidgets` App Extension target (`io.github.canxin121.thudo.ThudoWidgets`), `Embed Foundation Extensions` build phase (`Contents/PlugIns/ThudoWidgets.appex` / `PlugIns/ThudoWidgets.appex`), and App Group entitlements wired out of the box.

## Shared Contract (v2)

- **App Group ID**: `group.io.github.canxin121.thudo`
- **UserDefaults Key**: `thudo_widget_snapshot_v1` (supports `version: 2` and gracefully decodes `version: 1` with default `ThudoWidgetConfig`)
- **URL Scheme**: `thudo` (already configured in `ios/Runner/Info.plist` and `macos/Runner/Info.plist`)
- **Open Deep Link Format**: `thudo://widget/open?target=<target>&widgetsKit=1` (e.g. `exam`, `calendar`, `schedule`, `todos`, `laundry`, `tunet`)
- **Refresh Deep Link Format**: `thudo://widget/refresh?scope=<target>&widgetsKit=1`
- **Customization (`config`)**: 5 `themeStyle` presets (`system`, `light`, `dark`, `tsinghua_purple`, `high_contrast`), 5 `accentPreset`s (`purple`, `cyan`, `green`, `amber`, `slate`), `density` (`compact`, `standard`, `relaxed`), `backgroundOpacity` (`100 | 90 | 80`), `hideSensitiveAmounts`, `showCourseLocation`, `showTomorrowPreview`, `showSyncTimestamp`, `showRefreshButton`, `ddlUrgentHours`, `electricityLowThreshold`, `campusCardLowThreshold`, `campusStatusSlots`, and `quickLaunchTargets`.

### Registered Widget Kinds (10)

| Kind | Display Name | Home / Desktop Families | iOS 16+ Lock Screen Families |
| --- | --- | --- | --- |
| `ThudoScheduleWidget` | 今日课表 | `.systemSmall`, `.systemMedium` | `.accessoryInline`, `.accessoryRectangular`, `.accessoryCircular` |
| `ThudoTodoWidget` | DDL 倒计时 | `.systemSmall`, `.systemMedium`, `.systemLarge` | `.accessoryInline`, `.accessoryRectangular`, `.accessoryCircular` |
| `ThudoCampusStatusWidget` | 校园状态 | `.systemSmall`, `.systemMedium` | — |
| `ThudoOverviewWidget` | 今日校园 | `.systemSmall`, `.systemMedium`, `.systemLarge` | — |
| `ThudoExamWidget` | 考试倒计时 | `.systemSmall`, `.systemMedium` | `.accessoryCircular`, `.accessoryRectangular` |
| `ThudoTermProgressWidget` | 学期进度 | `.systemSmall` | `.accessoryCircular`, `.accessoryInline` |
| `ThudoLaundryWidget` | 宿舍洗衣机 | `.systemSmall`, `.systemMedium` | — |
| `ThudoTunetWidget` | TUNet 校园网 | `.systemSmall`, `.systemMedium` | — |
| `ThudoLearnUpdatesWidget` | 网络学堂新动态 | `.systemMedium`, `.systemLarge` | — |
| `ThudoQuickLaunchWidget` | 校园快捷启动 | `.systemSmall`, `.systemMedium` | — |

### Swift Source File List (13 files, identical in `ios/ThudoWidgets/` & `macos/ThudoWidgets/`)

1. `ThudoWidgetSnapshot.swift` — v2 snapshot & `ThudoWidgetConfig` model, local term-progress calculator, `ThudoRefreshWidgetIntent`, and smart `ThudoTimelineBuilder`
2. `ThudoWidgetTheme.swift` — 5 theme styles (incl. Tsinghua Purple gradient & high-contrast), 5 accent presets, density metrics, progress ring, bar gauge, slot bar, sparkline, dot strip, countdown pill, course timeline row & shared UI primitives
3. `ThudoWidgetsBundle.swift` — `@main` `WidgetBundle` registering all 10 widgets
4. `ThudoScheduleWidget.swift`
5. `ThudoTodoWidget.swift`
6. `ThudoCampusStatusWidget.swift`
7. `ThudoOverviewWidget.swift`
8. `ThudoExamWidget.swift`
9. `ThudoTermProgressWidget.swift`
10. `ThudoLaundryWidget.swift`
11. `ThudoTunetWidget.swift`
12. `ThudoLearnUpdatesWidget.swift`
13. `ThudoQuickLaunchWidget.swift`

## iOS Setup (`ios/Runner.xcworkspace`)

1. Open `ios/Runner.xcworkspace` in Xcode.
2. Select the **Runner** target → **Signing & Capabilities** → click **+ Capability** → add **App Groups** → enable `group.io.github.canxin121.thudo`.
   - Ensure **Code Signing Entitlements** points to `Runner/Runner.entitlements`.
3. Click **File → New → Target…** → choose **iOS → Widget Extension**:
   - Product Name: `ThudoWidgets`
   - Bundle Identifier: `io.github.canxin121.thudo.ThudoWidgets`
   - Uncheck **Include Live Activity**, **Include Control**, and **Include Configuration App Intent**.
   - Click **Finish** (and **Activate** scheme if prompted).
4. Delete the auto-generated template `.swift` files inside the new `ThudoWidgets` Xcode group, then drag all 13 `.swift` files from `ios/ThudoWidgets/` into the `ThudoWidgets` target (uncheck *Copy items if needed*, ensure **Target Membership** is checked for `ThudoWidgets`).
5. Under the **ThudoWidgets** target:
   - Set **Deployment Target** to **iOS 14.0** (or higher; Lock Screen accessory widgets activate automatically on iOS 16+, and interactive refresh buttons activate on iOS 17+).
   - Point **Info.plist File** to `ThudoWidgets/Info.plist` and **Code Signing Entitlements** to `ThudoWidgets/ThudoWidgets.entitlements` (or add the App Group `group.io.github.canxin121.thudo` in **Signing & Capabilities**).
6. *(Optional — iOS 17+ background Dart refresh on widget tap)*: If you register a `widgets_kit` background callback in Flutter, add `ThudoWidgetSnapshot.swift` to the `Runner` target membership as well (or mirror `ThudoRefreshWidgetIntent` in `Runner`) so `WidgetsKitBackgroundWorker.run(...)` executes inside the host app process.

## macOS Setup (`macos/Runner.xcworkspace`)

1. Open `macos/Runner.xcworkspace` in Xcode.
2. Verify **Runner → Signing & Capabilities** shows **App Groups** with `group.io.github.canxin121.thudo` (already present in `DebugProfile.entitlements` and `Release.entitlements`).
3. Click **File → New → Target…** → choose **macOS → Widget Extension**:
   - Product Name: `ThudoWidgets`
   - Bundle Identifier: `io.github.canxin121.thudo.ThudoWidgets`
   - Uncheck **Include Configuration App Intent**.
4. Remove the auto-generated template `.swift` files, then add all 13 `.swift` files from `macos/ThudoWidgets/` to the `ThudoWidgets` target.
5. Under the **ThudoWidgets** target:
   - Set **Deployment Target** to **macOS 12.0** (matching `Runner`).
   - Point **Info.plist File** to `ThudoWidgets/Info.plist` and **Code Signing Entitlements** to `ThudoWidgets/ThudoWidgets.entitlements` (keeps **App Sandbox** enabled + `group.io.github.canxin121.thudo`).

## Verification

- Run `Runner` on iOS Simulator / device or macOS, sign in to THUdo so it writes the v2 `thudo_widget_snapshot_v1` payload to the shared App Group, then add any of the 10 widgets from the Home Screen, Lock Screen (iOS 16+), or macOS Desktop Widget Gallery.
- Tap any widget card or `ThudoQuickLaunchWidget` tile to verify deep-link routing (`thudo://widget/open?target=<target>&widgetsKit=1`) opens the corresponding tab in THUdo.
