import SwiftUI
import WidgetKit
#if canImport(AppIntents)
import AppIntents
#endif

// MARK: - THUdo Brand Palette & Config-Driven Theme

struct ThudoTheme {
    let colorScheme: ColorScheme
    let config: ThudoWidgetConfig

    init(colorScheme: ColorScheme, config: ThudoWidgetConfig = .default) {
        self.colorScheme = colorScheme
        self.config = config
    }

    enum ResolvedStyle {
        case light
        case dark
        case tsinghuaPurple
        case highContrastLight
        case highContrastDark
    }

    var resolvedStyle: ResolvedStyle {
        switch config.themeStyle {
        case "light":
            return .light
        case "dark":
            return .dark
        case "tsinghua_purple":
            return .tsinghuaPurple
        case "high_contrast":
            return colorScheme == .dark ? .highContrastDark : .highContrastLight
        default:
            return colorScheme == .dark ? .dark : .light
        }
    }

    var isDark: Bool {
        switch resolvedStyle {
        case .dark, .tsinghuaPurple, .highContrastDark:
            return true
        case .light, .highContrastLight:
            return false
        }
    }

    var isPurpleGradient: Bool {
        resolvedStyle == .tsinghuaPurple
    }

    var isHighContrast: Bool {
        resolvedStyle == .highContrastLight || resolvedStyle == .highContrastDark
    }

    // MARK: Density Metrics

    var isCompact: Bool { config.density == "compact" }
    var isRelaxed: Bool { config.density == "relaxed" }

    func containerPadding(isSmall: Bool) -> CGFloat {
        switch config.density {
        case "compact":
            return isSmall ? 11 : 13
        case "relaxed":
            return isSmall ? 16 : 18
        default:
            return isSmall ? 14 : 16
        }
    }

    var stackSpacing: CGFloat {
        switch config.density {
        case "compact": return 6
        case "relaxed": return 11
        default: return 8.5
        }
    }

    var innerCardPadding: CGFloat {
        switch config.density {
        case "compact": return 8
        case "relaxed": return 12
        default: return 10
        }
    }

    // MARK: Accent Preset Colors

    var accent: Color {
        if isPurpleGradient {
            switch config.accentPreset {
            case "cyan": return Color(hex: 0x7CEBFF)
            case "green": return Color(hex: 0x7EE8B8)
            case "amber": return Color(hex: 0xFFD27D)
            case "slate": return Color(hex: 0xD8E1EC)
            default: return Color(hex: 0xF1C4FF)
            }
        }
        switch config.accentPreset {
        case "cyan":
            return isDark ? Color(hex: 0x4DD0E1) : Color(hex: 0x00798C)
        case "green":
            return isDark ? Color(hex: 0x62D9A3) : Color(hex: 0x187A55)
        case "amber":
            return isDark ? Color(hex: 0xF4BA68) : Color(hex: 0xB26A00)
        case "slate":
            return isDark ? Color(hex: 0x94A3B8) : Color(hex: 0x475569)
        default:
            return isDark ? Color(hex: 0xC77DDB) : Color(hex: 0x6A1B7A)
        }
    }

    var accentSoft: Color {
        if isPurpleGradient {
            return Color.white.opacity(0.18)
        }
        if isHighContrast {
            return accent.opacity(isDark ? 0.28 : 0.16)
        }
        return accent.opacity(isDark ? 0.18 : 0.10)
    }

    // MARK: Surfaces & Borders

    var cardBackground: Color {
        switch resolvedStyle {
        case .tsinghuaPurple:
            return Color(hex: 0x6A1B7A)
        case .highContrastDark:
            return Color.black
        case .highContrastLight:
            return Color.white
        case .dark:
            return Color(hex: 0x1E1B26)
        case .light:
            return Color(hex: 0xFFFFFF)
        }
    }

    var subtleSurface: Color {
        switch resolvedStyle {
        case .tsinghuaPurple:
            return Color.white.opacity(0.14)
        case .highContrastDark:
            return Color(hex: 0x141414)
        case .highContrastLight:
            return Color(hex: 0xF2F2F5)
        case .dark:
            return Color(hex: 0x272331)
        case .light:
            return Color(hex: 0xF2EFF6)
        }
    }

    var cardBorder: Color {
        switch resolvedStyle {
        case .tsinghuaPurple:
            return Color.white.opacity(0.18)
        case .highContrastDark:
            return Color.white.opacity(0.36)
        case .highContrastLight:
            return Color.black.opacity(0.28)
        case .dark, .light:
            return Color.clear
        }
    }

    var cardBorderWidth: CGFloat {
        if isHighContrast { return 1.25 }
        if isPurpleGradient { return 0.5 }
        return 0
    }

    var divider: Color {
        switch resolvedStyle {
        case .tsinghuaPurple:
            return Color.white.opacity(0.20)
        case .highContrastDark:
            return Color.white.opacity(0.30)
        case .highContrastLight:
            return Color.black.opacity(0.22)
        case .dark:
            return Color.white.opacity(0.08)
        case .light:
            return Color(hex: 0x6A1B7A).opacity(0.10)
        }
    }

    // MARK: Typography Colors

    var primaryText: Color {
        switch resolvedStyle {
        case .tsinghuaPurple, .highContrastDark:
            return Color.white
        case .highContrastLight:
            return Color.black
        case .dark:
            return Color(hex: 0xF5F1FA)
        case .light:
            return Color(hex: 0x1B1623)
        }
    }

    var secondaryText: Color {
        switch resolvedStyle {
        case .tsinghuaPurple:
            return Color.white.opacity(0.84)
        case .highContrastDark:
            return Color.white.opacity(0.88)
        case .highContrastLight:
            return Color.black.opacity(0.80)
        case .dark:
            return Color(hex: 0xB9B1C7)
        case .light:
            return Color(hex: 0x5E566E)
        }
    }

    var mutedText: Color {
        switch resolvedStyle {
        case .tsinghuaPurple:
            return Color.white.opacity(0.68)
        case .highContrastDark:
            return Color.white.opacity(0.72)
        case .highContrastLight:
            return Color.black.opacity(0.65)
        case .dark:
            return Color(hex: 0x89809A)
        case .light:
            return Color(hex: 0x8A8299)
        }
    }

    // MARK: Semantic Colors

    var success: Color {
        if isPurpleGradient { return Color(hex: 0x7EF2BD) }
        return isDark ? Color(hex: 0x62D9A3) : Color(hex: 0x187A55)
    }

    var successSoft: Color {
        if isPurpleGradient { return Color(hex: 0x7EF2BD).opacity(0.20) }
        return success.opacity(isDark ? 0.18 : 0.11)
    }

    var warning: Color {
        if isPurpleGradient { return Color(hex: 0xFFD479) }
        return isDark ? Color(hex: 0xF4BA68) : Color(hex: 0x9A5F00)
    }

    var warningSoft: Color {
        if isPurpleGradient { return Color(hex: 0xFFD479).opacity(0.22) }
        return warning.opacity(isDark ? 0.18 : 0.12)
    }

    var danger: Color {
        if isPurpleGradient { return Color(hex: 0xFFBCB5) }
        return isDark ? Color(hex: 0xFFB4AB) : Color(hex: 0xB3261E)
    }

    var dangerSoft: Color {
        if isPurpleGradient { return Color(hex: 0xFFBCB5).opacity(0.22) }
        return danger.opacity(isDark ? 0.18 : 0.11)
    }

    var info: Color {
        if isPurpleGradient { return Color(hex: 0x8CE8FF) }
        return isDark ? Color(hex: 0x5CC8F0) : Color(hex: 0x0A6C8F)
    }

    var infoSoft: Color {
        if isPurpleGradient { return Color(hex: 0x8CE8FF).opacity(0.20) }
        return info.opacity(isDark ? 0.18 : 0.11)
    }

    /// Background gradient honoring `themeStyle` and `backgroundOpacity`.
    var canvasGradient: LinearGradient {
        let opacity = config.normalizedOpacity
        let colors: [Color]
        switch resolvedStyle {
        case .tsinghuaPurple:
            colors = [Color(hex: 0x6A1B7A, alpha: opacity), Color(hex: 0x4B1158, alpha: opacity)]
        case .highContrastDark:
            colors = [Color.black.opacity(opacity), Color(hex: 0x08080A, alpha: opacity)]
        case .highContrastLight:
            colors = [Color.white.opacity(opacity), Color(hex: 0xFAFAFC, alpha: opacity)]
        case .dark:
            colors = [Color(hex: 0x221E2C, alpha: opacity), Color(hex: 0x1B1823, alpha: opacity)]
        case .light:
            colors = [Color(hex: 0xFFFFFF, alpha: opacity), Color(hex: 0xF9F6FC, alpha: opacity)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Subtle surface fill with optional border for high-contrast / purple modes.
    @ViewBuilder
    func surfaceBackground(cornerRadius: CGFloat = 12) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(subtleSurface)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(cardBorder, lineWidth: cardBorderWidth)
            )
    }
}

// MARK: - SF Symbol Cross-OS Helper

enum ThudoSFSymbol {
    static var washer: String {
        if #available(iOS 16.0, macOS 13.0, *) {
            return "washer.fill"
        }
        return "drop.circle.fill"
    }

    static var dryer: String {
        if #available(iOS 16.0, macOS 13.0, *) {
            return "dryer.fill"
        }
        return "wind"
    }

    static var classroom: String {
        if #available(iOS 16.0, macOS 13.0, *) {
            return "door.left.hand.open"
        }
        return "building.2.fill"
    }
}

// MARK: - Color Hex Helpers

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    init?(hexString: String?) {
        guard var raw = hexString?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if raw.hasPrefix("#") {
            raw.removeFirst()
        }
        if raw.count == 8 {
            raw = String(raw.suffix(6))
        }
        guard raw.count == 6, let value = UInt32(raw, radix: 16) else {
            return nil
        }
        self.init(hex: value)
    }
}

// MARK: - Cross-OS Container & Compatibility Modifiers

extension WidgetConfiguration {
    /// Disables default iOS 17+/macOS 14+ content margins so our custom padding is consistent across all OS versions.
    func thudoContentMarginsDisabled() -> some WidgetConfiguration {
        if #available(iOS 17.0, macOS 14.0, *) {
            return self.contentMarginsDisabled()
        } else {
            return self
        }
    }
}

extension View {
    @ViewBuilder
    func thudoMonospacedDigit() -> some View {
        if #available(iOS 15.0, macOS 12.0, *) {
            self.monospacedDigit()
        } else {
            self
        }
    }

    @ViewBuilder
    func thudoClearAccessoryBackground() -> some View {
        if #available(iOS 17.0, macOS 14.0, *) {
            self.containerBackground(for: .widget) {
                Color.clear
            }
        } else {
            self
        }
    }
}

struct ThudoWidgetContainer<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let config: ThudoWidgetConfig
    let isSmall: Bool
    let customPadding: CGFloat?
    let content: (ThudoTheme) -> Content

    init(
        config: ThudoWidgetConfig = .default,
        isSmall: Bool = false,
        padding: CGFloat? = nil,
        @ViewBuilder content: @escaping (ThudoTheme) -> Content
    ) {
        self.config = config
        self.isSmall = isSmall
        self.customPadding = padding
        self.content = content
    }

    var body: some View {
        let theme = ThudoTheme(colorScheme: colorScheme, config: config)
        let resolvedPadding = customPadding ?? theme.containerPadding(isSmall: isSmall)

        if #available(iOS 17.0, macOS 14.0, *) {
            content(theme)
                .padding(resolvedPadding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .containerBackground(for: .widget) {
                    theme.canvasGradient
                }
        } else {
            content(theme)
                .padding(resolvedPadding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(theme.canvasGradient)
        }
    }
}

// MARK: - Reusable Minimalist UI Primitives

struct ThudoHeaderBar: View {
    let icon: String
    let title: String
    let badgeText: String?
    let theme: ThudoTheme
    let refreshTarget: String
    let widgetKind: String
    let isStale: Bool
    let syncTimestamp: String?

    init(
        icon: String,
        title: String,
        badgeText: String?,
        theme: ThudoTheme,
        refreshTarget: String,
        widgetKind: String,
        isStale: Bool,
        syncTimestamp: String? = nil
    ) {
        self.icon = icon
        self.title = title
        self.badgeText = badgeText
        self.theme = theme
        self.refreshTarget = refreshTarget
        self.widgetKind = widgetKind
        self.isStale = isStale
        self.syncTimestamp = syncTimestamp
    }

    var body: some View {
        HStack(spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(theme.accent)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(theme.primaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if isStale {
                ThudoStaleChip(
                    theme: theme,
                    target: refreshTarget,
                    widgetKind: widgetKind
                )
            } else {
                if theme.config.showSyncTimestamp, let ts = syncTimestamp, !ts.isEmpty {
                    Text(ts)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(theme.mutedText)
                        .thudoMonospacedDigit()
                        .lineLimit(1)
                }

                if let badge = badgeText, !badge.isEmpty {
                    Text(badge)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(theme.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(theme.accentSoft))
                        .lineLimit(1)
                }

                if theme.config.showRefreshButton {
                    ThudoRefreshButton(
                        theme: theme,
                        target: refreshTarget,
                        widgetKind: widgetKind
                    )
                }
            }
        }
    }
}

struct ThudoRefreshButton: View {
    let theme: ThudoTheme
    let target: String
    let widgetKind: String

    var body: some View {
        #if canImport(AppIntents)
        if #available(iOS 17.0, macOS 14.0, *) {
            Button(intent: ThudoRefreshWidgetIntent(target: target, widgetKind: widgetKind)) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(theme.mutedText)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(theme.subtleSurface))
            }
            .buttonStyle(.plain)
        }
        #endif
    }
}

struct ThudoStaleChip: View {
    let theme: ThudoTheme
    let target: String
    let widgetKind: String

    var body: some View {
        let label = HStack(spacing: 3) {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 9, weight: .bold))
            Text("待更新")
                .font(.system(size: 9.5, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundColor(theme.warning)
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(theme.warningSoft))

        #if canImport(AppIntents)
        if #available(iOS 17.0, macOS 14.0, *) {
            Button(intent: ThudoRefreshWidgetIntent(target: target, widgetKind: widgetKind)) {
                label
            }
            .buttonStyle(.plain)
        } else {
            label
        }
        #else
        label
        #endif
    }
}

struct ThudoStatusPill: View {
    let text: String
    let foreground: Color
    let background: Color

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(foreground)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(background))
            .lineLimit(1)
    }
}

struct ThudoAuthPromptView: View {
    let authState: ThudoAuthState
    let theme: ThudoTheme
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            HStack(spacing: 6) {
                Image(systemName: authState == .expired ? "exclamationmark.lock.fill" : "person.crop.circle.badge.exclamationmark")
                    .font(.system(size: compact ? 15 : 17, weight: .semibold))
                    .foregroundColor(theme.warning)
                Text(authState.promptTitle)
                    .font(.system(size: compact ? 13 : 14, weight: .semibold))
                    .foregroundColor(theme.primaryText)
                    .lineLimit(1)
            }

            Text(authState.promptSubtitle)
                .font(.system(size: compact ? 11 : 12))
                .foregroundColor(theme.secondaryText)
                .lineLimit(compact ? 3 : 2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 2)

            let actionLabel: String = {
                switch authState {
                case .signedOut, .unknown: return "前往登录"
                case .secondFactor: return "前往验证"
                case .expired: return "重新登录"
                case .authenticated: return "打开 THUdo"
                }
            }()
            HStack(spacing: 4) {
                Text(actionLabel)
                    .font(.system(size: 11, weight: .semibold))
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9.5, weight: .bold))
            }
            .foregroundColor(theme.accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(theme.accentSoft))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct ThudoEmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String?
    let theme: ThudoTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Spacer(minLength: 2)
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(theme.accent.opacity(0.85))
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(theme.primaryText)
                .lineLimit(2)
            if let subtitle = subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(theme.secondaryText)
                    .lineLimit(2)
            }
            Spacer(minLength: 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// Compact countdown label formatted with `h` / `m` / `d` / `天` units (`2h50m后`, `剩40m`, etc.)
/// driven by `entry.date` timeline ticks so layout width stays tight and locale-independent.
struct ThudoLiveCountdownText: View {
    let targetDate: Date
    let now: Date
    let prefix: String
    let suffix: String
    let imminentLabel: String?
    let color: Color
    let fontSize: CGFloat
    let weight: Font.Weight

    init(
        targetDate: Date,
        now: Date,
        prefix: String = "",
        suffix: String = "",
        imminentLabel: String? = nil,
        color: Color,
        fontSize: CGFloat,
        weight: Font.Weight = .semibold
    ) {
        self.targetDate = targetDate
        self.now = now
        self.prefix = prefix
        self.suffix = suffix
        self.imminentLabel = imminentLabel
        self.color = color
        self.fontSize = fontSize
        self.weight = weight
    }

    var body: some View {
        Text(
            ThudoDateFmt.countdown(
                to: targetDate,
                from: now,
                prefix: prefix,
                suffix: suffix,
                imminentLabel: imminentLabel
            )
        )
        .font(.system(size: fontSize, weight: weight))
        .foregroundColor(color)
        .thudoMonospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

/// Minimalist circular progress ring for TermProgress and TUNet widgets.
struct ThudoProgressRing: View {
    let progress: Double
    let lineWidth: CGFloat
    let tint: Color
    let trackColor: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(trackColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            Circle()
                .trim(from: 0, to: CGFloat(min(1.0, max(0.0, progress))))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

/// 180-degree semicircular top-arc gauge for TUNet traffic visualization.
struct ThudoSemicircleGauge: View {
    let progress: Double
    let lineWidth: CGFloat
    let tint: Color
    let trackColor: Color

    var body: some View {
        let clamped = min(1.0, max(0.0, progress))
        GeometryReader { geo in
            let diameter = min(geo.size.width, geo.size.height * 2) - lineWidth
            ZStack {
                Circle()
                    .trim(from: 0, to: 0.5)
                    .stroke(trackColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .frame(width: max(1, diameter), height: max(1, diameter))
                    .rotationEffect(.degrees(180))
                    .offset(y: max(0, diameter / 2))

                Circle()
                    .trim(from: 0, to: CGFloat(clamped * 0.5))
                    .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .frame(width: max(1, diameter), height: max(1, diameter))
                    .rotationEffect(.degrees(180))
                    .offset(y: max(0, diameter / 2))
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
    }
}

/// 4pt segmented proportional bar for LearnUpdates categories & Todo urgency strips.
struct ThudoSegmentedBar: View {
    struct Segment: Identifiable {
        let id: String
        let weight: Double
        let color: Color
    }

    let segments: [Segment]
    let trackColor: Color
    var height: CGFloat = 4

    var body: some View {
        let nonZero = segments.filter { $0.weight > 0 }
        let total = nonZero.reduce(0.0) { $0 + $1.weight }

        GeometryReader { geo in
            if total <= 0 {
                Capsule().fill(trackColor)
            } else {
                let gap: CGFloat = nonZero.count > 1 ? 2.0 : 0.0
                let usableWidth = max(0, geo.size.width - gap * CGFloat(max(0, nonZero.count - 1)))
                HStack(spacing: gap) {
                    ForEach(nonZero) { seg in
                        Capsule()
                            .fill(seg.color)
                            .frame(width: max(4, usableWidth * CGFloat(seg.weight / total)))
                    }
                }
            }
        }
        .frame(height: height)
    }
}

/// Machine availability dot matrix for Laundry widgets.
/// Uses individual status dots up to 12 machines, or a 10-slot capsule bar when total > 12.
struct ThudoMachineDotMatrix: View {
    let free: Int
    let total: Int
    let activeColor: Color
    let inactiveColor: Color
    var dotSize: CGFloat = 7
    var spacing: CGFloat = 4

    var body: some View {
        let safeTotal = max(0, total)
        let safeFree = min(safeTotal, max(0, free))

        if safeTotal == 0 {
            Capsule()
                .fill(inactiveColor)
                .frame(height: 5)
        } else if safeTotal > 12 {
            let filledSlots = Int((Double(safeFree) / Double(safeTotal) * 10.0).rounded())
            HStack(spacing: 3) {
                ForEach(0..<10, id: \.self) { idx in
                    Capsule()
                        .fill(idx < filledSlots ? activeColor : inactiveColor)
                        .frame(height: 6)
                }
            }
        } else {
            let maxPerRow = 6
            let firstRowCount = min(safeTotal, maxPerRow)
            let secondRowCount = max(0, safeTotal - maxPerRow)

            VStack(alignment: .leading, spacing: spacing) {
                HStack(spacing: spacing) {
                    ForEach(0..<firstRowCount, id: \.self) { idx in
                        Circle()
                            .fill(idx < safeFree ? activeColor : inactiveColor)
                            .frame(width: dotSize, height: dotSize)
                    }
                }
                if secondRowCount > 0 {
                    HStack(spacing: spacing) {
                        ForEach(0..<secondRowCount, id: \.self) { idx in
                            let globalIdx = maxPerRow + idx
                            Circle()
                                .fill(globalIdx < safeFree ? activeColor : inactiveColor)
                                .frame(width: dotSize, height: dotSize)
                        }
                    }
                }
            }
        }
    }
}

/// 44x48 tear-off calendar badge for primary Exam card.
struct ThudoTearOffCalendarBadge: View {
    let monthText: String
    let dayText: String
    let headerColor: Color
    let theme: ThudoTheme

    var body: some View {
        VStack(spacing: 0) {
            Text(monthText)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 16)
                .background(headerColor)

            Text(dayText)
                .font(.system(size: 19, weight: .heavy))
                .foregroundColor(theme.primaryText)
                .thudoMonospacedDigit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.subtleSurface)
        }
        .frame(width: 44, height: 48)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(headerColor.opacity(0.32), lineWidth: 1)
        )
    }
}
