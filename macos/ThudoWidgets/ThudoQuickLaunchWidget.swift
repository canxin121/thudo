import SwiftUI
import WidgetKit

// MARK: - Quick Launch Timeline Provider

struct ThudoQuickLaunchProvider: TimelineProvider {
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
        let timeline = ThudoTimelineBuilder.buildTimeline(for: .quickLaunch, snapshot: snapshot, now: now)
        completion(timeline)
    }
}

// MARK: - Quick Launch Tile Metadata

private struct QuickLaunchTile: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color
    let tintSoft: Color
    let url: URL
}

// MARK: - Quick Launch Widget Views

struct ThudoQuickLaunchEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ThudoWidgetEntry

    var body: some View {
        let snapshot = entry.snapshot
        let config = snapshot?.config ?? .default

        ThudoWidgetContainer(config: config, isSmall: family == .systemSmall) { theme in
            let tiles = config.resolvedQuickLaunchTargets.map { makeTile(target: $0, theme: theme) }
            switch family {
            case .systemMedium:
                mediumBody(tiles: tiles, theme: theme)
            default:
                smallBody(tiles: tiles, theme: theme)
            }
        }
        .widgetURL(ThudoWidgetConfig.overviewURL)
    }

    private func makeTile(target: String, theme: ThudoTheme) -> QuickLaunchTile {
        let url = ThudoWidgetConfig.deepLink(target: target)
        switch target {
        case "schedule":
            return QuickLaunchTile(
                id: target, title: "课表", subtitle: "今日课程",
                icon: "calendar", tint: theme.accent, tintSoft: theme.accentSoft, url: url
            )
        case "todos":
            return QuickLaunchTile(
                id: target, title: "DDL", subtitle: "作业待办",
                icon: "checklist", tint: theme.danger, tintSoft: theme.dangerSoft, url: url
            )
        case "library":
            return QuickLaunchTile(
                id: target, title: "图书馆", subtitle: "座位预约",
                icon: "books.vertical.fill", tint: theme.success, tintSoft: theme.successSoft, url: url
            )
        case "classrooms":
            return QuickLaunchTile(
                id: target, title: "空教室", subtitle: "自习查询",
                icon: "door.left.hand.open", tint: theme.info, tintSoft: theme.infoSoft, url: url
            )
        case "laundry":
            return QuickLaunchTile(
                id: target, title: "洗衣机", subtitle: "空闲实况",
                icon: ThudoSFSymbol.washer, tint: theme.info, tintSoft: theme.infoSoft, url: url
            )
        case "electricity":
            return QuickLaunchTile(
                id: target, title: "宿舍电费", subtitle: "电量查询",
                icon: "bolt.fill", tint: theme.warning, tintSoft: theme.warningSoft, url: url
            )
        case "learn":
            return QuickLaunchTile(
                id: target, title: "网络学堂", subtitle: "课程动态",
                icon: "graduationcap.fill", tint: theme.accent, tintSoft: theme.accentSoft, url: url
            )
        case "tunet":
            return QuickLaunchTile(
                id: target, title: "校园网", subtitle: "TUNet流量",
                icon: "wifi", tint: theme.success, tintSoft: theme.successSoft, url: url
            )
        case "campus_card":
            return QuickLaunchTile(
                id: target, title: "一卡通", subtitle: "余额流水",
                icon: "creditcard.fill", tint: theme.warning, tintSoft: theme.warningSoft, url: url
            )
        default:
            return QuickLaunchTile(
                id: target, title: "THUdo", subtitle: "打开应用",
                icon: "sparkles", tint: theme.accent, tintSoft: theme.accentSoft, url: ThudoWidgetConfig.overviewURL
            )
        }
    }

    @ViewBuilder
    private func smallBody(tiles: [QuickLaunchTile], theme: ThudoTheme) -> some View {
        let topRow = Array(tiles.prefix(2))
        let bottomRow = Array(tiles.dropFirst(2).prefix(2))

        VStack(spacing: theme.isCompact ? 6 : 8) {
            HStack(spacing: theme.isCompact ? 6 : 8) {
                ForEach(topRow) { tile in
                    smallTileButton(tile: tile, theme: theme)
                }
            }
            HStack(spacing: theme.isCompact ? 6 : 8) {
                ForEach(bottomRow) { tile in
                    smallTileButton(tile: tile, theme: theme)
                }
            }
        }
    }

    @ViewBuilder
    private func smallTileButton(tile: QuickLaunchTile, theme: ThudoTheme) -> some View {
        Link(destination: tile.url) {
            VStack(spacing: 5) {
                Image(systemName: tile.icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(tile.tint)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(tile.tintSoft))

                Text(tile.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.surfaceBackground(cornerRadius: 12))
        }
    }

    @ViewBuilder
    private func mediumBody(tiles: [QuickLaunchTile], theme: ThudoTheme) -> some View {
        VStack(alignment: .leading, spacing: theme.stackSpacing) {
            ThudoHeaderBar(
                icon: "square.grid.2x2.fill",
                title: "校园快捷启动",
                badgeText: "THUdo",
                theme: theme,
                refreshTarget: "overview",
                widgetKind: ThudoWidgetConfig.Kind.quickLaunch,
                isStale: false
            )

            HStack(spacing: theme.isCompact ? 7 : 9) {
                ForEach(tiles) { tile in
                    Link(destination: tile.url) {
                        VStack(spacing: 6) {
                            Image(systemName: tile.icon)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(tile.tint)
                                .frame(width: 36, height: 36)
                                .background(Circle().fill(tile.tintSoft))

                            VStack(spacing: 1.5) {
                                Text(tile.title)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(theme.primaryText)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)

                                Text(tile.subtitle)
                                    .font(.system(size: 9.5))
                                    .foregroundColor(theme.mutedText)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.vertical, 8)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(theme.surfaceBackground(cornerRadius: 12))
                    }
                }
            }
        }
    }
}

// MARK: - Quick Launch Widget Configuration

struct ThudoQuickLaunchWidget: Widget {
    let kind: String = ThudoWidgetConfig.Kind.quickLaunch

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ThudoQuickLaunchProvider()) { entry in
            ThudoQuickLaunchEntryView(entry: entry)
        }
        .configurationDisplayName("校园快捷启动")
        .description("一键直达课表、DDL、图书馆、空教室、洗衣机、电费与校园网。")
        .supportedFamilies([.systemSmall, .systemMedium])
        .thudoContentMarginsDisabled()
    }
}
