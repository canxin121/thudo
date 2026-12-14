import SwiftUI
import WidgetKit

// MARK: - Schedule Timeline Provider

struct ThudoScheduleProvider: TimelineProvider {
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
        let timeline = ThudoTimelineBuilder.buildTimeline(for: .schedule, snapshot: snapshot, now: now)
        completion(timeline)
    }
}

// MARK: - Schedule Widget Views

struct ThudoScheduleEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ThudoWidgetEntry

    var body: some View {
        let snapshot = entry.snapshot
        let config = snapshot?.config ?? .default
        let authState = snapshot?.authState ?? .signedOut
        let destination = authState.isAuthenticated ? ThudoWidgetConfig.scheduleURL : ThudoWidgetConfig.authURL

        #if os(iOS)
        if #available(iOS 16.0, *) {
            switch family {
            case .accessoryInline:
                accessoryInlineView(snapshot: snapshot, config: config, authState: authState)
                    .thudoClearAccessoryBackground()
                    .widgetURL(destination)
            case .accessoryRectangular:
                accessoryRectangularView(snapshot: snapshot, config: config, authState: authState)
                    .thudoClearAccessoryBackground()
                    .widgetURL(destination)
            case .accessoryCircular:
                accessoryCircularView(snapshot: snapshot, config: config, authState: authState)
                    .thudoClearAccessoryBackground()
                    .widgetURL(destination)
            default:
                systemWidgetView(snapshot: snapshot, config: config, authState: authState, destination: destination)
            }
        } else {
            systemWidgetView(snapshot: snapshot, config: config, authState: authState, destination: destination)
        }
        #else
        systemWidgetView(snapshot: snapshot, config: config, authState: authState, destination: destination)
        #endif
    }

    @ViewBuilder
    private func systemWidgetView(
        snapshot: ThudoWidgetSnapshot?,
        config: ThudoWidgetConfig,
        authState: ThudoAuthState,
        destination: URL
    ) -> some View {
        ThudoWidgetContainer(config: config, isSmall: family == .systemSmall) { theme in
            if !authState.isAuthenticated {
                ThudoAuthPromptView(authState: authState, theme: theme, compact: family == .systemSmall)
            } else if let schedule = snapshot?.schedule, schedule.hasSyncedData, let snapshot = snapshot {
                let isStale = schedule.isStale(at: entry.date, fallbackGeneratedAtMs: snapshot.generatedAtMs)
                let syncTs = ThudoFreshness.syncTimestampLabel(
                    fetchedAtMs: schedule.fetchedAtMs,
                    fallbackGeneratedAtMs: snapshot.generatedAtMs
                )
                switch family {
                case .systemMedium:
                    mediumBody(snapshot: snapshot, schedule: schedule, isStale: isStale, syncTs: syncTs, theme: theme)
                default:
                    smallBody(snapshot: snapshot, schedule: schedule, isStale: isStale, syncTs: syncTs, theme: theme)
                }
            } else {
                VStack(alignment: .leading, spacing: theme.stackSpacing) {
                    ThudoHeaderBar(
                        icon: "calendar",
                        title: family == .systemSmall ? "课表" : "今日课表",
                        badgeText: snapshot?.compactWeekBadgeText(at: entry.date),
                        theme: theme,
                        refreshTarget: "schedule",
                        widgetKind: ThudoWidgetConfig.Kind.schedule,
                        isStale: false
                    )
                    ThudoEmptyStateView(
                        icon: "arrow.triangle.2.circlepath",
                        title: "正在同步课表",
                        subtitle: "请稍候或打开 THUdo 刷新课表",
                        theme: theme
                    )
                }
            }
        }
        .widgetURL(destination)
    }

    // MARK: iOS 16+ Lock Screen Accessory Views

    #if os(iOS)
    @available(iOS 16.0, *)
    @ViewBuilder
    private func accessoryInlineView(
        snapshot: ThudoWidgetSnapshot?,
        config: ThudoWidgetConfig,
        authState: ThudoAuthState
    ) -> some View {
        if !authState.isAuthenticated {
            Label("THUdo 未登录", systemImage: "calendar")
        } else if !(snapshot?.schedule?.hasSyncedData ?? false) {
            Label("正在同步课表", systemImage: "calendar")
        } else if let spotlight = snapshot?.schedule?.spotlightEvent(
            at: entry.date,
            allowTomorrowFallback: config.showTomorrowPreview
        ) {
            let e = spotlight.event
            let timeStr = e.startLabel ?? ThudoDateFmt.hhmm(e.startDate)
            let prefix = spotlight.isOngoing ? "上课中" : (spotlight.isToday ? timeStr : "明 \(timeStr)")
            Label("\(prefix) \(e.title)", systemImage: "calendar")
        } else {
            let hadToday = !(snapshot?.schedule?.events(onDay: entry.date).isEmpty ?? true)
            Label(hadToday ? "今日课程已结束" : "今日暂无排课", systemImage: "checkmark.circle")
        }
    }

    @available(iOS 16.0, *)
    @ViewBuilder
    private func accessoryRectangularView(
        snapshot: ThudoWidgetSnapshot?,
        config: ThudoWidgetConfig,
        authState: ThudoAuthState
    ) -> some View {
        if !authState.isAuthenticated {
            VStack(alignment: .leading, spacing: 2) {
                Label("今日课表", systemImage: "calendar")
                    .font(.caption.weight(.semibold))
                Text(authState.promptTitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if !(snapshot?.schedule?.hasSyncedData ?? false) {
            VStack(alignment: .leading, spacing: 2) {
                Label("今日课表", systemImage: "calendar")
                    .font(.caption.weight(.semibold))
                Text("正在同步课表数据")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if let spotlight = snapshot?.schedule?.spotlightEvent(
            at: entry.date,
            allowTomorrowFallback: config.showTomorrowPreview
        ) {
            let e = spotlight.event
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: spotlight.isOngoing ? "record.circle" : "calendar")
                        .font(.caption2)
                    Text(spotlight.isOngoing ? "进行中" : (spotlight.isToday ? "下一节" : "明日首节"))
                        .font(.caption2.weight(.semibold))
                    Spacer(minLength: 2)
                    Text(
                        ThudoDateFmt.countdown(
                            to: spotlight.isOngoing ? e.endDate : e.startDate,
                            from: entry.date,
                            prefix: spotlight.isOngoing ? "剩" : "",
                            suffix: spotlight.isOngoing ? "" : "后",
                            imminentLabel: spotlight.isOngoing ? "即将下课" : "即将开始"
                        )
                    )
                    .font(.caption2.weight(.semibold))
                    .thudoMonospacedDigit()
                    .lineLimit(1)
                }
                Text(e.title)
                    .font(.headline)
                    .lineLimit(1)
                let meta = [
                    e.formattedTimeRange,
                    config.showCourseLocation ? e.cleanLocation : nil
                ].compactMap { $0 }.joined(separator: " · ")
                Text(meta)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .thudoMonospacedDigit()
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Label("今日课表", systemImage: "calendar")
                    .font(.caption.weight(.semibold))
                Text("今日课程已全部结束")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @available(iOS 16.0, *)
    @ViewBuilder
    private func accessoryCircularView(
        snapshot: ThudoWidgetSnapshot?,
        config: ThudoWidgetConfig,
        authState: ThudoAuthState
    ) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            if !authState.isAuthenticated {
                VStack(spacing: 2) {
                    Image(systemName: "calendar")
                        .font(.caption)
                    Text("未登录")
                        .font(.system(size: 10, weight: .semibold))
                }
            } else if let spotlight = snapshot?.schedule?.spotlightEvent(
                at: entry.date,
                allowTomorrowFallback: config.showTomorrowPreview
            ) {
                let e = spotlight.event
                VStack(spacing: 1) {
                    Text(spotlight.isOngoing ? "上课" : (spotlight.isToday ? "下节" : "明日"))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(e.startLabel ?? ThudoDateFmt.hhmm(e.startDate))
                        .font(.system(size: 13, weight: .bold))
                        .thudoMonospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(e.title)
                        .font(.system(size: 9, weight: .medium))
                        .lineLimit(1)
                        .padding(.horizontal, 4)
                }
            } else {
                VStack(spacing: 2) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 14))
                    Text("无课")
                        .font(.system(size: 10, weight: .semibold))
                }
            }
        }
    }
    #endif

    @ViewBuilder
    private func ongoingElapsedBar(event: ScheduleEvent, tint: Color, theme: ThudoTheme) -> some View {
        let total = max(1, event.endDate.timeIntervalSince(event.startDate))
        let elapsed = max(0, min(total, entry.date.timeIntervalSince(event.startDate)))
        let fraction = elapsed / total

        if #available(iOS 16.0, macOS 13.0, *), event.endDate > event.startDate {
            ProgressView(timerInterval: event.startDate...event.endDate, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.linear)
            .tint(tint)
            .frame(height: 4)
        } else {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(theme.divider)
                    Capsule()
                        .fill(tint)
                        .frame(width: max(4, geo.size.width * CGFloat(fraction)))
                }
            }
            .frame(height: 4)
        }
    }

    // MARK: System Small & Medium Views

    @ViewBuilder
    private func smallBody(
        snapshot: ThudoWidgetSnapshot,
        schedule: ScheduleSection,
        isStale: Bool,
        syncTs: String?,
        theme: ThudoTheme
    ) -> some View {
        let config = snapshot.config

        VStack(alignment: .leading, spacing: theme.stackSpacing) {
            ThudoHeaderBar(
                icon: "calendar",
                title: "课表",
                badgeText: snapshot.compactWeekBadgeText(at: entry.date),
                theme: theme,
                refreshTarget: "schedule",
                widgetKind: ThudoWidgetConfig.Kind.schedule,
                isStale: isStale,
                syncTimestamp: nil
            )

            if let spotlight = schedule.spotlightEvent(
                at: entry.date,
                allowTomorrowFallback: config.showTomorrowPreview
            ) {
                let event = spotlight.event
                let accent = theme.isPurpleGradient ? theme.accent : (Color(hexString: event.accentHex) ?? theme.accent)

                HStack(spacing: 5) {
                    ThudoStatusPill(
                        text: spotlight.isOngoing ? "进行中" : (spotlight.isToday ? "下一节" : "明日首节"),
                        foreground: spotlight.isOngoing ? theme.success : theme.accent,
                        background: spotlight.isOngoing ? theme.successSoft : theme.accentSoft
                    )
                    Spacer(minLength: 2)
                    ThudoLiveCountdownText(
                        targetDate: spotlight.isOngoing ? event.endDate : event.startDate,
                        now: entry.date,
                        prefix: spotlight.isOngoing ? "剩" : "",
                        suffix: spotlight.isOngoing ? "" : "后",
                        imminentLabel: spotlight.isOngoing ? "即将下课" : "即将开始",
                        color: spotlight.isOngoing ? theme.success : theme.secondaryText,
                        fontSize: 10.5
                    )
                }

                HStack(alignment: .top, spacing: 7) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(accent)
                        .frame(width: 3)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(event.title)
                            .font(.system(size: theme.isCompact ? 13 : 14, weight: .semibold))
                            .foregroundColor(theme.primaryText)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 2)

                        Label(event.formattedTimeRange, systemImage: "clock")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(theme.secondaryText)
                            .lineLimit(1)
                            .thudoMonospacedDigit()

                        if config.showCourseLocation, let loc = event.cleanLocation {
                            Label(loc, systemImage: "mappin.and.ellipse")
                                .font(.system(size: 11))
                                .foregroundColor(theme.mutedText)
                                .lineLimit(1)
                        } else if config.showSyncTimestamp, let ts = syncTs {
                            Text("更新 \(ts)")
                                .font(.system(size: 9.5))
                                .foregroundColor(theme.mutedText)
                                .thudoMonospacedDigit()
                        }
                        if spotlight.isOngoing {
                            ongoingElapsedBar(event: event, tint: theme.success, theme: theme)
                                .padding(.top, 2)
                        }
                    }
                }
                .frame(maxHeight: .infinity, alignment: .topLeading)
            } else {
                let hadToday = !schedule.events(onDay: entry.date).isEmpty
                ThudoEmptyStateView(
                    icon: "checkmark.seal",
                    title: hadToday ? "今日课程已结束" : "今日暂无排课",
                    subtitle: config.showTomorrowPreview ? "明日暂无排课，好好休息" : "好好休息，准备明天的安排",
                    theme: theme
                )
            }
        }
    }

    @ViewBuilder
    private func mediumBody(
        snapshot: ThudoWidgetSnapshot,
        schedule: ScheduleSection,
        isStale: Bool,
        syncTs: String?,
        theme: ThudoTheme
    ) -> some View {
        let config = snapshot.config
        let spotlight = schedule.spotlightEvent(
            at: entry.date,
            allowTomorrowFallback: config.showTomorrowPreview
        )
        let remainingToday = schedule.remainingTodayEvents(at: entry.date, excludingId: spotlight?.event.id)
        let tomorrowList = config.showTomorrowPreview
            ? schedule.tomorrowEvents(from: entry.date).filter { $0.id != spotlight?.event.id }
            : []
        let rightList = remainingToday.isEmpty ? tomorrowList : remainingToday
        let rightHeading = remainingToday.isEmpty
            ? (tomorrowList.isEmpty ? "后续安排" : "明日预览 (\(tomorrowList.count))")
            : "今日后续 (\(remainingToday.count))"

        VStack(alignment: .leading, spacing: theme.stackSpacing) {
            ThudoHeaderBar(
                icon: "calendar",
                title: "今日课表",
                badgeText: snapshot.weekBadgeText(at: entry.date),
                theme: theme,
                refreshTarget: "schedule",
                widgetKind: ThudoWidgetConfig.Kind.schedule,
                isStale: isStale,
                syncTimestamp: syncTs
            )

            if let spotlight = spotlight {
                let event = spotlight.event
                let accent = theme.isPurpleGradient ? theme.accent : (Color(hexString: event.accentHex) ?? theme.accent)

                HStack(alignment: .top, spacing: 11) {
                    // Left: Spotlight card
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 5) {
                            ThudoStatusPill(
                                text: spotlight.isOngoing ? "进行中" : (spotlight.isToday ? "下一节" : "明日首节"),
                                foreground: spotlight.isOngoing ? theme.success : theme.accent,
                                background: spotlight.isOngoing ? theme.successSoft : theme.accentSoft
                            )
                            Spacer(minLength: 2)
                            ThudoLiveCountdownText(
                                targetDate: spotlight.isOngoing ? event.endDate : event.startDate,
                                now: entry.date,
                                prefix: spotlight.isOngoing ? "剩" : "",
                                suffix: spotlight.isOngoing ? "" : "后",
                                imminentLabel: spotlight.isOngoing ? "即将下课" : "即将开始",
                                color: spotlight.isOngoing ? theme.success : theme.accent,
                                fontSize: 10.5
                            )
                        }

                        HStack(alignment: .top, spacing: 7) {
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(accent)
                                .frame(width: 3)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(event.title)
                                    .font(.system(size: theme.isCompact ? 13 : 14, weight: .semibold))
                                    .foregroundColor(theme.primaryText)
                                    .lineLimit(2)

                                Text(event.formattedTimeRange)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(theme.secondaryText)
                                    .lineLimit(1)
                                    .thudoMonospacedDigit()

                                if config.showCourseLocation, let loc = event.cleanLocation {
                                    Text(loc)
                                        .font(.system(size: 11))
                                        .foregroundColor(theme.mutedText)
                                        .lineLimit(1)
                                }
                            }
                        }

                        if spotlight.isOngoing {
                            Spacer(minLength: 2)
                            ongoingElapsedBar(event: event, tint: theme.success, theme: theme)
                        }
                    }
                    .padding(theme.innerCardPadding)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(theme.surfaceBackground(cornerRadius: 12))

                    // Right: Upcoming today or tomorrow preview list with subtle vertical timeline
                    VStack(alignment: .leading, spacing: theme.isCompact ? 4.5 : 6) {
                        Text(rightHeading)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(theme.mutedText)

                        if rightList.isEmpty {
                            Spacer(minLength: 4)
                            Text("本节之后暂无更多课程")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(theme.secondaryText)
                                .lineLimit(2)
                            Spacer(minLength: 4)
                        } else {
                            let displayed = Array(rightList.prefix(3))
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(displayed.enumerated()), id: \.element.id) { idx, item in
                                    let dotColor = theme.isPurpleGradient ? theme.accent : (Color(hexString: item.accentHex) ?? theme.accent)
                                    let isLast = idx == displayed.count - 1
                                    HStack(alignment: .top, spacing: 7) {
                                        VStack(spacing: 0) {
                                            Circle()
                                                .fill(dotColor)
                                                .frame(width: 6.5, height: 6.5)
                                                .padding(.top, 4)
                                            if !isLast {
                                                Rectangle()
                                                    .fill(theme.divider)
                                                    .frame(width: 1.5)
                                                    .frame(maxHeight: .infinity)
                                                    .padding(.vertical, 2)
                                            }
                                        }
                                        .frame(width: 8)

                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(item.title)
                                                .font(.system(size: 11.5, weight: .medium))
                                                .foregroundColor(theme.primaryText)
                                                .lineLimit(1)
                                            HStack(spacing: 4) {
                                                Text(item.startLabel ?? ThudoDateFmt.hhmm(item.startDate))
                                                    .thudoMonospacedDigit()
                                                if config.showCourseLocation, let loc = item.cleanLocation {
                                                    Text("· \(loc)")
                                                }
                                            }
                                            .font(.system(size: 10))
                                            .foregroundColor(theme.mutedText)
                                            .lineLimit(1)
                                        }
                                        .padding(.bottom, isLast ? 0 : (theme.isCompact ? 5 : 6.5))
                                    }
                                }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            } else {
                let hadToday = !schedule.events(onDay: entry.date).isEmpty
                ThudoEmptyStateView(
                    icon: "checkmark.seal",
                    title: hadToday ? "今日课程已全部结束" : "今日暂无课程安排",
                    subtitle: "打开 THUdo 查看明日或本周完整课表",
                    theme: theme
                )
            }
        }
    }
}

// MARK: - Schedule Widget Configuration

struct ThudoScheduleWidget: Widget {
    let kind: String = ThudoWidgetConfig.Kind.schedule

    private var supportedWidgetFamilies: [WidgetFamily] {
        #if os(iOS)
        if #available(iOS 16.0, *) {
            return [.systemSmall, .systemMedium, .accessoryInline, .accessoryRectangular, .accessoryCircular]
        }
        return [.systemSmall, .systemMedium]
        #else
        return [.systemSmall, .systemMedium]
        #endif
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ThudoScheduleProvider()) { entry in
            ThudoScheduleEntryView(entry: entry)
        }
        .configurationDisplayName("今日课表")
        .description("实时追踪当前课程、下一节课与今日/明日日程，支持锁屏小组件。")
        .supportedFamilies(supportedWidgetFamilies)
        .thudoContentMarginsDisabled()
    }
}
