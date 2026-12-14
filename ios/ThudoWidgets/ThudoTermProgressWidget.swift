import SwiftUI
import WidgetKit

// MARK: - Term Progress Timeline Provider (100% Local Time Self-Evolving)

struct ThudoTermProgressProvider: TimelineProvider {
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
        let timeline = ThudoTimelineBuilder.buildTimeline(for: .termProgress, snapshot: snapshot, now: now)
        completion(timeline)
    }
}

// MARK: - Term Progress Widget Views

struct ThudoTermProgressEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ThudoWidgetEntry

    var body: some View {
        let snapshot = entry.snapshot
        let config = snapshot?.config ?? .default
        let destination = ThudoWidgetConfig.termProgressURL

        #if os(iOS)
        if #available(iOS 16.0, *) {
            switch family {
            case .accessoryCircular:
                accessoryCircularView(snapshot: snapshot)
                    .thudoClearAccessoryBackground()
                    .widgetURL(destination)
            case .accessoryInline:
                accessoryInlineView(snapshot: snapshot)
                    .thudoClearAccessoryBackground()
                    .widgetURL(destination)
            default:
                systemSmallView(snapshot: snapshot, config: config, destination: destination)
            }
        } else {
            systemSmallView(snapshot: snapshot, config: config, destination: destination)
        }
        #else
        systemSmallView(snapshot: snapshot, config: config, destination: destination)
        #endif
    }

    // MARK: iOS 16+ Lock Screen Accessory Views

    #if os(iOS)
    @available(iOS 16.0, *)
    @ViewBuilder
    private func accessoryCircularView(snapshot: ThudoWidgetSnapshot?) -> some View {
        if let info = snapshot?.termProgress(at: entry.date) {
            Gauge(value: info.progress, in: 0...1) {
                Text("学期")
            } currentValueLabel: {
                Text(info.isBeforeStart ? "待启" : "\(info.currentWeek)周")
                    .font(.system(size: 12.5, weight: .bold))
                    .thudoMonospacedDigit()
                    .minimumScaleFactor(0.75)
            }
            .gaugeStyle(.accessoryCircular)
        } else {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: "calendar")
                        .font(.caption)
                    Text("校历")
                        .font(.system(size: 9, weight: .semibold))
                }
            }
        }
    }

    @available(iOS 16.0, *)
    @ViewBuilder
    private func accessoryInlineView(snapshot: ThudoWidgetSnapshot?) -> some View {
        if let info = snapshot?.termProgress(at: entry.date) {
            let pct = Int((info.progress * 100).rounded())
            if info.isBeforeStart {
                Label("距开学 \(info.daysRemaining) 天", systemImage: "calendar")
            } else if info.isEnded {
                Label("本学期已结课 · 100%", systemImage: "checkmark.seal")
            } else {
                Label("第\(info.currentWeek)/\(info.totalWeeks)周 · \(pct)%", systemImage: "calendar")
            }
        } else {
            Label("THUdo 校历", systemImage: "calendar")
        }
    }
    #endif

    // MARK: System Small Card

    @ViewBuilder
    private func systemSmallView(
        snapshot: ThudoWidgetSnapshot?,
        config: ThudoWidgetConfig,
        destination: URL
    ) -> some View {
        ThudoWidgetContainer(config: config, isSmall: true) { theme in
            if let snapshot = snapshot, let info = snapshot.termProgress(at: entry.date) {
                let pct = Int((info.progress * 100).rounded())
                VStack(alignment: .leading, spacing: theme.isCompact ? 5 : 7) {
                    ThudoHeaderBar(
                        icon: "calendar.circle.fill",
                        title: "学期进度",
                        badgeText: "\(pct)%",
                        theme: theme,
                        refreshTarget: "schedule",
                        widgetKind: ThudoWidgetConfig.Kind.termProgress,
                        isStale: false
                    )

                    HStack(spacing: 10) {
                        ZStack {
                            ThudoProgressRing(
                                progress: info.progress,
                                lineWidth: 7,
                                tint: info.isEnded ? theme.success : theme.accent,
                                trackColor: theme.divider
                            )
                            .frame(width: 62, height: 62)

                            VStack(spacing: 0) {
                                if info.isBeforeStart {
                                    Text("未开学")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(theme.primaryText)
                                } else {
                                    Text("\(info.currentWeek)周")
                                        .font(.system(size: 14.5, weight: .bold))
                                        .foregroundColor(theme.primaryText)
                                        .thudoMonospacedDigit()
                                    Text("共\(info.totalWeeks)周")
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundColor(theme.mutedText)
                                        .thudoMonospacedDigit()
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(info.isBeforeStart ? "距开学" : (info.isEnded ? "本学期" : "剩余"))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(theme.mutedText)

                            if info.isEnded {
                                Text("已结课")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(theme.success)
                            } else {
                                HStack(alignment: .firstTextBaseline, spacing: 2) {
                                    Text("\(info.daysRemaining)")
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundColor(theme.primaryText)
                                        .thudoMonospacedDigit()
                                    Text("天")
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundColor(theme.secondaryText)
                                }
                            }

                            Text("第\(info.daysElapsed)/\(info.totalDays)天")
                                .font(.system(size: 9.5))
                                .foregroundColor(theme.mutedText)
                                .thudoMonospacedDigit()
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxHeight: .infinity, alignment: .center)

                    if let sem = snapshot.semesterLabel, !sem.isEmpty {
                        Text(sem)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(theme.secondaryText)
                            .lineLimit(1)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: theme.stackSpacing) {
                    ThudoHeaderBar(
                        icon: "calendar.circle.fill",
                        title: "学期进度",
                        badgeText: nil,
                        theme: theme,
                        refreshTarget: "schedule",
                        widgetKind: ThudoWidgetConfig.Kind.termProgress,
                        isStale: false
                    )
                    ThudoEmptyStateView(
                        icon: "calendar",
                        title: "暂无校历信息",
                        subtitle: "打开 THUdo 同步当前学期校历",
                        theme: theme
                    )
                }
            }
        }
        .widgetURL(destination)
    }
}

// MARK: - Term Progress Widget Configuration

struct ThudoTermProgressWidget: Widget {
    let kind: String = ThudoWidgetConfig.Kind.termProgress

    private var supportedWidgetFamilies: [WidgetFamily] {
        #if os(iOS)
        if #available(iOS 16.0, *) {
            return [.systemSmall, .accessoryCircular, .accessoryInline]
        }
        return [.systemSmall]
        #else
        return [.systemSmall]
        #endif
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ThudoTermProgressProvider()) { entry in
            ThudoTermProgressEntryView(entry: entry)
        }
        .configurationDisplayName("学期进度")
        .description("校历周次与学期进度环，按本地时间自动演进，支持锁屏小组件。")
        .supportedFamilies(supportedWidgetFamilies)
        .thudoContentMarginsDisabled()
    }
}
