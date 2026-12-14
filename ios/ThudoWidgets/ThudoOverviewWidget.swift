import SwiftUI
import WidgetKit

// MARK: - Overview Timeline Provider

struct ThudoOverviewProvider: TimelineProvider {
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
        let timeline = ThudoTimelineBuilder.buildTimeline(for: .overview, snapshot: snapshot, now: now)
        completion(timeline)
    }
}

// MARK: - Overview Widget Views

struct ThudoOverviewEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ThudoWidgetEntry

    var body: some View {
        let snapshot = entry.snapshot
        let config = snapshot?.config ?? .default
        let authState = snapshot?.authState ?? .signedOut
        let destination = authState.isAuthenticated ? ThudoWidgetConfig.overviewURL : ThudoWidgetConfig.authURL

        ThudoWidgetContainer(config: config, isSmall: family == .systemSmall) { theme in
            if !authState.isAuthenticated {
                ThudoAuthPromptView(authState: authState, theme: theme, compact: family == .systemSmall)
            } else if let snapshot = snapshot {
                let anyStale = isAnySectionStale(snapshot: snapshot)
                let syncTs = ThudoFreshness.syncTimestampLabel(
                    fetchedAtMs: snapshot.generatedAtMs,
                    fallbackGeneratedAtMs: snapshot.generatedAtMs
                )
                switch family {
                case .systemLarge:
                    largeBody(snapshot: snapshot, isStale: anyStale, syncTs: syncTs, theme: theme)
                case .systemMedium:
                    mediumBody(snapshot: snapshot, isStale: anyStale, syncTs: syncTs, theme: theme)
                default:
                    smallBody(snapshot: snapshot, isStale: anyStale, theme: theme)
                }
            } else {
                ThudoAuthPromptView(authState: .signedOut, theme: theme, compact: family == .systemSmall)
            }
        }
        .widgetURL(destination)
    }

    private func isAnySectionStale(snapshot: ThudoWidgetSnapshot) -> Bool {
        let s = snapshot.schedule?.isStale(at: entry.date, fallbackGeneratedAtMs: snapshot.generatedAtMs) ?? false
        let t = snapshot.todos?.isStale(at: entry.date, fallbackGeneratedAtMs: snapshot.generatedAtMs) ?? false
        return s || t
    }

    private func todoColor(for item: TodoItem, theme: ThudoTheme) -> Color {
        switch item.urgency(at: entry.date, urgentHours: theme.config.ddlUrgentHours) {
        case .overdue: return theme.danger
        case .urgent: return theme.warning
        case .upcoming: return theme.accent
        }
    }

    private func todoSoftColor(for item: TodoItem, theme: ThudoTheme) -> Color {
        switch item.urgency(at: entry.date, urgentHours: theme.config.ddlUrgentHours) {
        case .overdue: return theme.dangerSoft
        case .urgent: return theme.warningSoft
        case .upcoming: return theme.accentSoft
        }
    }

    @ViewBuilder
    private func smallBody(snapshot: ThudoWidgetSnapshot, isStale: Bool, theme: ThudoTheme) -> some View {
        let config = snapshot.config
        let scheduleSynced = snapshot.schedule?.hasSyncedData ?? false
        let todosSynced = snapshot.todos?.hasSyncedData ?? false
        let spotlight = scheduleSynced
            ? snapshot.schedule?.spotlightEvent(at: entry.date, allowTomorrowFallback: config.showTomorrowPreview)
            : nil
        let topTodo = todosSynced ? snapshot.todos?.upcomingItems(at: entry.date).first : nil
        let overdueCount = todosSynced ? (snapshot.todos?.overdueItems(at: entry.date).count ?? 0) : 0

        VStack(alignment: .leading, spacing: theme.isCompact ? 5.5 : 7) {
            ThudoHeaderBar(
                icon: "sparkles",
                title: "今日校园",
                badgeText: snapshot.compactWeekBadgeText(at: entry.date),
                theme: theme,
                refreshTarget: "all",
                widgetKind: ThudoWidgetConfig.Kind.overview,
                isStale: isStale
            )

            // Top: Next / ongoing class
            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(spotlight?.isOngoing == true ? theme.success : theme.accent)
                        .frame(width: 5, height: 5)
                    Text(spotlight?.isOngoing == true ? "正在上课" : (spotlight?.isToday == false ? "明日首节" : "下一节课"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(theme.mutedText)
                    Spacer(minLength: 2)
                    if let sp = spotlight {
                        ThudoLiveCountdownText(
                            targetDate: sp.isOngoing ? sp.event.endDate : sp.event.startDate,
                            now: entry.date,
                            prefix: sp.isOngoing ? "剩" : "",
                            suffix: sp.isOngoing ? "" : "后",
                            imminentLabel: sp.isOngoing ? "即将下课" : "即将开始",
                            color: sp.isOngoing ? theme.success : theme.accent,
                            fontSize: 10
                        )
                    }
                }

                if let event = spotlight?.event {
                    Text(event.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(theme.primaryText)
                        .lineLimit(1)
                    let meta = [
                        event.startLabel ?? ThudoDateFmt.hhmm(event.startDate),
                        config.showCourseLocation ? event.cleanLocation : nil
                    ].compactMap { $0 }.joined(separator: " · ")
                    Text(meta)
                        .font(.system(size: 10))
                        .foregroundColor(theme.secondaryText)
                        .thudoMonospacedDigit()
                        .lineLimit(1)
                } else {
                    let emptyScheduleTitle = !scheduleSynced
                        ? "正在同步课表..."
                        : ((snapshot.schedule?.events(onDay: entry.date).isEmpty ?? true) ? "今日暂无排课" : "今日课程已结束")
                    Text(emptyScheduleTitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(theme.secondaryText)
                        .lineLimit(1)
                }
            }

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            // Bottom: Nearest DDL
            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 4) {
                    Image(systemName: "checklist")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(topTodo.map { todoColor(for: $0, theme: theme) } ?? theme.mutedText)
                    Text("最近 DDL")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(theme.mutedText)
                    Spacer(minLength: 2)
                    if let due = topTodo?.dueDate, let todo = topTodo {
                        ThudoLiveCountdownText(
                            targetDate: due,
                            now: entry.date,
                            prefix: "剩",
                            imminentLabel: "<1m",
                            color: todoColor(for: todo, theme: theme),
                            fontSize: 10
                        )
                    }
                }

                if let todo = topTodo {
                    Text(todo.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(theme.primaryText)
                        .lineLimit(1)
                } else {
                    Text(todosSynced ? (overdueCount > 0 ? "暂无未过期待办" : "暂无待办 DDL") : "正在同步 DDL...")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(theme.secondaryText)
                        .lineLimit(1)
                }
            }
        }
    }

    @ViewBuilder
    private func headerMicroKpiBadge(snapshot: ThudoWidgetSnapshot, theme: ThudoTheme) -> some View {
        let termInfo = snapshot.termProgress(at: entry.date)
        let pending = snapshot.todos?.resolvedUpcomingCount(at: entry.date) ?? 0
        let hasAlert = (snapshot.campusStatus?.isElectricityAlert(threshold: snapshot.config.electricityLowThreshold) ?? false)
            || (snapshot.campusStatus?.isCampusCardAlert(threshold: snapshot.config.campusCardLowThreshold) ?? false)

        if let info = termInfo, info.totalWeeks > 0 {
            HStack(spacing: 4) {
                ThudoProgressRing(
                    progress: info.progress,
                    lineWidth: 2.2,
                    tint: theme.accent,
                    trackColor: theme.divider
                )
                .frame(width: 12, height: 12)
                Circle()
                    .fill(hasAlert ? theme.danger : (pending > 0 ? theme.warning : theme.success))
                    .frame(width: 5, height: 5)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(theme.subtleSurface))
        }
    }

    @ViewBuilder
    private func mediumBody(snapshot: ThudoWidgetSnapshot, isStale: Bool, syncTs: String?, theme: ThudoTheme) -> some View {
        let config = snapshot.config
        let scheduleSynced = snapshot.schedule?.hasSyncedData ?? false
        let todosSynced = snapshot.todos?.hasSyncedData ?? false
        let spotlight = scheduleSynced
            ? snapshot.schedule?.spotlightEvent(at: entry.date, allowTomorrowFallback: config.showTomorrowPreview)
            : nil
        let topTodo = todosSynced ? snapshot.todos?.upcomingItems(at: entry.date).first : nil
        let overdueCount = todosSynced ? (snapshot.todos?.overdueItems(at: entry.date).count ?? 0) : 0
        let pending = todosSynced ? (snapshot.todos?.resolvedUpcomingCount(at: entry.date) ?? 0) : 0

        VStack(alignment: .leading, spacing: theme.stackSpacing) {
            HStack(spacing: 6) {
                ThudoHeaderBar(
                    icon: "sparkles",
                    title: "今日校园",
                    badgeText: snapshot.weekBadgeText(at: entry.date),
                    theme: theme,
                    refreshTarget: "all",
                    widgetKind: ThudoWidgetConfig.Kind.overview,
                    isStale: isStale,
                    syncTimestamp: syncTs
                )
                headerMicroKpiBadge(snapshot: snapshot, theme: theme)
            }

            HStack(spacing: 10) {
                // Left card: Schedule
                Link(destination: ThudoWidgetConfig.scheduleURL) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 4) {
                            ThudoStatusPill(
                                text: spotlight?.isOngoing == true ? "进行中" : (spotlight?.isToday == false ? "明日首节" : "下一节"),
                                foreground: spotlight?.isOngoing == true ? theme.success : theme.accent,
                                background: spotlight?.isOngoing == true ? theme.successSoft : theme.accentSoft
                            )
                            Spacer(minLength: 2)
                            if let sp = spotlight {
                                ThudoLiveCountdownText(
                                    targetDate: sp.isOngoing ? sp.event.endDate : sp.event.startDate,
                                    now: entry.date,
                                    prefix: sp.isOngoing ? "剩" : "",
                                    suffix: sp.isOngoing ? "" : "后",
                                    imminentLabel: sp.isOngoing ? "即将下课" : "即将开始",
                                    color: sp.isOngoing ? theme.success : theme.accent,
                                    fontSize: 10
                                )
                            }
                        }

                        if let event = spotlight?.event {
                            Text(event.title)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundColor(theme.primaryText)
                                .lineLimit(2)

                            Spacer(minLength: 0)

                            Text(event.formattedTimeRange)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(theme.secondaryText)
                                .thudoMonospacedDigit()
                                .lineLimit(1)

                            if config.showCourseLocation, let loc = event.cleanLocation {
                                Text(loc)
                                    .font(.system(size: 10.5))
                                    .foregroundColor(theme.mutedText)
                                    .lineLimit(1)
                            }
                        } else {
                            let emptyScheduleTitle = !scheduleSynced
                                ? "正在同步课表..."
                                : ((snapshot.schedule?.events(onDay: entry.date).isEmpty ?? true) ? "今日暂无排课" : "今日课程已结束")
                            Spacer(minLength: 2)
                            Text(emptyScheduleTitle)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(theme.secondaryText)
                            Spacer(minLength: 2)
                        }
                    }
                    .padding(theme.innerCardPadding)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(theme.surfaceBackground(cornerRadius: 12))
                }

                // Right card: Nearest DDL
                Link(destination: ThudoWidgetConfig.todosURL) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 4) {
                            let fg = topTodo.map { todoColor(for: $0, theme: theme) } ?? theme.accent
                            let bg = topTodo.map { todoSoftColor(for: $0, theme: theme) } ?? theme.accentSoft

                            ThudoStatusPill(
                                text: pending > 0 ? "DDL · \(pending)" : "DDL",
                                foreground: fg,
                                background: bg
                            )
                            Spacer(minLength: 2)
                            if let due = topTodo?.dueDate {
                                ThudoLiveCountdownText(
                                    targetDate: due,
                                    now: entry.date,
                                    prefix: "剩",
                                    imminentLabel: "<1m",
                                    color: fg,
                                    fontSize: 10
                                )
                            }
                        }

                        if let todo = topTodo {
                            Text(todo.title)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundColor(theme.primaryText)
                                .lineLimit(2)

                            Spacer(minLength: 0)

                            if let desc = todo.cleanDescription {
                                Text(desc)
                                    .font(.system(size: 10.5))
                                    .foregroundColor(theme.secondaryText)
                                    .lineLimit(1)
                            }
                            if let label = todo.dueLabel {
                                Text(label)
                                    .font(.system(size: 10.5))
                                    .foregroundColor(theme.mutedText)
                                    .lineLimit(1)
                            }
                        } else {
                            Spacer(minLength: 2)
                            Text(todosSynced ? (overdueCount > 0 ? "暂无未过期待办" : "近期无待办 DDL") : "正在同步 DDL...")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(theme.secondaryText)
                            Spacer(minLength: 2)
                        }
                    }
                    .padding(theme.innerCardPadding)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(theme.surfaceBackground(cornerRadius: 12))
                }
            }
        }
    }

    @ViewBuilder
    private func largeBody(snapshot: ThudoWidgetSnapshot, isStale: Bool, syncTs: String?, theme: ThudoTheme) -> some View {
        let config = snapshot.config
        let scheduleSynced = snapshot.schedule?.hasSyncedData ?? false
        let todosSynced = snapshot.todos?.hasSyncedData ?? false
        let spotlight = scheduleSynced
            ? snapshot.schedule?.spotlightEvent(at: entry.date, allowTomorrowFallback: config.showTomorrowPreview)
            : nil
        let nextClasses = scheduleSynced
            ? (snapshot.schedule?.remainingTodayEvents(at: entry.date, excludingId: spotlight?.event.id) ?? [])
            : []
        let activeTodos = todosSynced ? (snapshot.todos?.upcomingItems(at: entry.date) ?? []) : []
        let overdueCount = todosSynced ? (snapshot.todos?.overdueItems(at: entry.date).count ?? 0) : 0
        let pendingTodos = todosSynced ? (snapshot.todos?.resolvedUpcomingCount(at: entry.date) ?? 0) : 0
        let status = snapshot.campusStatus

        VStack(alignment: .leading, spacing: theme.stackSpacing) {
            HStack(spacing: 6) {
                ThudoHeaderBar(
                    icon: "sparkles",
                    title: "今日校园",
                    badgeText: snapshot.weekBadgeText(at: entry.date) ?? snapshot.semesterLabel,
                    theme: theme,
                    refreshTarget: "all",
                    widgetKind: ThudoWidgetConfig.Kind.overview,
                    isStale: isStale,
                    syncTimestamp: syncTs
                )
                headerMicroKpiBadge(snapshot: snapshot, theme: theme)
            }

            // Section 1: Schedule
            Link(destination: ThudoWidgetConfig.scheduleURL) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(spotlight?.isToday == false ? "明日课表预览" : "课表安排")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(theme.mutedText)
                        Spacer()
                        if let sp = spotlight {
                            ThudoLiveCountdownText(
                                targetDate: sp.isOngoing ? sp.event.endDate : sp.event.startDate,
                                now: entry.date,
                                suffix: sp.isOngoing ? "后下课" : "后上课",
                                imminentLabel: sp.isOngoing ? "即将下课" : "即将上课",
                                color: sp.isOngoing ? theme.success : theme.accent,
                                fontSize: 10.5
                            )
                        }
                    }

                    if let event = spotlight?.event {
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(theme.isPurpleGradient ? theme.accent : (Color(hexString: event.accentHex) ?? theme.accent))
                                .frame(width: 3, height: 32)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.title)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundColor(theme.primaryText)
                                    .lineLimit(1)
                                let meta = [
                                    event.formattedTimeRange,
                                    config.showCourseLocation ? event.cleanLocation : nil
                                ].compactMap { $0 }.joined(separator: " · ")
                                Text(meta)
                                    .font(.system(size: 11))
                                    .foregroundColor(theme.secondaryText)
                                    .thudoMonospacedDigit()
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }

                        if let second = nextClasses.first {
                            HStack(spacing: 6) {
                                Text("随后")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(theme.mutedText)
                                Text(second.title)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundColor(theme.secondaryText)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Text(second.startLabel ?? ThudoDateFmt.hhmm(second.startDate))
                                    .font(.system(size: 10.5))
                                    .foregroundColor(theme.mutedText)
                                    .thudoMonospacedDigit()
                            }
                            .padding(.top, 2)
                        }
                    } else {
                        let emptyScheduleTitle = !scheduleSynced
                            ? "正在同步课表..."
                            : ((snapshot.schedule?.events(onDay: entry.date).isEmpty ?? true) ? "今日暂无课程安排" : "今日课程已全部结束")
                        Text(emptyScheduleTitle)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(theme.secondaryText)
                    }
                }
                .padding(theme.innerCardPadding + 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.surfaceBackground(cornerRadius: 12))
            }

            // Section 2: DDLs
            Link(destination: ThudoWidgetConfig.todosURL) {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("近期 DDL")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(theme.mutedText)
                        Spacer()
                        if pendingTodos > 0 {
                            Text("剩余 \(pendingTodos) 项")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(theme.accent)
                        }
                    }

                    if activeTodos.isEmpty {
                        Text(todosSynced ? (overdueCount > 0 ? "暂无未过期待办" : "近期暂无待办作业") : "正在同步待办 DDL...")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(theme.secondaryText)
                    } else {
                        ForEach(Array(activeTodos.prefix(3))) { item in
                            let color = todoColor(for: item, theme: theme)
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(color)
                                    .frame(width: 6, height: 6)
                                Text(item.title)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(theme.primaryText)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                if let due = item.dueDate {
                                    if due.timeIntervalSince(entry.date) <= 72 * 3600 {
                                        ThudoLiveCountdownText(
                                            targetDate: due,
                                            now: entry.date,
                                            prefix: "剩",
                                            imminentLabel: "<1m",
                                            color: color,
                                            fontSize: 10.5
                                        )
                                    } else {
                                        Text(item.dueLabel ?? ThudoDateFmt.mdHhmm(due))
                                            .font(.system(size: 10.5))
                                            .foregroundColor(theme.mutedText)
                                            .thudoMonospacedDigit()
                                            .lineLimit(1)
                                    }
                                } else if let label = item.dueLabel {
                                    Text(label)
                                        .font(.system(size: 10.5))
                                        .foregroundColor(theme.mutedText)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }
                .padding(theme.innerCardPadding + 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.surfaceBackground(cornerRadius: 12))
            }

            Spacer(minLength: 0)

            // Section 3: Compact Campus Status footer strip
            if let status = status, status.hasAnyMetric {
                let lowElec = status.isElectricityAlert(threshold: config.electricityLowThreshold)
                let lowCard = status.isCampusCardAlert(threshold: config.campusCardLowThreshold)
                Link(destination: ThudoWidgetConfig.campusStatusURL) {
                    HStack(spacing: 12) {
                        HStack(spacing: 4) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 10.5))
                                .foregroundColor(lowElec ? theme.danger : theme.warning)
                            Text(status.formattedElectricity(hideSensitive: config.hideSensitiveAmounts))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(lowElec ? theme.danger : theme.primaryText)
                                .thudoMonospacedDigit()
                        }

                        HStack(spacing: 4) {
                            Image(systemName: "creditcard.fill")
                                .font(.system(size: 10.5))
                                .foregroundColor(lowCard ? theme.danger : theme.accent)
                            Text(status.formattedCardBalance(hideSensitive: config.hideSensitiveAmounts))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(lowCard ? theme.danger : theme.primaryText)
                                .thudoMonospacedDigit()
                        }

                        Spacer(minLength: 2)

                        if let booking = status.libraryBooking, booking.isActive(at: entry.date) {
                            HStack(spacing: 3) {
                                Image(systemName: "books.vertical.fill")
                                    .font(.system(size: 10))
                                    .foregroundColor(theme.success)
                                Text(booking.status ?? "已预约")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(theme.success)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(theme.surfaceBackground(cornerRadius: 10))
                }
            }
        }
    }
}

// MARK: - Overview Widget Configuration

struct ThudoOverviewWidget: Widget {
    let kind: String = ThudoWidgetConfig.Kind.overview

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ThudoOverviewProvider()) { entry in
            ThudoOverviewEntryView(entry: entry)
        }
        .configurationDisplayName("今日校园")
        .description("聚合下一节课、最近 DDL 与校园关键状态，一目了然。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .thudoContentMarginsDisabled()
    }
}
