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
            } else if let tunet = snapshot?.tunet, tunet.hasSyncedData, let snapshot = snapshot {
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
        if let ratio = tunet.usageRatio, ratio >= 0.85 { return theme.warning }
        return theme.accent
    }

    @ViewBuilder
    private func deviceDotsView(count: Int, maxDots: Int = 5, tint: Color, theme: ThudoTheme) -> some View {
        let clamped = max(0, min(maxDots, count))
        HStack(spacing: 3.5) {
            ForEach(0..<maxDots, id: \.self) { idx in
                Circle()
                    .fill(idx < clamped ? tint : theme.divider)
                    .frame(width: 6, height: 6)
            }
        }
    }

    @ViewBuilder
    private func smallBody(
        tunet: TunetSection,
        config: ThudoWidgetConfig,
        isStale: Bool,
        theme: ThudoTheme
    ) -> some View {
        let tint = ringTint(for: tunet, theme: theme)
        let ratio = tunet.usageRatio
        let badgeText: String? = {
            if tunet.isOverQuota { return "超额" }
            if let ratio = ratio {
                return "\(Int((min(ratio, 9.99) * 100).rounded()))%"
            }
            return nil
        }()

        VStack(alignment: .leading, spacing: theme.isCompact ? 4 : 6) {
            ThudoHeaderBar(
                icon: "wifi",
                title: "TUNet",
                badgeText: badgeText,
                theme: theme,
                refreshTarget: "tunet",
                widgetKind: ThudoWidgetConfig.Kind.tunet,
                isStale: isStale
            )

            // 180-degree Semicircular Traffic Gauge
            ZStack(alignment: .bottom) {
                ThudoSemicircleGauge(
                    progress: min(1.0, ratio ?? 0),
                    lineWidth: 8,
                    tint: tint,
                    trackColor: theme.divider
                )
                .frame(width: 112, height: 58)

                VStack(spacing: 0) {
                    Text(tunet.usedGb.map { String(format: "%.1f", $0) } ?? "--")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(theme.primaryText)
                        .thudoMonospacedDigit()
                        .minimumScaleFactor(0.75)
                    if let quotaText = tunet.formattedQuota {
                        Text("/ \(quotaText)")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(theme.mutedText)
                            .thudoMonospacedDigit()
                    } else {
                        Text("GB")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(theme.mutedText)
                    }
                }
                .padding(.bottom, 1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

            HStack(spacing: 6) {
                if let bal = tunet.balanceYuan, bal > 0.005 {
                    HStack(spacing: 3) {
                        Text("余额")
                            .font(.system(size: 9.5))
                            .foregroundColor(theme.mutedText)
                        Text(tunet.formattedBalance(hideSensitive: config.hideSensitiveAmounts))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(theme.primaryText)
                            .thudoMonospacedDigit()
                    }
                } else {
                    Text("校园网免费")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(theme.secondaryText)
                }
                Spacer(minLength: 2)
                if let devices = tunet.onlineDevices {
                    Text("\(devices)台")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(tint)
                        .thudoMonospacedDigit()
                }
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
        let ratio = tunet.usageRatio
        let badgeText: String? = {
            if tunet.isOverQuota { return "超出免费额" }
            if let ratio = ratio {
                return "已用 \(Int((min(ratio, 9.99) * 100).rounded()))%"
            }
            return nil
        }()

        VStack(alignment: .leading, spacing: theme.stackSpacing) {
            ThudoHeaderBar(
                icon: "wifi",
                title: "TUNet 校园网",
                badgeText: badgeText,
                theme: theme,
                refreshTarget: "tunet",
                widgetKind: ThudoWidgetConfig.Kind.tunet,
                isStale: isStale,
                syncTimestamp: syncTs
            )

            HStack(spacing: 12) {
                // Left: 180-degree Semicircular Traffic Gauge
                VStack(spacing: 4) {
                    ZStack(alignment: .bottom) {
                        ThudoSemicircleGauge(
                            progress: min(1.0, ratio ?? 0),
                            lineWidth: 9.5,
                            tint: tint,
                            trackColor: theme.divider
                        )
                        .frame(width: 128, height: 66)

                        VStack(spacing: 1) {
                            Text(tunet.usedGb.map { String(format: "%.1f", $0) } ?? "--")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(theme.primaryText)
                                .thudoMonospacedDigit()
                                .minimumScaleFactor(0.75)
                            if let quotaText = tunet.formattedQuota {
                                Text("/ \(quotaText)")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundColor(theme.mutedText)
                                    .thudoMonospacedDigit()
                            } else {
                                Text("GB")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundColor(theme.mutedText)
                            }
                        }
                        .padding(.bottom, 1)
                    }

                    if let quotaText = tunet.formattedQuota {
                        Text(tunet.isOverQuota ? "已超 \(quotaText) 免费额" : "免费额度 \(quotaText)")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(tint)
                    } else {
                        Text("免费额度未同步")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(theme.mutedText)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .center)

                // Right: Online device dots + balance pill
                VStack(alignment: .leading, spacing: 7) {
                    // Online devices card with indicator dots
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("在线设备")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(theme.secondaryText)
                            Spacer()
                            Text(tunet.onlineDevices.map { "\($0) 台" } ?? "--")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(theme.primaryText)
                                .thudoMonospacedDigit()
                        }
                        deviceDotsView(
                            count: tunet.onlineDevices ?? 0,
                            maxDots: 5,
                            tint: theme.success,
                            theme: theme
                        )
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.surfaceBackground(cornerRadius: 10))

                    // Plan / balance pill card
                    HStack(spacing: 6) {
                        if let bal = tunet.balanceYuan, bal > 0.005 {
                            VStack(alignment: .leading, spacing: 1.5) {
                                Text("网费余额")
                                    .font(.system(size: 10))
                                    .foregroundColor(theme.mutedText)
                                Text(tunet.formattedBalance(hideSensitive: config.hideSensitiveAmounts))
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(theme.primaryText)
                                    .thudoMonospacedDigit()
                                    .lineLimit(1)
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 1.5) {
                                Text("计费状态")
                                    .font(.system(size: 10))
                                    .foregroundColor(theme.mutedText)
                                Text("校园网免费")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(theme.primaryText)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 4)
                        if tunet.effectiveQuotaGb != nil {
                            ThudoStatusPill(
                                text: tunet.isOverQuota ? "计费中" : "免计费",
                                foreground: tint,
                                background: tunet.isOverQuota ? theme.dangerSoft : theme.accentSoft
                            )
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.surfaceBackground(cornerRadius: 10))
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
