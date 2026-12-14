import SwiftUI
import WidgetKit

// MARK: - Campus Status Timeline Provider

struct ThudoCampusStatusProvider: TimelineProvider {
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
        let timeline = ThudoTimelineBuilder.buildTimeline(for: .campusStatus, snapshot: snapshot, now: now)
        completion(timeline)
    }
}

// MARK: - Campus Status Slot Display Model

private struct CampusSlotMetric: Identifiable {
    let id: String
    let icon: String
    let label: String
    let value: String
    let subtitle: String?
    let alertTag: String?
    let iconColor: Color
    let iconBg: Color
    let valueColor: Color
    let destination: URL
    let levelRatio: Double?
}

// MARK: - Campus Status Widget Views

struct ThudoCampusStatusEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ThudoWidgetEntry

    var body: some View {
        let snapshot = entry.snapshot
        let config = snapshot?.config ?? .default
        let authState = snapshot?.authState ?? .signedOut
        let destination = authState.isAuthenticated ? ThudoWidgetConfig.campusStatusURL : ThudoWidgetConfig.authURL

        ThudoWidgetContainer(config: config, isSmall: family == .systemSmall) { theme in
            if !authState.isAuthenticated {
                ThudoAuthPromptView(authState: authState, theme: theme, compact: family == .systemSmall)
            } else if let snapshot = snapshot,
                      (snapshot.campusStatus?.hasAnyMetric ?? false)
                        || (snapshot.tunet?.hasSyncedData ?? false)
                        || (snapshot.laundry?.hasSyncedData ?? false) {
                let status = snapshot.campusStatus
                let isStale = status?.isStale(at: entry.date, fallbackGeneratedAtMs: snapshot.generatedAtMs) ?? false
                let syncTs = ThudoFreshness.syncTimestampLabel(
                    fetchedAtMs: status?.fetchedAtMs,
                    fallbackGeneratedAtMs: snapshot.generatedAtMs
                )
                switch family {
                case .systemMedium:
                    mediumBody(snapshot: snapshot, isStale: isStale, syncTs: syncTs, theme: theme)
                default:
                    smallBody(snapshot: snapshot, isStale: isStale, syncTs: syncTs, theme: theme)
                }
            } else {
                VStack(alignment: .leading, spacing: theme.stackSpacing) {
                    ThudoHeaderBar(
                        icon: "bolt.fill",
                        title: "校园状态",
                        badgeText: nil,
                        theme: theme,
                        refreshTarget: "campus_status",
                        widgetKind: ThudoWidgetConfig.Kind.campusStatus,
                        isStale: false
                    )
                    ThudoEmptyStateView(
                        icon: "building.columns",
                        title: "暂无校园状态缓存",
                        subtitle: "打开 THUdo 同步电费与一卡通",
                        theme: theme
                    )
                }
            }
        }
        .widgetURL(destination)
    }

    private func buildSlot(_ key: String, snapshot: ThudoWidgetSnapshot, theme: ThudoTheme) -> CampusSlotMetric {
        let config = snapshot.config
        let status = snapshot.campusStatus

        switch key {
        case "electricity":
            let low = status?.isElectricityAlert(threshold: config.electricityLowThreshold) ?? false
            let elecRatio: Double? = status?.resolvedElectricityRemain.map { min(1.0, max(0.0, $0 / max(100.0, config.electricityLowThreshold * 4.0))) }
            return CampusSlotMetric(
                id: key,
                icon: "bolt.fill",
                label: "宿舍电费",
                value: status?.formattedElectricity(hideSensitive: config.hideSensitiveAmounts) ?? "--",
                subtitle: low ? "低于 \(Int(config.electricityLowThreshold)) 度" : nil,
                alertTag: low ? "低电" : nil,
                iconColor: low ? theme.danger : theme.warning,
                iconBg: low ? theme.dangerSoft : theme.warningSoft,
                valueColor: low ? theme.danger : theme.primaryText,
                destination: ThudoWidgetConfig.electricityURL,
                levelRatio: elecRatio
            )

        case "campus_card":
            let low = status?.isCampusCardAlert(threshold: config.campusCardLowThreshold) ?? false
            return CampusSlotMetric(
                id: key,
                icon: "creditcard.fill",
                label: "一卡通",
                value: status?.formattedCardBalance(hideSensitive: config.hideSensitiveAmounts) ?? "--",
                subtitle: low && !config.hideSensitiveAmounts ? "余额偏低" : nil,
                alertTag: low ? "偏低" : nil,
                iconColor: low ? theme.danger : theme.accent,
                iconBg: low ? theme.dangerSoft : theme.accentSoft,
                valueColor: low ? theme.danger : theme.primaryText,
                destination: ThudoWidgetConfig.campusCardURL,
                levelRatio: nil
            )

        case "library":
            let activeBooking = status?.libraryBooking.flatMap { $0.isActive(at: entry.date) ? $0 : nil }
            return CampusSlotMetric(
                id: key,
                icon: "books.vertical.fill",
                label: "图书馆",
                value: activeBooking?.title ?? "无预约",
                subtitle: activeBooking?.status,
                alertTag: activeBooking != nil ? (activeBooking?.status ?? "已约") : nil,
                iconColor: activeBooking != nil ? theme.success : theme.mutedText,
                iconBg: activeBooking != nil ? theme.successSoft : theme.subtleSurface,
                valueColor: activeBooking != nil ? theme.primaryText : theme.mutedText,
                destination: ThudoWidgetConfig.libraryURL,
                levelRatio: nil
            )

        case "tunet":
            let tunet = snapshot.tunet
            let synced = tunet?.hasSyncedData ?? false
            let over = synced && (tunet?.isOverQuota ?? false)
            let valueStr = synced ? (tunet?.formattedUsed ?? "--") : "--"
            let sub = synced ? tunet.map { $0.formattedBalance(hideSensitive: config.hideSensitiveAmounts) } : nil
            let tunetRatio: Double? = synced ? tunet.map { min(1.0, max(0.0, $0.usageRatio)) } : nil
            return CampusSlotMetric(
                id: key,
                icon: "wifi",
                label: "校园网",
                value: valueStr,
                subtitle: sub,
                alertTag: over ? "超额" : nil,
                iconColor: synced ? (over ? theme.warning : theme.info) : theme.mutedText,
                iconBg: synced ? (over ? theme.warningSoft : theme.infoSoft) : theme.subtleSurface,
                valueColor: over ? theme.warning : (synced ? theme.primaryText : theme.mutedText),
                destination: ThudoWidgetConfig.tunetURL,
                levelRatio: tunetRatio
            )

        case "laundry":
            let laundry = snapshot.laundry
            let synced = laundry?.hasSyncedData ?? false
            let freeW = laundry?.freeWashers ?? 0
            let totalW = laundry?.totalWashers ?? 0
            let val = synced && totalW > 0 ? "\(freeW)/\(totalW) 空闲" : "--"
            return CampusSlotMetric(
                id: key,
                icon: ThudoSFSymbol.washer,
                label: "洗衣机",
                value: val,
                subtitle: laundry?.buildingName,
                alertTag: synced && totalW > 0 && freeW == 0 ? "全忙" : nil,
                iconColor: synced ? (freeW > 0 ? theme.success : theme.warning) : theme.mutedText,
                iconBg: synced ? (freeW > 0 ? theme.successSoft : theme.warningSoft) : theme.subtleSurface,
                valueColor: synced ? theme.primaryText : theme.mutedText,
                destination: ThudoWidgetConfig.laundryURL,
                levelRatio: nil
            )

        case "thos":
            let pending = status?.thosPendingCount
            let val = pending.map { "\($0) 项" } ?? "--"
            return CampusSlotMetric(
                id: key,
                icon: "tray.full.fill",
                label: "办事大厅",
                value: val,
                subtitle: pending.map { $0 > 0 ? "待处理" : "已清零" },
                alertTag: (pending ?? 0) > 0 ? "待办" : nil,
                iconColor: pending == nil ? theme.mutedText : ((pending ?? 0) > 0 ? theme.warning : theme.accent),
                iconBg: pending == nil ? theme.subtleSurface : ((pending ?? 0) > 0 ? theme.warningSoft : theme.accentSoft),
                valueColor: pending == nil ? theme.mutedText : theme.primaryText,
                destination: ThudoWidgetConfig.campusStatusURL,
                levelRatio: nil
            )

        default:
            return CampusSlotMetric(
                id: key,
                icon: "building.columns.fill",
                label: "校园状态",
                value: "--",
                subtitle: nil,
                alertTag: nil,
                iconColor: theme.accent,
                iconBg: theme.accentSoft,
                valueColor: theme.primaryText,
                destination: ThudoWidgetConfig.campusStatusURL,
                levelRatio: nil
            )
        }
    }

    @ViewBuilder
    private func smallBody(snapshot: ThudoWidgetSnapshot, isStale: Bool, syncTs: String?, theme: ThudoTheme) -> some View {
        let slots = snapshot.config.resolvedCampusStatusSlots.map { buildSlot($0, snapshot: snapshot, theme: theme) }
        let topTwo = Array(slots.prefix(2))
        let thirdSlot = slots.count >= 3 ? slots[2] : nil
        let anyAlert = topTwo.first(where: { $0.alertTag != nil })?.alertTag

        VStack(alignment: .leading, spacing: theme.isCompact ? 6 : 8) {
            ThudoHeaderBar(
                icon: "building.columns.fill",
                title: "校园状态",
                badgeText: anyAlert,
                theme: theme,
                refreshTarget: "campus_status",
                widgetKind: ThudoWidgetConfig.Kind.campusStatus,
                isStale: isStale
            )

            ForEach(topTwo) { slot in
                HStack(spacing: 8) {
                    Image(systemName: slot.icon)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(slot.iconColor)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(slot.iconBg))

                    VStack(alignment: .leading, spacing: 1) {
                        Text(slot.label)
                            .font(.system(size: 10))
                            .foregroundColor(theme.mutedText)
                        Text(slot.value)
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(slot.valueColor)
                            .thudoMonospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, theme.isCompact ? 5 : 6)
                .background(theme.surfaceBackground(cornerRadius: 10))
            }

            if let third = thirdSlot {
                HStack(spacing: 4) {
                    Image(systemName: third.icon)
                        .font(.system(size: 9.5))
                        .foregroundColor(third.iconColor)
                    Text("\(third.label) · \(third.value)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(theme.secondaryText)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
            } else if theme.config.showSyncTimestamp, let ts = syncTs {
                Text("更新 \(ts)")
                    .font(.system(size: 9.5))
                    .foregroundColor(theme.mutedText)
                    .thudoMonospacedDigit()
            }
        }
    }

    @ViewBuilder
    private func kpiSlotCard(slot: CampusSlotMetric, compact: Bool, theme: ThudoTheme) -> some View {
        Link(destination: slot.destination) {
            VStack(alignment: .leading, spacing: compact ? 3 : 4) {
                HStack(spacing: 5) {
                    Image(systemName: slot.icon)
                        .font(.system(size: compact ? 10 : 11, weight: .semibold))
                        .foregroundColor(slot.iconColor)
                    Text(slot.label)
                        .font(.system(size: compact ? 10 : 11, weight: .medium))
                        .foregroundColor(theme.secondaryText)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if let tag = slot.alertTag {
                        ThudoStatusPill(text: tag, foreground: slot.iconColor, background: slot.iconBg)
                    }
                }

                Text(slot.value)
                    .font(.system(size: compact ? 14.5 : 17.5, weight: .bold))
                    .foregroundColor(slot.valueColor)
                    .thudoMonospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                if let ratio = slot.levelRatio {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(theme.divider)
                            Capsule()
                                .fill(slot.iconColor)
                                .frame(width: max(4, geo.size.width * CGFloat(min(1.0, max(0.0, ratio)))))
                        }
                    }
                    .frame(height: 3)
                }
            }
            .padding(.horizontal, compact ? 9 : theme.innerCardPadding)
            .padding(.vertical, compact ? 6.5 : theme.innerCardPadding - 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(theme.surfaceBackground(cornerRadius: 11))
        }
    }

    @ViewBuilder
    private func mediumBody(snapshot: ThudoWidgetSnapshot, isStale: Bool, syncTs: String?, theme: ThudoTheme) -> some View {
        let slotKeys = snapshot.config.resolvedCampusStatusSlots
        let slots = slotKeys.map { buildSlot($0, snapshot: snapshot, theme: theme) }
        let topTwo = Array(slots.prefix(2))
        let bottomTwo = Array(slots.dropFirst(2).prefix(2))
        let activeBooking = snapshot.campusStatus?.libraryBooking.flatMap { $0.isActive(at: entry.date) ? $0 : nil }
        let headerAlert = slots.first(where: { $0.alertTag != nil })?.alertTag

        VStack(alignment: .leading, spacing: theme.isCompact ? 6 : 7.5) {
            ThudoHeaderBar(
                icon: "building.columns.fill",
                title: "校园状态",
                badgeText: headerAlert,
                theme: theme,
                refreshTarget: "campus_status",
                widgetKind: ThudoWidgetConfig.Kind.campusStatus,
                isStale: isStale,
                syncTimestamp: syncTs
            )

            if slots.count >= 4 && activeBooking == nil {
                // 2x2 KPI Grid supporting all 4 configured slots
                VStack(spacing: theme.isCompact ? 6 : 7.5) {
                    HStack(spacing: 8) {
                        ForEach(topTwo) { slot in
                            kpiSlotCard(slot: slot, compact: true, theme: theme)
                        }
                    }
                    HStack(spacing: 8) {
                        ForEach(bottomTwo) { slot in
                            kpiSlotCard(slot: slot, compact: true, theme: theme)
                        }
                    }
                }
            } else {
                // Top 2 KPI cards + rich bottom bar (active library banner or 2-item strip)
                HStack(spacing: 10) {
                    ForEach(topTwo) { slot in
                        kpiSlotCard(slot: slot, compact: false, theme: theme)
                    }
                }

                if let booking = activeBooking {
                    Link(destination: ThudoWidgetConfig.libraryURL) {
                        HStack(spacing: 8) {
                            Image(systemName: "books.vertical.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(theme.success)

                            Text(booking.title)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(theme.primaryText)
                                .lineLimit(1)

                            Spacer(minLength: 4)

                            if let deadline = booking.checkInDeadlineDate, deadline > entry.date {
                                ThudoLiveCountdownText(
                                    targetDate: deadline,
                                    now: entry.date,
                                    suffix: "内签到",
                                    imminentLabel: "即将超时",
                                    color: theme.warning,
                                    fontSize: 10.5
                                )
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(theme.warningSoft))
                            } else if let start = booking.startDate, start > entry.date {
                                ThudoLiveCountdownText(
                                    targetDate: start,
                                    now: entry.date,
                                    suffix: "后开始",
                                    imminentLabel: "即将开始",
                                    color: theme.accent,
                                    fontSize: 10.5
                                )
                            } else if let bookingStatus = booking.status, !bookingStatus.isEmpty {
                                ThudoStatusPill(text: bookingStatus, foreground: theme.success, background: theme.successSoft)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(theme.surfaceBackground(cornerRadius: 10))
                    }
                } else if !bottomTwo.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(bottomTwo) { slot in
                            Link(destination: slot.destination) {
                                HStack(spacing: 6) {
                                    Image(systemName: slot.icon)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(slot.iconColor)
                                    Text(slot.label)
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundColor(theme.secondaryText)
                                        .lineLimit(1)
                                    Spacer(minLength: 2)
                                    Text(slot.value)
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundColor(slot.valueColor)
                                        .thudoMonospacedDigit()
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6.5)
                                .frame(maxWidth: .infinity)
                                .background(theme.surfaceBackground(cornerRadius: 10))
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Campus Status Widget Configuration

struct ThudoCampusStatusWidget: Widget {
    let kind: String = ThudoWidgetConfig.Kind.campusStatus

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ThudoCampusStatusProvider()) { entry in
            ThudoCampusStatusEntryView(entry: entry)
        }
        .configurationDisplayName("校园状态")
        .description("自定义一屏查看宿舍电费、一卡通、图书馆、校园网、洗衣机与办事大厅。")
        .supportedFamilies([.systemSmall, .systemMedium])
        .thudoContentMarginsDisabled()
    }
}
