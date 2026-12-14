import SwiftUI
import WidgetKit

// MARK: - Laundry Timeline Provider (15m Short TTL)

struct ThudoLaundryProvider: TimelineProvider {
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
        let timeline = ThudoTimelineBuilder.buildTimeline(for: .laundry, snapshot: snapshot, now: now)
        completion(timeline)
    }
}

// MARK: - Laundry Widget Views

struct ThudoLaundryEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ThudoWidgetEntry

    var body: some View {
        let snapshot = entry.snapshot
        let config = snapshot?.config ?? .default
        let authState = snapshot?.authState ?? .signedOut
        let destination = authState.isAuthenticated ? ThudoWidgetConfig.laundryURL : ThudoWidgetConfig.authURL

        ThudoWidgetContainer(config: config, isSmall: family == .systemSmall) { theme in
            if !authState.isAuthenticated {
                ThudoAuthPromptView(authState: authState, theme: theme, compact: family == .systemSmall)
            } else if let laundry = snapshot?.laundry, laundry.hasSyncedData, let snapshot = snapshot {
                let isStale = laundry.isStale(at: entry.date, fallbackGeneratedAtMs: snapshot.generatedAtMs)
                let syncTs = ThudoFreshness.syncTimestampLabel(
                    fetchedAtMs: laundry.fetchedAtMs,
                    fallbackGeneratedAtMs: snapshot.generatedAtMs
                )
                switch family {
                case .systemMedium:
                    mediumBody(laundry: laundry, snapshot: snapshot, isStale: isStale, syncTs: syncTs, theme: theme)
                default:
                    smallBody(laundry: laundry, snapshot: snapshot, isStale: isStale, syncTs: syncTs, theme: theme)
                }
            } else {
                let configuredBuilding = snapshot?.laundry?.buildingName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                VStack(alignment: .leading, spacing: theme.stackSpacing) {
                    ThudoHeaderBar(
                        icon: ThudoSFSymbol.washer,
                        title: configuredBuilding.isEmpty ? "宿舍洗衣机" : configuredBuilding,
                        badgeText: nil,
                        theme: theme,
                        refreshTarget: "laundry",
                        widgetKind: ThudoWidgetConfig.Kind.laundry,
                        isStale: false
                    )
                    ThudoEmptyStateView(
                        icon: ThudoSFSymbol.washer,
                        title: "暂无洗衣机状态",
                        subtitle: configuredBuilding.isEmpty
                            ? "在 THUdo 中选择宿舍楼后自动同步"
                            : "打开 THUdo 刷新\(configuredBuilding)实况",
                        theme: theme
                    )
                }
            }
        }
        .widgetURL(destination)
    }

    @ViewBuilder
    private func smallBody(
        laundry: LaundrySection,
        snapshot: ThudoWidgetSnapshot,
        isStale: Bool,
        syncTs: String?,
        theme: ThudoTheme
    ) -> some View {
        let freeW = laundry.freeWashers ?? 0
        let totalW = laundry.totalWashers ?? 0
        let freeD = laundry.freeDryers ?? 0
        let totalD = laundry.totalDryers ?? 0
        let washerColor = freeW > 0 ? theme.success : theme.warning

        VStack(alignment: .leading, spacing: theme.isCompact ? 6 : 8) {
            ThudoHeaderBar(
                icon: ThudoSFSymbol.washer,
                title: "洗衣机",
                badgeText: nil,
                theme: theme,
                refreshTarget: "laundry",
                widgetKind: ThudoWidgetConfig.Kind.laundry,
                isStale: isStale
            )

            // Main washer availability block + dot matrix
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(freeW)")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(washerColor)
                    .thudoMonospacedDigit()
                Text("/ \(totalW) 空闲")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(theme.secondaryText)
                    .thudoMonospacedDigit()
                Spacer(minLength: 0)
            }

            ThudoMachineDotMatrix(
                free: freeW,
                total: totalW,
                activeColor: washerColor,
                inactiveColor: theme.divider,
                dotSize: 7,
                spacing: 4.5
            )

            // Dryer pill
            if totalD > 0 {
                HStack(spacing: 5) {
                    Image(systemName: ThudoSFSymbol.dryer)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(freeD > 0 ? theme.info : theme.mutedText)
                    Text("烘干 \(freeD)/\(totalD)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(theme.primaryText)
                        .thudoMonospacedDigit()
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(theme.surfaceBackground(cornerRadius: 9))
            }

            Spacer(minLength: 0)

            HStack(spacing: 4) {
                if freeW == 0,
                   let soonestDate = laundry.estimatedSoonestFreeDate(fallbackGeneratedAtMs: snapshot.generatedAtMs),
                   soonestDate > entry.date {
                    Text(ThudoDateFmt.countdown(to: soonestDate, from: entry.date, prefix: "约", suffix: "后空闲", imminentLabel: "即将空闲"))
                        .foregroundColor(theme.warning)
                        .thudoMonospacedDigit()
                } else if freeW == 0, let mins = laundry.soonestFreeMinutes, mins > 0 {
                    Text("约\(ThudoDateFmt.compactDuration(TimeInterval(mins * 60)))后空闲")
                        .foregroundColor(theme.warning)
                        .thudoMonospacedDigit()
                } else {
                    Text(laundry.buildingName ?? "未绑定楼栋")
                        .foregroundColor(theme.mutedText)
                }
                Spacer(minLength: 2)
                if theme.config.showSyncTimestamp, let ts = syncTs, !isStale {
                    Text(ts)
                        .foregroundColor(theme.mutedText)
                        .thudoMonospacedDigit()
                }
            }
            .font(.system(size: 10, weight: .medium))
            .lineLimit(1)
        }
    }

    @ViewBuilder
    private func mediumBody(
        laundry: LaundrySection,
        snapshot: ThudoWidgetSnapshot,
        isStale: Bool,
        syncTs: String?,
        theme: ThudoTheme
    ) -> some View {
        let freeW = laundry.freeWashers ?? 0
        let totalW = laundry.totalWashers ?? 0
        let freeD = laundry.freeDryers ?? 0
        let totalD = laundry.totalDryers ?? 0

        VStack(alignment: .leading, spacing: theme.stackSpacing) {
            ThudoHeaderBar(
                icon: ThudoSFSymbol.washer,
                title: laundry.buildingName ?? "宿舍洗衣机",
                badgeText: nil,
                theme: theme,
                refreshTarget: "laundry",
                widgetKind: ThudoWidgetConfig.Kind.laundry,
                isStale: isStale,
                syncTimestamp: syncTs
            )

            HStack(spacing: 10) {
                machineCard(
                    title: "洗衣机",
                    icon: ThudoSFSymbol.washer,
                    free: freeW,
                    total: totalW,
                    activeColor: theme.success,
                    activeBg: theme.successSoft,
                    theme: theme
                )

                machineCard(
                    title: "烘干机",
                    icon: ThudoSFSymbol.dryer,
                    free: freeD,
                    total: totalD,
                    activeColor: theme.info,
                    activeBg: theme.infoSoft,
                    theme: theme
                )
            }

            HStack(spacing: 6) {
                Image(systemName: freeW > 0 ? "checkmark.circle.fill" : "clock.fill")
                    .font(.system(size: 11))
                    .foregroundColor(freeW > 0 ? theme.success : theme.warning)

                if freeW > 0 {
                    Text("当前有 \(freeW) 台洗衣机空闲，可直接前往")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(theme.secondaryText)
                        .lineLimit(1)
                } else if let soonestDate = laundry.estimatedSoonestFreeDate(fallbackGeneratedAtMs: snapshot.generatedAtMs),
                          soonestDate > entry.date {
                    Text("全部使用中 · \(ThudoDateFmt.countdown(to: soonestDate, from: entry.date, prefix: "约", suffix: "后空闲", imminentLabel: "即将空闲"))")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(theme.warning)
                        .thudoMonospacedDigit()
                        .lineLimit(1)
                } else if let mins = laundry.soonestFreeMinutes, mins > 0 {
                    Text("全部使用中 · 约\(ThudoDateFmt.compactDuration(TimeInterval(mins * 60)))后空闲")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(theme.warning)
                        .thudoMonospacedDigit()
                        .lineLimit(1)
                } else {
                    Text("当前暂无空闲洗衣机，点击右上角刷新")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(theme.mutedText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6.5)
            .background(theme.surfaceBackground(cornerRadius: 10))
        }
    }

    @ViewBuilder
    private func machineCard(
        title: String,
        icon: String,
        free: Int,
        total: Int,
        activeColor: Color,
        activeBg: Color,
        theme: ThudoTheme
    ) -> some View {
        let accent = free > 0 ? activeColor : theme.warning

        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(accent)
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(theme.secondaryText)
                Spacer(minLength: 2)
                ThudoStatusPill(
                    text: total == 0 ? "无设备" : (free > 0 ? "有空" : "全忙"),
                    foreground: accent,
                    background: free > 0 ? activeBg : theme.warningSoft
                )
            }

            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(free)")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundColor(accent)
                    .thudoMonospacedDigit()
                Text("/ \(total)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(theme.mutedText)
                    .thudoMonospacedDigit()
            }

            ThudoMachineDotMatrix(
                free: free,
                total: total,
                activeColor: accent,
                inactiveColor: theme.divider,
                dotSize: 6.5,
                spacing: 4
            )
        }
        .padding(theme.innerCardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surfaceBackground(cornerRadius: 12))
    }
}

// MARK: - Laundry Widget Configuration

struct ThudoLaundryWidget: Widget {
    let kind: String = ThudoWidgetConfig.Kind.laundry

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ThudoLaundryProvider()) { entry in
            ThudoLaundryEntryView(entry: entry)
        }
        .configurationDisplayName("宿舍洗衣机")
        .description("15 分钟实时保鲜，一眼查看宿舍楼洗衣机与烘干机空闲数。")
        .supportedFamilies([.systemSmall, .systemMedium])
        .thudoContentMarginsDisabled()
    }
}
