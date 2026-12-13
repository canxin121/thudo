import SwiftUI
import WidgetKit

// MARK: - TUNet Timeline Provider

struct ThudoTunetProvider: TimelineProvider {
    func placeholder(in context: Context) -> ThudoWidgetEntry {
        ThudoWidgetEntry(
            date: Date(),
            snapshot: ThudoSnapshotStore.previewSnapshot(),
            isPlaceholder: true
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (ThudoWidgetEntry) -> Void) {
        let now = Date()
        let snapshot = ThudoSnapshotStore.load() ?? (context.isPreview ? ThudoSnapshotStore.previewSnapshot(reference: now) : nil)
        completion(ThudoWidgetEntry(date: now, snapshot: snapshot, isPlaceholder: context.isPreview))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ThudoWidgetEntry>) -> Void) {
        let now = Date()
        let snapshot = ThudoSnapshotStore.load()
        let timeline = ThudoTimelineBuilder.buildTimeline(for: .tunet, snapshot: snapshot, now: now)
        completion(timeline)
    }
}

// MARK: - TUNet Widget Views

struct ThudoTunetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ThudoWidgetEntry

    var body: some View {
        let snapshot = entry.snapshot
        let config = snapshot?.config ?? .default
        let authState = snapshot?.authState ?? .signedOut
        let destination = authState.isAuthenticated ? ThudoWidgetConfig.tunetURL : ThudoWidgetConfig.authURL

        ThudoWidgetContainer(config: config, isSmall: family == .systemSmall) { theme in
            if !authState.isAuthenticated {
                ThudoAuthPromptView(authState: authState, theme: theme, compact: family == .systemSmall)
            } else if let tunet = snapshot?.tunet, let snapshot = snapshot {
                let isStale = tunet.isStale(at: entry.date, fallbackGeneratedAtMs: snapshot.generatedAtMs)
                let syncTs = ThudoFreshness.syncTimestampLabel(
                    fetchedAtMs: tunet.fetchedAtMs,
                    fallbackGeneratedAtMs: snapshot.generatedAtMs
                )
                switch family {
                case .systemMedium:
                    mediumBody(tunet: tunet, config: config, isStale: isStale, syncTs: syncTs, theme: theme)
                default:
                    smallBody(tunet: tunet, config: config, isStale: isStale, theme: theme)
                }
            } else {
                VStack(alignment: .leading, spacing: theme.stackSpacing) {
                    ThudoHeaderBar(
                        icon: "wifi",
                        title: "TUNet 校园网",
                        badgeText: nil,
                        theme: theme,
                        refreshTarget: "tunet",
                        widgetKind: ThudoWidgetConfig.Kind.tunet,
                        isStale: false
                    )
                    ThudoEmptyStateView(
                        icon: "wifi.exclamationmark",
                        title: "暂无校园网流量缓存",
                        subtitle: "打开 THUdo 同步 TUNet 流量与余额",
                        theme: theme
                    )
                }
            }
        }
        .widgetURL(destination)
    }

    private func ringTint(for tunet: TunetSection, theme: ThudoTheme) -> Color {
        if tunet.isOverQuota { return theme.danger }
        if tunet.usageRatio >= 0.85 { return theme.warning }
        return theme.accent
    }

    @ViewBuilder
    private func smallBody(
        tunet: TunetSection,
        config: ThudoWidgetConfig,
        isStale: Bool,
        theme: ThudoTheme
    ) -> some View {
        let tint = ringTint(for: tunet, theme: theme)
        let pct = Int((min(tunet.usageRatio, 9.99) * 100).rounded())

        VStack(alignment: .leading, spacing: theme.isCompact ? 5 : 7) {
            ThudoHeaderBar(
                icon: "wifi",
                title: "TUNet",
                badgeText: tunet.isOverQuota ? "超额" : "\(pct)%",
                theme: theme,
                refreshTarget: "tunet",
                widgetKind: ThudoWidgetConfig.Kind.tunet,
                isStale: isStale
            )

            HStack(spacing: 10) {
                ZStack {
                    ThudoProgressRing(
                        progress: min(1.0, tunet.usageRatio),
                        lineWidth: 6.5,
                        tint: tint,
                        trackColor: theme.divider
                    )
                    .frame(width: 56, height: 56)

                    VStack(spacing: 0) {
                        Text(tunet.usedGb.map { String(format: "%.1f", $0) } ?? "--")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(theme.primaryText)
                            .thudoMonospacedDigit()
                            .minimumScaleFactor(0.75)
                        Text("GB")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(theme.mutedText)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("免费额度")
                        .font(.system(size: 9.5))
                        .foregroundColor(theme.mutedText)
                    Text(tunet.formattedQuota)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(theme.primaryText)
                        .thudoMonospacedDigit()

                    if let devices = tunet.onlineDevices {
                        Label("\(devices) 台在线", systemImage: "laptopcomputer")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(theme.secondaryText)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity, alignment: .center)

            HStack(spacing: 4) {
                Text("余额")
                    .font(.system(size: 10))
                    .foregroundColor(theme.mutedText)
                Text(tunet.formattedBalance(hideSensitive: config.hideSensitiveAmounts))
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(theme.primaryText)
                    .thudoMonospacedDigit()
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background(theme.surfaceBackground(cornerRadius: 8))
        }
    }

    @ViewBuilder
    private func mediumBody(
        tunet: TunetSection,
        config: ThudoWidgetConfig,
        isStale: Bool,
        syncTs: String?,
        theme: ThudoTheme
    ) -> some View {
        let tint = ringTint(for: tunet, theme: theme)
        let pct = Int((min(tunet.usageRatio, 9.99) * 100).rounded())

        VStack(alignment: .leading, spacing: theme.stackSpacing) {
            ThudoHeaderBar(
                icon: "wifi",
                title: "TUNet 校园网",
                badgeText: tunet.isOverQuota ? "超出免费额" : "已用 \(pct)%",
                theme: theme,
                refreshTarget: "tunet",
                widgetKind: ThudoWidgetConfig.Kind.tunet,
                isStale: isStale,
                syncTimestamp: syncTs
            )

            HStack(spacing: 12) {
                // Left: Circular quota ring
                ZStack {
                    ThudoProgressRing(
                        progress: min(1.0, tunet.usageRatio),
                        lineWidth: 8,
                        tint: tint,
                        trackColor: theme.divider
                    )
                    .frame(width: 78, height: 78)

                    VStack(spacing: 1) {
                        Text(tunet.usedGb.map { String(format: "%.1f", $0) } ?? "--")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(theme.primaryText)
                            .thudoMonospacedDigit()
                            .minimumScaleFactor(0.75)
                        Text("/ \(tunet.formattedQuota)")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(theme.mutedText)
                            .thudoMonospacedDigit()
                    }
                }
                .padding(.leading, 4)

                // Right: Metrics stack
                VStack(alignment: .leading, spacing: 7) {
                    // Quota bar card
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("本月已用流量")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(theme.secondaryText)
                            Spacer()
                            Text(tunet.formattedUsed)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(tint)
                                .thudoMonospacedDigit()
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(theme.divider)
                                Capsule()
                                    .fill(tint)
                                    .frame(width: max(0, geo.size.width * CGFloat(min(1.0, tunet.usageRatio))))
                            }
                        }
                        .frame(height: 5)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(theme.surfaceBackground(cornerRadius: 10))

                    // Balance + online devices row
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1.5) {
                            Text("网费余额")
                                .font(.system(size: 10))
                                .foregroundColor(theme.mutedText)
                            Text(tunet.formattedBalance(hideSensitive: config.hideSensitiveAmounts))
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(theme.primaryText)
                                .thudoMonospacedDigit()
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(theme.surfaceBackground(cornerRadius: 10))

                        VStack(alignment: .leading, spacing: 1.5) {
                            Text("在线设备")
                                .font(.system(size: 10))
                                .foregroundColor(theme.mutedText)
                            Text(tunet.onlineDevices.map { "\($0) 台" } ?? "--")
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(theme.primaryText)
                                .thudoMonospacedDigit()
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(theme.surfaceBackground(cornerRadius: 10))
                    }
                }
            }
        }
    }
}

// MARK: - TUNet Widget Configuration

struct ThudoTunetWidget: Widget {
    let kind: String = ThudoWidgetConfig.Kind.tunet

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ThudoTunetProvider()) { entry in
            ThudoTunetEntryView(entry: entry)
        }
        .configurationDisplayName("TUNet 校园网")
        .description("实时查看本月校园网已用流量、免费额度、在线设备与网费余额。")
        .supportedFamilies([.systemSmall, .systemMedium])
        .thudoContentMarginsDisabled()
    }
}
