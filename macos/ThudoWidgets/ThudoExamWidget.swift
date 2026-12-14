import SwiftUI
import WidgetKit

// MARK: - Exam Countdown Timeline Provider

struct ThudoExamProvider: TimelineProvider {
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
        let timeline = ThudoTimelineBuilder.buildTimeline(for: .exams, snapshot: snapshot, now: now)
        completion(timeline)
    }
}

// MARK: - Exam Countdown Widget Views

struct ThudoExamEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ThudoWidgetEntry

    var body: some View {
        let snapshot = entry.snapshot
        let config = snapshot?.config ?? .default
        let authState = snapshot?.authState ?? .signedOut
        let destination = authState.isAuthenticated ? ThudoWidgetConfig.examsURL : ThudoWidgetConfig.authURL

        #if os(iOS)
        if #available(iOS 16.0, *) {
            switch family {
            case .accessoryCircular:
                accessoryCircularView(snapshot: snapshot, authState: authState)
                    .thudoClearAccessoryBackground()
                    .widgetURL(destination)
            case .accessoryRectangular:
                accessoryRectangularView(snapshot: snapshot, config: config, authState: authState)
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
                let exams = schedule.upcomingExams(at: entry.date)
                let isStale = schedule.isStale(at: entry.date, fallbackGeneratedAtMs: snapshot.generatedAtMs)
                let syncTs = ThudoFreshness.syncTimestampLabel(
                    fetchedAtMs: schedule.fetchedAtMs,
                    fallbackGeneratedAtMs: snapshot.generatedAtMs
                )
                switch family {
                case .systemMedium:
                    mediumBody(exams: exams, config: config, isStale: isStale, syncTs: syncTs, theme: theme)
                default:
                    smallBody(exams: exams, config: config, isStale: isStale, syncTs: syncTs, theme: theme)
                }
            } else {
                VStack(alignment: .leading, spacing: theme.stackSpacing) {
                    ThudoHeaderBar(
                        icon: "pencil.and.ruler.fill",
                        title: "考试倒计时",
                        badgeText: nil,
                        theme: theme,
                        refreshTarget: "exam",
                        widgetKind: ThudoWidgetConfig.Kind.exam,
                        isStale: false
                    )
                    ThudoEmptyStateView(
                        icon: "arrow.triangle.2.circlepath",
                        title: "正在同步考程",
                        subtitle: "请稍候或打开 THUdo 刷新考试日程",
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
    private func accessoryCircularView(snapshot: ThudoWidgetSnapshot?, authState: ThudoAuthState) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            if !authState.isAuthenticated {
                Image(systemName: "pencil.and.ruler.fill")
                    .font(.headline)
            } else if let next = snapshot?.schedule?.upcomingExams(at: entry.date).first {
                let days = max(0, next.daysUntilStart(from: entry.date))
                VStack(spacing: 0.5) {
                    Text("考试")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    if next.isOngoing(at: entry.date) {
                        Text("进行")
                            .font(.system(size: 14, weight: .bold))
                    } else if days == 0 {
                        Text("今天")
                            .font(.system(size: 14, weight: .bold))
                    } else {
                        Text("\(days)天")
                            .font(.system(size: 15, weight: .bold))
                            .thudoMonospacedDigit()
                            .minimumScaleFactor(0.75)
                    }
                    Text(ThudoDateFmt.md(next.startDate))
                        .font(.system(size: 8.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .thudoMonospacedDigit()
                }
            } else {
                VStack(spacing: 2) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 13))
                    Text("无考试")
                        .font(.system(size: 9, weight: .semibold))
                }
            }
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
                Label("考试倒计时", systemImage: "pencil.and.ruler.fill")
                    .font(.caption.weight(.semibold))
                Text(authState.promptTitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if let next = snapshot?.schedule?.upcomingExams(at: entry.date).first {
            let days = max(0, next.daysUntilStart(from: entry.date))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: "pencil.and.ruler.fill")
                        .font(.caption2)
                    Text(next.isOngoing(at: entry.date) ? "考试进行中" : (days == 0 ? "今日考试" : "还有 \(days) 天"))
                        .font(.caption2.weight(.semibold))
                    Spacer(minLength: 2)
                    Text(ThudoDateFmt.md(next.startDate))
                        .font(.caption2)
                        .thudoMonospacedDigit()
                }
                Text(next.title)
                    .font(.headline)
                    .lineLimit(1)
                let meta = [
                    next.formattedTimeRange,
                    config.showCourseLocation ? next.cleanLocation : nil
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
                Label("考试倒计时", systemImage: "pencil.and.ruler.fill")
                    .font(.caption.weight(.semibold))
                Text("近期无待考科目")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    #endif

    // MARK: System Small & Medium Views

    private func examTint(days: Int, isOngoing: Bool, theme: ThudoTheme) -> (fg: Color, bg: Color) {
        if isOngoing || days <= 1 {
            return (theme.danger, theme.dangerSoft)
        }
        if days <= 5 {
            return (theme.warning, theme.warningSoft)
        }
        return (theme.accent, theme.accentSoft)
    }

    @ViewBuilder
    private func smallBody(
        exams: [ScheduleEvent],
        config: ThudoWidgetConfig,
        isStale: Bool,
        syncTs: String?,
        theme: ThudoTheme
    ) -> some View {
        VStack(alignment: .leading, spacing: theme.stackSpacing) {
            ThudoHeaderBar(
                icon: "pencil.and.ruler.fill",
                title: "考试",
                badgeText: exams.isEmpty ? nil : "\(exams.count)场",
                theme: theme,
                refreshTarget: "exam",
                widgetKind: ThudoWidgetConfig.Kind.exam,
                isStale: isStale
            )

            if let next = exams.first {
                let days = max(0, next.daysUntilStart(from: entry.date))
                let ongoing = next.isOngoing(at: entry.date)
                let tint = examTint(days: days, isOngoing: ongoing, theme: theme)

                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    if ongoing {
                        Text("进行中")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(tint.fg)
                    } else if days == 0 {
                        ThudoLiveCountdownText(
                            targetDate: next.startDate,
                            now: entry.date,
                            suffix: "后开考",
                            imminentLabel: "即将开考",
                            color: tint.fg,
                            fontSize: 15
                        )
                    } else {
                        Text("\(days)")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundColor(tint.fg)
                            .thudoMonospacedDigit()
                        Text("天后")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(theme.secondaryText)
                    }
                    Spacer(minLength: 2)
                    ThudoStatusPill(
                        text: ThudoDateFmt.md(next.startDate),
                        foreground: tint.fg,
                        background: tint.bg
                    )
                }

                Text(next.title)
                    .font(.system(size: theme.isCompact ? 12.5 : 13.5, weight: .semibold))
                    .foregroundColor(theme.primaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)

                HStack(spacing: 4) {
                    Text(next.formattedTimeRange)
                        .thudoMonospacedDigit()
                    if config.showCourseLocation, let loc = next.cleanLocation {
                        Text("· \(loc)")
                    }
                }
                .font(.system(size: 10.5))
                .foregroundColor(theme.mutedText)
                .lineLimit(1)
            } else {
                ThudoEmptyStateView(
                    icon: "checkmark.seal",
                    title: "近期无待考科目",
                    subtitle: "考期安排同步后将自动倒计时",
                    theme: theme
                )
            }
        }
    }

    private func monthDayParts(for date: Date) -> (month: String, day: String) {
        let cal = ThudoCampusClock.calendar
        let month = cal.component(.month, from: date)
        let day = cal.component(.day, from: date)
        return ("\(month)月", "\(day)")
    }

    @ViewBuilder
    private func mediumBody(
        exams: [ScheduleEvent],
        config: ThudoWidgetConfig,
        isStale: Bool,
        syncTs: String?,
        theme: ThudoTheme
    ) -> some View {
        VStack(alignment: .leading, spacing: theme.stackSpacing) {
            ThudoHeaderBar(
                icon: "pencil.and.ruler.fill",
                title: "考试倒计时",
                badgeText: exams.isEmpty ? nil : "待考 \(exams.count) 场",
                theme: theme,
                refreshTarget: "exam",
                widgetKind: ThudoWidgetConfig.Kind.exam,
                isStale: isStale,
                syncTimestamp: syncTs
            )

            if let first = exams.first {
                let days = max(0, first.daysUntilStart(from: entry.date))
                let ongoing = first.isOngoing(at: entry.date)
                let tint = examTint(days: days, isOngoing: ongoing, theme: theme)
                let rest = Array(exams.dropFirst().prefix(3))
                let parts = monthDayParts(for: first.startDate)

                HStack(alignment: .top, spacing: 11) {
                    // Left: Hero nearest exam card with 44x48 Tear-Off Calendar Badge
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 8) {
                            ThudoTearOffCalendarBadge(
                                monthText: parts.month,
                                dayText: parts.day,
                                headerColor: tint.fg,
                                theme: theme
                            )

                            VStack(alignment: .leading, spacing: 3) {
                                ThudoStatusPill(
                                    text: ongoing ? "进行中" : (days == 0 ? "今日开考" : "最近一场"),
                                    foreground: tint.fg,
                                    background: tint.bg
                                )

                                if ongoing {
                                    ThudoLiveCountdownText(
                                        targetDate: first.endDate,
                                        now: entry.date,
                                        prefix: "剩",
                                        imminentLabel: "即将结束",
                                        color: tint.fg,
                                        fontSize: 13
                                    )
                                } else if days == 0 {
                                    ThudoLiveCountdownText(
                                        targetDate: first.startDate,
                                        now: entry.date,
                                        suffix: "后",
                                        imminentLabel: "即将开考",
                                        color: tint.fg,
                                        fontSize: 13
                                    )
                                } else {
                                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                                        Text("\(days)")
                                            .font(.system(size: 22, weight: .bold))
                                            .foregroundColor(tint.fg)
                                            .thudoMonospacedDigit()
                                        Text("天后")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(theme.secondaryText)
                                    }
                                }
                            }
                            Spacer(minLength: 0)
                        }

                        Text(first.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(theme.primaryText)
                            .lineLimit(1)

                        let meta = [
                            first.formattedTimeRange,
                            config.showCourseLocation ? first.cleanLocation : nil
                        ].compactMap { $0 }.joined(separator: " · ")
                        Text(meta)
                            .font(.system(size: 10.5))
                            .foregroundColor(theme.mutedText)
                            .thudoMonospacedDigit()
                            .lineLimit(1)
                    }
                    .padding(theme.innerCardPadding)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(theme.surfaceBackground(cornerRadius: 12))

                    // Right: Subsequent exams list
                    VStack(alignment: .leading, spacing: theme.isCompact ? 5 : 6.5) {
                        Text(rest.isEmpty ? "后续考程" : "后续考试 (\(rest.count))")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(theme.mutedText)

                        if rest.isEmpty {
                            Spacer(minLength: 4)
                            Text("考完这场就结束啦")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(theme.secondaryText)
                            Spacer(minLength: 4)
                        } else {
                            ForEach(rest) { exam in
                                let d = max(0, exam.daysUntilStart(from: entry.date))
                                let rowTint = examTint(days: d, isOngoing: exam.isOngoing(at: entry.date), theme: theme)
                                HStack(spacing: 6) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(exam.title)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundColor(theme.primaryText)
                                            .lineLimit(1)
                                        Text("\(ThudoDateFmt.md(exam.startDate)) \(exam.startLabel ?? ThudoDateFmt.hhmm(exam.startDate))")
                                            .font(.system(size: 10))
                                            .foregroundColor(theme.mutedText)
                                            .thudoMonospacedDigit()
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 2)
                                    Text(d == 0 ? "今天" : "\(d)天")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(rowTint.fg)
                                        .padding(.horizontal, 5.5)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(rowTint.bg))
                                        .thudoMonospacedDigit()
                                }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            } else {
                ThudoEmptyStateView(
                    icon: "checkmark.seal",
                    title: "近期暂无待考科目",
                    subtitle: "打开 THUdo 同步最新考试日程安排",
                    theme: theme
                )
            }
        }
    }
}

// MARK: - Exam Widget Configuration

struct ThudoExamWidget: Widget {
    let kind: String = ThudoWidgetConfig.Kind.exam

    private var supportedWidgetFamilies: [WidgetFamily] {
        #if os(iOS)
        if #available(iOS 16.0, *) {
            return [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular]
        }
        return [.systemSmall, .systemMedium]
        #else
        return [.systemSmall, .systemMedium]
        #endif
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ThudoExamProvider()) { entry in
            ThudoExamEntryView(entry: entry)
        }
        .configurationDisplayName("考试倒计时")
        .description("高亮展示最近考试倒计时、考场与后续考程，支持锁屏小组件。")
        .supportedFamilies(supportedWidgetFamilies)
        .thudoContentMarginsDisabled()
    }
}
