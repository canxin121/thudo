import SwiftUI
import WidgetKit

// MARK: - Learn Updates Timeline Provider

struct ThudoLearnUpdatesProvider: TimelineProvider {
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
        let timeline = ThudoTimelineBuilder.buildTimeline(for: .learnUpdates, snapshot: snapshot, now: now)
        completion(timeline)
    }
}

// MARK: - Learn Updates Widget Views

struct ThudoLearnUpdatesEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ThudoWidgetEntry

    var body: some View {
        let snapshot = entry.snapshot
        let config = snapshot?.config ?? .default
        let authState = snapshot?.authState ?? .signedOut
        let destination = authState.isAuthenticated ? ThudoWidgetConfig.learnURL : ThudoWidgetConfig.authURL

        ThudoWidgetContainer(config: config, isSmall: family == .systemSmall) { theme in
            if !authState.isAuthenticated {
                ThudoAuthPromptView(authState: authState, theme: theme, compact: family == .systemSmall)
            } else if let learn = snapshot?.learnUpdates, learn.hasSyncedData, let snapshot = snapshot {
                let isStale = learn.isStale(at: entry.date, fallbackGeneratedAtMs: snapshot.generatedAtMs)
                let syncTs = ThudoFreshness.syncTimestampLabel(
                    fetchedAtMs: learn.fetchedAtMs,
                    fallbackGeneratedAtMs: snapshot.generatedAtMs
                )
                switch family {
                case .systemSmall:
                    smallBody(learn: learn, isStale: isStale, theme: theme)
                case .systemLarge:
                    largeBody(learn: learn, isStale: isStale, syncTs: syncTs, theme: theme)
                default:
                    mediumBody(learn: learn, isStale: isStale, syncTs: syncTs, theme: theme)
                }
            } else {
                VStack(alignment: .leading, spacing: theme.stackSpacing) {
                    ThudoHeaderBar(
                        icon: "graduationcap.fill",
                        title: family == .systemSmall ? "网络学堂" : "网络学堂新动态",
                        badgeText: nil,
                        theme: theme,
                        refreshTarget: "learn_updates",
                        widgetKind: ThudoWidgetConfig.Kind.learnUpdates,
                        isStale: false
                    )
                    ThudoEmptyStateView(
                        icon: "graduationcap",
                        title: "暂无网络学堂动态",
                        subtitle: "打开 THUdo 同步课程公告、课件与成绩",
                        theme: theme
                    )
                }
            }
        }
        .widgetURL(destination)
    }

    private func kindStyle(for item: LearnUpdateItem, theme: ThudoTheme) -> (fg: Color, bg: Color) {
        switch item.kind.lowercased() {
        case "homework", "assignment", "ddl":
            return (theme.warning, theme.warningSoft)
        case "file", "courseware", "document":
            return (theme.info, theme.infoSoft)
        case "grade", "score":
            return (theme.success, theme.successSoft)
        case "discussion", "forum":
            return (theme.accent, theme.accentSoft)
        default:
            return (theme.accent, theme.accentSoft)
        }
    }

    private func typeSegments(for items: [LearnUpdateItem], theme: ThudoTheme) -> [ThudoSegmentedBar.Segment] {
        var homework = 0
        var files = 0
        var noticeAndOther = 0
        for item in items {
            switch item.kind.lowercased() {
            case "homework", "assignment", "ddl":
                homework += 1
            case "file", "courseware", "document":
                files += 1
            default:
                noticeAndOther += 1
            }
        }
        return [
            ThudoSegmentedBar.Segment(id: "hw", weight: Double(homework), color: theme.warning),
            ThudoSegmentedBar.Segment(id: "file", weight: Double(files), color: theme.info),
            ThudoSegmentedBar.Segment(id: "notice", weight: Double(noticeAndOther), color: theme.accent)
        ]
    }

    @ViewBuilder
    private func smallBody(
        learn: LearnUpdatesSection,
        isStale: Bool,
        theme: ThudoTheme
    ) -> some View {
        let items = learn.sortedItems
        let unread = learn.resolvedUnreadCount

        VStack(alignment: .leading, spacing: theme.isCompact ? 6 : 8) {
            ThudoHeaderBar(
                icon: "graduationcap.fill",
                title: "网络学堂",
                badgeText: nil,
                theme: theme,
                refreshTarget: "learn_updates",
                widgetKind: ThudoWidgetConfig.Kind.learnUpdates,
                isStale: isStale
            )

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(unread)")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(unread > 0 ? theme.accent : theme.mutedText)
                    .thudoMonospacedDigit()
                Text("条未读")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(theme.secondaryText)
                Spacer(minLength: 0)
            }

            ThudoSegmentedBar(
                segments: typeSegments(for: items, theme: theme),
                trackColor: theme.divider,
                height: 4
            )

            if let latest = items.first {
                let style = kindStyle(for: latest, theme: theme)
                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 4) {
                        ThudoStatusPill(text: latest.kindLabel, foreground: style.fg, background: style.bg)
                        Text(latest.courseName)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(theme.mutedText)
                            .lineLimit(1)
                    }
                    Text(latest.title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(theme.primaryText)
                        .lineLimit(2)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.surfaceBackground(cornerRadius: 10))
                .opacity(unread > 0 ? 1.0 : 0.72)
            } else {
                Text("暂无新的课程动态")
                    .font(.system(size: 11))
                    .foregroundColor(theme.mutedText)
            }

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func mediumBody(
        learn: LearnUpdatesSection,
        isStale: Bool,
        syncTs: String?,
        theme: ThudoTheme
    ) -> some View {
        let items = learn.sortedItems
        let unread = learn.resolvedUnreadCount

        VStack(alignment: .leading, spacing: theme.isCompact ? 5 : 6.5) {
            ThudoHeaderBar(
                icon: "graduationcap.fill",
                title: "网络学堂新动态",
                badgeText: unread > 0 ? "\(unread) 条未读" : nil,
                theme: theme,
                refreshTarget: "learn_updates",
                widgetKind: ThudoWidgetConfig.Kind.learnUpdates,
                isStale: isStale,
                syncTimestamp: syncTs
            )

            if items.isEmpty {
                ThudoEmptyStateView(
                    icon: "checkmark.circle",
                    title: "暂无新的课程动态",
                    subtitle: "所有公告、课件与作业都已查收",
                    theme: theme
                )
            } else {
                ThudoSegmentedBar(
                    segments: typeSegments(for: items, theme: theme),
                    trackColor: theme.divider,
                    height: 4
                )

                VStack(spacing: theme.isCompact ? 5 : 6.5) {
                    ForEach(Array(items.prefix(3).enumerated()), id: \.element.id) { index, item in
                        updateRow(item: item, isRead: index >= unread, theme: theme)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private func largeBody(
        learn: LearnUpdatesSection,
        isStale: Bool,
        syncTs: String?,
        theme: ThudoTheme
    ) -> some View {
        let items = learn.sortedItems
        let unread = learn.resolvedUnreadCount

        VStack(alignment: .leading, spacing: theme.stackSpacing) {
            ThudoHeaderBar(
                icon: "graduationcap.fill",
                title: "网络学堂新动态",
                badgeText: unread > 0 ? "\(unread) 条未读" : nil,
                theme: theme,
                refreshTarget: "learn_updates",
                widgetKind: ThudoWidgetConfig.Kind.learnUpdates,
                isStale: isStale,
                syncTimestamp: syncTs
            )

            if let latest = items.first {
                let style = kindStyle(for: latest, theme: theme)

                ThudoSegmentedBar(
                    segments: typeSegments(for: items, theme: theme),
                    trackColor: theme.divider,
                    height: 4
                )

                // Featured latest update card
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        ThudoStatusPill(text: latest.kindLabel, foreground: style.fg, background: style.bg)
                        Text(latest.courseName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(theme.secondaryText)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if let pub = latest.publishedDate {
                            Text(ThudoDateFmt.compactRelative(from: pub, to: entry.date))
                                .font(.system(size: 10))
                                .foregroundColor(theme.mutedText)
                                .thudoMonospacedDigit()
                        }
                    }

                    Text(latest.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(theme.primaryText)
                        .lineLimit(2)
                }
                .padding(theme.innerCardPadding + 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.surfaceBackground(cornerRadius: 12))
                .opacity(unread > 0 ? 1.0 : 0.72)

                let rest = Array(items.dropFirst().prefix(5))
                if !rest.isEmpty {
                    VStack(spacing: theme.isCompact ? 6 : 7.5) {
                        ForEach(Array(rest.enumerated()), id: \.element.id) { offset, item in
                            updateRow(item: item, isRead: (offset + 1) >= unread, theme: theme)
                        }
                    }
                }
                Spacer(minLength: 0)
            } else {
                ThudoEmptyStateView(
                    icon: "checkmark.circle",
                    title: "暂无新的课程动态",
                    subtitle: "网络学堂近期无新公告、课件或成绩发布",
                    theme: theme
                )
            }
        }
    }

    @ViewBuilder
    private func updateRow(item: LearnUpdateItem, isRead: Bool, theme: ThudoTheme) -> some View {
        let style = kindStyle(for: item, theme: theme)

        HStack(spacing: 8) {
            Image(systemName: item.kindSymbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(style.fg)
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(style.bg))

            VStack(alignment: .leading, spacing: 1.5) {
                Text(item.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(theme.primaryText)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    Text(item.courseName)
                        .lineLimit(1)
                    if let pub = item.publishedDate {
                        Text("· \(ThudoDateFmt.compactRelative(from: pub, to: entry.date))")
                            .thudoMonospacedDigit()
                    }
                }
                .font(.system(size: 10))
                .foregroundColor(theme.mutedText)
                .lineLimit(1)
            }

            Spacer(minLength: 4)

            ThudoStatusPill(text: item.kindLabel, foreground: style.fg, background: style.bg)
        }
        .opacity(isRead ? 0.72 : 1.0)
    }
}

// MARK: - Learn Updates Widget Configuration

struct ThudoLearnUpdatesWidget: Widget {
    let kind: String = ThudoWidgetConfig.Kind.learnUpdates

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ThudoLearnUpdatesProvider()) { entry in
            ThudoLearnUpdatesEntryView(entry: entry)
        }
        .configurationDisplayName("网络学堂新动态")
        .description("集中展示网络学堂最新公告、课件、作业与成绩动态。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .thudoContentMarginsDisabled()
    }
}
