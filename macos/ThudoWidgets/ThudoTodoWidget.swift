import SwiftUI
import WidgetKit

// MARK: - Todo / DDL Timeline Provider

struct ThudoTodoProvider: TimelineProvider {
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
        let timeline = ThudoTimelineBuilder.buildTimeline(for: .todos, snapshot: snapshot, now: now)
        completion(timeline)
    }
}

// MARK: - Todo / DDL Widget Views

struct ThudoTodoEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ThudoWidgetEntry

    var body: some View {
        let snapshot = entry.snapshot
        let config = snapshot?.config ?? .default
        let authState = snapshot?.authState ?? .signedOut
        let destination = authState.isAuthenticated ? ThudoWidgetConfig.todosURL : ThudoWidgetConfig.authURL

        #if os(iOS)
        if #available(iOS 16.0, *) {
            switch family {
            case .accessoryInline:
                accessoryInlineView(snapshot: snapshot, authState: authState)
                    .thudoClearAccessoryBackground()
                    .widgetURL(destination)
            case .accessoryRectangular:
                accessoryRectangularView(snapshot: snapshot, config: config, authState: authState)
                    .thudoClearAccessoryBackground()
                    .widgetURL(destination)
            case .accessoryCircular:
                accessoryCircularView(snapshot: snapshot, authState: authState)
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
            } else if let todos = snapshot?.todos {
                let isStale = todos.isStale(at: entry.date, fallbackGeneratedAtMs: snapshot?.generatedAtMs)
                let syncTs = ThudoFreshness.syncTimestampLabel(
                    fetchedAtMs: todos.fetchedAtMs,
                    fallbackGeneratedAtMs: snapshot?.generatedAtMs
                )
                switch family {
                case .systemLarge:
                    largeBody(todos: todos, isStale: isStale, syncTs: syncTs, theme: theme)
                case .systemMedium:
                    mediumBody(todos: todos, isStale: isStale, syncTs: syncTs, theme: theme)
                default:
                    smallBody(todos: todos, isStale: isStale, syncTs: syncTs, theme: theme)
                }
            } else {
                VStack(alignment: .leading, spacing: theme.stackSpacing) {
                    ThudoHeaderBar(
                        icon: "checklist",
                        title: "DDL 倒计时",
                        badgeText: nil,
                        theme: theme,
                        refreshTarget: "todos",
                        widgetKind: ThudoWidgetConfig.Kind.todo,
                        isStale: false
                    )
                    ThudoEmptyStateView(
                        icon: "tray",
                        title: "暂无待办缓存",
                        subtitle: "打开 THUdo 同步网络学堂作业",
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
    private func accessoryInlineView(snapshot: ThudoWidgetSnapshot?, authState: ThudoAuthState) -> some View {
        if !authState.isAuthenticated {
            Label("THUdo 未登录", systemImage: "checklist")
        } else if let first = snapshot?.todos?.activeItems.first {
            if let label = first.dueLabel, !label.isEmpty {
                Label("\(first.title) · \(label)", systemImage: "checklist")
            } else {
                Label("DDL: \(first.title)", systemImage: "checklist")
            }
        } else {
            Label("近期无待办 DDL", systemImage: "checkmark.circle")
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
                Label("DDL 倒计时", systemImage: "checklist")
                    .font(.caption.weight(.semibold))
                Text(authState.promptTitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if let todos = snapshot?.todos, let first = todos.activeItems.first {
            let pending = todos.resolvedPendingCount
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: first.urgency(at: entry.date, urgentHours: config.ddlUrgentHours) == .overdue ? "exclamationmark.triangle.fill" : "checklist")
                        .font(.caption2)
                    Text("DDL (\(pending))")
                        .font(.caption2.weight(.semibold))
                    Spacer(minLength: 2)
                    if let due = first.dueDate {
                        Text(due, style: .relative)
                            .font(.caption2.weight(.semibold))
                            .thudoMonospacedDigit()
                            .lineLimit(1)
                    }
                }
                Text(first.title)
                    .font(.headline)
                    .lineLimit(1)
                Text(first.dueLabel ?? first.cleanDescription ?? "即将截止")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Label("DDL 倒计时", systemImage: "checklist")
                    .font(.caption.weight(.semibold))
                Text("所有作业已清零")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @available(iOS 16.0, *)
    @ViewBuilder
    private func accessoryCircularView(snapshot: ThudoWidgetSnapshot?, authState: ThudoAuthState) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            if !authState.isAuthenticated {
                Image(systemName: "checklist")
                    .font(.headline)
            } else {
                let pending = snapshot?.todos?.resolvedPendingCount ?? 0
                VStack(spacing: 1) {
                    Text("DDL")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text("\(pending)")
                        .font(.system(size: 20, weight: .bold))
                        .thudoMonospacedDigit()
                        .lineLimit(1)
                    Text("待办")
                        .font(.system(size: 8.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
    #endif

    // MARK: Helpers

    private func urgencyStyle(for item: TodoItem, theme: ThudoTheme) -> (label: String, fg: Color, bg: Color) {
        let hours = theme.config.ddlUrgentHours
        switch item.urgency(at: entry.date, urgentHours: hours) {
        case .overdue:
            return ("已逾期", theme.danger, theme.dangerSoft)
        case .urgent:
            return ("\(hours)h 内", theme.warning, theme.warningSoft)
        case .upcoming:
            return ("待完成", theme.accent, theme.accentSoft)
        }
    }

    // MARK: System Small / Medium / Large Views

    @ViewBuilder
    private func smallBody(todos: TodoSection, isStale: Bool, syncTs: String?, theme: ThudoTheme) -> some View {
        let active = todos.activeItems
        let pending = todos.resolvedPendingCount

        VStack(alignment: .leading, spacing: theme.stackSpacing) {
            ThudoHeaderBar(
                icon: "checklist",
                title: "DDL",
                badgeText: pending > 0 ? "\(pending)项" : nil,
                theme: theme,
                refreshTarget: "todos",
                widgetKind: ThudoWidgetConfig.Kind.todo,
                isStale: isStale
            )

            if let first = active.first {
                let style = urgencyStyle(for: first, theme: theme)

                ThudoStatusPill(text: style.label, foreground: style.fg, background: style.bg)

                if let due = first.dueDate {
                    let isOverdue = due <= entry.date
                    HStack(spacing: 3) {
                        if isOverdue {
                            Text("超时")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        Text(due, style: .relative)
                            .font(.system(size: theme.isCompact ? 14 : 15, weight: .bold))
                            .thudoMonospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .foregroundColor(style.fg)
                } else if let label = first.dueLabel, !label.isEmpty {
                    Text(label)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(style.fg)
                        .lineLimit(1)
                }

                Text(first.title)
                    .font(.system(size: theme.isCompact ? 12 : 13, weight: .semibold))
                    .foregroundColor(theme.primaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)

                HStack {
                    if let dueLabel = first.dueLabel, !dueLabel.isEmpty {
                        Text(dueLabel)
                            .font(.system(size: 10.5))
                            .foregroundColor(theme.mutedText)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 2)
                    if theme.config.showSyncTimestamp, let ts = syncTs {
                        Text(ts)
                            .font(.system(size: 9.5))
                            .foregroundColor(theme.mutedText)
                            .thudoMonospacedDigit()
                    }
                }
            } else {
                ThudoEmptyStateView(
                    icon: "checkmark.circle",
                    title: "近期无待办 DDL",
                    subtitle: "当前所有作业都已清零",
                    theme: theme
                )
            }
        }
    }

    private func urgencySegments(for items: [TodoItem], theme: ThudoTheme) -> [ThudoSegmentedBar.Segment] {
        let hours = theme.config.ddlUrgentHours
        var overdue = 0
        var urgent = 0
        var upcoming = 0
        for item in items {
            switch item.urgency(at: entry.date, urgentHours: hours) {
            case .overdue: overdue += 1
            case .urgent: urgent += 1
            case .upcoming: upcoming += 1
            }
        }
        return [
            ThudoSegmentedBar.Segment(id: "overdue", weight: Double(overdue), color: theme.danger),
            ThudoSegmentedBar.Segment(id: "urgent", weight: Double(urgent), color: theme.warning),
            ThudoSegmentedBar.Segment(id: "upcoming", weight: Double(upcoming), color: theme.accent)
        ]
    }

    private func focusBurnDownRatio(for item: TodoItem, theme: ThudoTheme) -> Double {
        guard let due = item.dueDate else { return 0.25 }
        let remainingHours = due.timeIntervalSince(entry.date) / 3600.0
        if remainingHours <= 0 { return 1.0 }
        let windowHours = Double(max(theme.config.ddlUrgentHours * 3, 72))
        let ratio = 1.0 - min(1.0, remainingHours / windowHours)
        return max(0.08, min(1.0, ratio))
    }

    @ViewBuilder
    private func mediumBody(todos: TodoSection, isStale: Bool, syncTs: String?, theme: ThudoTheme) -> some View {
        let active = todos.activeItems
        let pending = todos.resolvedPendingCount

        VStack(alignment: .leading, spacing: theme.isCompact ? 5 : 6.5) {
            ThudoHeaderBar(
                icon: "checklist",
                title: "DDL 倒计时",
                badgeText: pending > 0 ? "待完成 \(pending)" : nil,
                theme: theme,
                refreshTarget: "todos",
                widgetKind: ThudoWidgetConfig.Kind.todo,
                isStale: isStale,
                syncTimestamp: syncTs
            )

            if active.isEmpty {
                ThudoEmptyStateView(
                    icon: "checkmark.circle",
                    title: "近期暂无待办 DDL",
                    subtitle: "所有作业已按时完成，保持节奏",
                    theme: theme
                )
            } else {
                ThudoSegmentedBar(
                    segments: urgencySegments(for: active, theme: theme),
                    trackColor: theme.divider,
                    height: 4
                )

                VStack(spacing: theme.isCompact ? 5 : 6.5) {
                    ForEach(Array(active.prefix(3))) { item in
                        todoRow(item: item, theme: theme)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private func largeBody(todos: TodoSection, isStale: Bool, syncTs: String?, theme: ThudoTheme) -> some View {
        let active = todos.activeItems
        let pending = todos.resolvedPendingCount

        VStack(alignment: .leading, spacing: theme.stackSpacing) {
            ThudoHeaderBar(
                icon: "checklist",
                title: "DDL 倒计时",
                badgeText: pending > 0 ? "共 \(pending) 项待办" : nil,
                theme: theme,
                refreshTarget: "todos",
                widgetKind: ThudoWidgetConfig.Kind.todo,
                isStale: isStale,
                syncTimestamp: syncTs
            )

            if let first = active.first {
                let style = urgencyStyle(for: first, theme: theme)
                let burnRatio = focusBurnDownRatio(for: first, theme: theme)

                ThudoSegmentedBar(
                    segments: urgencySegments(for: active, theme: theme),
                    trackColor: theme.divider,
                    height: 4
                )

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        ThudoStatusPill(text: style.label, foreground: style.fg, background: style.bg)
                        Spacer()
                        if let due = first.dueDate {
                            ThudoLiveCountdownText(
                                targetDate: due,
                                suffix: due <= entry.date ? "前截止" : "后截止",
                                color: style.fg,
                                fontSize: 12
                            )
                        }
                    }

                    Text(first.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(theme.primaryText)
                        .lineLimit(2)

                    HStack(spacing: 6) {
                        if let desc = first.cleanDescription {
                            Text(desc)
                                .lineLimit(1)
                        }
                        if let label = first.dueLabel, !label.isEmpty {
                            Text("· \(label)")
                                .lineLimit(1)
                        }
                    }
                    .font(.system(size: 11))
                    .foregroundColor(theme.secondaryText)

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(theme.divider)
                            Capsule()
                                .fill(style.fg)
                                .frame(width: max(6, geo.size.width * CGFloat(burnRatio)))
                        }
                    }
                    .frame(height: 4)
                    .padding(.top, 2)
                }
                .padding(theme.innerCardPadding + 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.surfaceBackground(cornerRadius: 12))

                let rest = Array(active.dropFirst().prefix(5))
                if !rest.isEmpty {
                    VStack(spacing: theme.isCompact ? 6 : 8) {
                        ForEach(rest) { item in
                            todoRow(item: item, theme: theme)
                        }
                    }
                }
                Spacer(minLength: 0)
            } else {
                ThudoEmptyStateView(
                    icon: "checkmark.circle",
                    title: "近期暂无待办 DDL",
                    subtitle: "网络学堂与待办列表均已清空",
                    theme: theme
                )
            }
        }
    }

    @ViewBuilder
    private func todoRow(item: TodoItem, theme: ThudoTheme) -> some View {
        let style = urgencyStyle(for: item, theme: theme)

        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(style.fg)
                .frame(width: 3, height: 26)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(item.title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(theme.primaryText)
                    .lineLimit(1)

                if let desc = item.cleanDescription {
                    Text(desc)
                        .font(.system(size: 10.5))
                        .foregroundColor(theme.mutedText)
                        .lineLimit(1)
                } else if let label = item.dueLabel {
                    Text(label)
                        .font(.system(size: 10.5))
                        .foregroundColor(theme.mutedText)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 6)

            if let due = item.dueDate {
                let remaining = due.timeIntervalSince(entry.date)
                if remaining <= 72 * 3600 {
                    ThudoLiveCountdownText(
                        targetDate: due,
                        suffix: remaining <= 0 ? "前" : "",
                        color: style.fg,
                        fontSize: 11
                    )
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(style.bg))
                } else {
                    Text(item.dueLabel ?? ThudoDateFmt.mdHhmm(due))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(theme.secondaryText)
                        .lineLimit(1)
                }
            } else if let label = item.dueLabel {
                Text(label)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(theme.secondaryText)
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - Todo Widget Configuration

struct ThudoTodoWidget: Widget {
    let kind: String = ThudoWidgetConfig.Kind.todo

    private var supportedWidgetFamilies: [WidgetFamily] {
        #if os(iOS)
        if #available(iOS 16.0, *) {
            return [.systemSmall, .systemMedium, .systemLarge, .accessoryInline, .accessoryRectangular, .accessoryCircular]
        }
        return [.systemSmall, .systemMedium, .systemLarge]
        #else
        return [.systemSmall, .systemMedium, .systemLarge]
        #endif
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ThudoTodoProvider()) { entry in
            ThudoTodoEntryView(entry: entry)
        }
        .configurationDisplayName("DDL 倒计时")
        .description("实时追踪作业截止时间，支持自定义临近阈值高亮与锁屏小组件。")
        .supportedFamilies(supportedWidgetFamilies)
        .thudoContentMarginsDisabled()
    }
}
