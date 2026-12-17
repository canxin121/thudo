import Foundation
#if os(macOS)
import Darwin
#endif
import WidgetKit
#if canImport(AppIntents)
import AppIntents
#endif
#if canImport(widgets_kit) && os(iOS)
import widgets_kit
#endif

// MARK: - Shared Configuration Contract & Customization Model

struct ThudoWidgetConfig: Decodable, Equatable {
    // MARK: App Group & Deep Link Constants

    static let appGroupId = "group.io.github.canxin121.thudo"
    static let snapshotKey = "thudo_widget_snapshot_v1"
    static let refreshRequestedKey = "thudo_widget_refresh_requested_ms"

    enum Kind {
        static let schedule = "ThudoScheduleWidget"
        static let todo = "ThudoTodoWidget"
        static let campusStatus = "ThudoCampusStatusWidget"
        static let overview = "ThudoOverviewWidget"
        static let exam = "ThudoExamWidget"
        static let termProgress = "ThudoTermProgressWidget"
        static let laundry = "ThudoLaundryWidget"
        static let tunet = "ThudoTunetWidget"
        static let learnUpdates = "ThudoLearnUpdatesWidget"
        static let quickLaunch = "ThudoQuickLaunchWidget"
    }

    static func deepLink(target: String) -> URL {
        let encoded = target.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? target
        return URL(string: "thudo://widget/open?target=\(encoded)&widgetsKit=1")!
    }

    static var scheduleURL: URL { deepLink(target: "schedule") }
    static var todosURL: URL { deepLink(target: "todos") }
    static var campusStatusURL: URL { deepLink(target: "campus_status") }
    static var overviewURL: URL { deepLink(target: "overview") }
    static var examsURL: URL { deepLink(target: "exam") }
    static var termProgressURL: URL { deepLink(target: "calendar") }
    static var laundryURL: URL { deepLink(target: "laundry") }
    static var tunetURL: URL { deepLink(target: "tunet") }
    static var learnURL: URL { deepLink(target: "learn") }
    static var libraryURL: URL { deepLink(target: "library") }
    static var classroomsURL: URL { deepLink(target: "classrooms") }
    static var electricityURL: URL { deepLink(target: "electricity") }
    static var campusCardURL: URL { deepLink(target: "campus_card") }
    static var authURL: URL { deepLink(target: "auth") }

    // MARK: User Customization Fields

    /// "system" | "light" | "dark" | "tsinghua_purple" | "high_contrast"
    let themeStyle: String
    /// "purple" | "cyan" | "green" | "amber" | "slate"
    let accentPreset: String
    /// "compact" | "standard" | "relaxed"
    let density: String
    /// 100 | 90 | 80
    let backgroundOpacity: Int
    let hideSensitiveAmounts: Bool
    let showCourseLocation: Bool
    let showTomorrowPreview: Bool
    let showSyncTimestamp: Bool
    let showRefreshButton: Bool
    let ddlUrgentHours: Int
    let electricityLowThreshold: Double
    let campusCardLowThreshold: Double
    /// Allowed: "electricity", "campus_card", "library", "tunet", "laundry", "thos"
    let campusStatusSlots: [String]
    /// Allowed: "schedule", "todos", "library", "classrooms", "laundry", "electricity", "learn", "tunet", "campus_card"
    let quickLaunchTargets: [String]

    static let `default` = ThudoWidgetConfig(
        themeStyle: "system",
        accentPreset: "purple",
        density: "standard",
        backgroundOpacity: 100,
        hideSensitiveAmounts: false,
        showCourseLocation: true,
        showTomorrowPreview: true,
        showSyncTimestamp: true,
        showRefreshButton: true,
        ddlUrgentHours: 24,
        electricityLowThreshold: 20.0,
        campusCardLowThreshold: 30.0,
        campusStatusSlots: ["electricity", "campus_card", "library", "tunet"],
        quickLaunchTargets: ["library", "classrooms", "laundry", "electricity"]
    )

    enum CodingKeys: String, CodingKey {
        case themeStyle
        case accentPreset
        case density
        case backgroundOpacity
        case hideSensitiveAmounts
        case showCourseLocation
        case showTomorrowPreview
        case showSyncTimestamp
        case showRefreshButton
        case ddlUrgentHours
        case electricityLowThreshold
        case campusCardLowThreshold
        case campusStatusSlots
        case quickLaunchTargets
    }

    init(
        themeStyle: String = "system",
        accentPreset: String = "purple",
        density: String = "standard",
        backgroundOpacity: Int = 100,
        hideSensitiveAmounts: Bool = false,
        showCourseLocation: Bool = true,
        showTomorrowPreview: Bool = true,
        showSyncTimestamp: Bool = true,
        showRefreshButton: Bool = true,
        ddlUrgentHours: Int = 24,
        electricityLowThreshold: Double = 20.0,
        campusCardLowThreshold: Double = 30.0,
        campusStatusSlots: [String] = ["electricity", "campus_card", "library", "tunet"],
        quickLaunchTargets: [String] = ["library", "classrooms", "laundry", "electricity"]
    ) {
        self.themeStyle = themeStyle
        self.accentPreset = accentPreset
        self.density = density
        self.backgroundOpacity = backgroundOpacity
        self.hideSensitiveAmounts = hideSensitiveAmounts
        self.showCourseLocation = showCourseLocation
        self.showTomorrowPreview = showTomorrowPreview
        self.showSyncTimestamp = showSyncTimestamp
        self.showRefreshButton = showRefreshButton
        self.ddlUrgentHours = max(1, ddlUrgentHours)
        self.electricityLowThreshold = electricityLowThreshold
        self.campusCardLowThreshold = campusCardLowThreshold
        self.campusStatusSlots = campusStatusSlots
        self.quickLaunchTargets = quickLaunchTargets
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.themeStyle = (try? c.decode(String.self, forKey: .themeStyle)) ?? "system"
        self.accentPreset = (try? c.decode(String.self, forKey: .accentPreset)) ?? "purple"
        self.density = (try? c.decode(String.self, forKey: .density)) ?? "standard"
        let rawOpacity = (try? c.decode(Int.self, forKey: .backgroundOpacity)) ?? 100
        self.backgroundOpacity = [80, 90, 100].contains(rawOpacity) ? rawOpacity : 100
        self.hideSensitiveAmounts = (try? c.decode(Bool.self, forKey: .hideSensitiveAmounts)) ?? false
        self.showCourseLocation = (try? c.decode(Bool.self, forKey: .showCourseLocation)) ?? true
        self.showTomorrowPreview = (try? c.decode(Bool.self, forKey: .showTomorrowPreview)) ?? true
        self.showSyncTimestamp = (try? c.decode(Bool.self, forKey: .showSyncTimestamp)) ?? true
        self.showRefreshButton = (try? c.decode(Bool.self, forKey: .showRefreshButton)) ?? true
        self.ddlUrgentHours = max(1, (try? c.decode(Int.self, forKey: .ddlUrgentHours)) ?? 24)
        self.electricityLowThreshold = (try? c.decode(Double.self, forKey: .electricityLowThreshold)) ?? 20.0
        self.campusCardLowThreshold = (try? c.decode(Double.self, forKey: .campusCardLowThreshold)) ?? 30.0
        let decodedSlots = (try? c.decode([String].self, forKey: .campusStatusSlots)) ?? []
        self.campusStatusSlots = decodedSlots.isEmpty ? ["electricity", "campus_card", "library", "tunet"] : decodedSlots
        let decodedTargets = (try? c.decode([String].self, forKey: .quickLaunchTargets)) ?? []
        self.quickLaunchTargets = decodedTargets.isEmpty ? ["library", "classrooms", "laundry", "electricity"] : decodedTargets
    }

    var resolvedQuickLaunchTargets: [String] {
        let valid: Set<String> = [
            "schedule", "todos", "library", "classrooms",
            "laundry", "electricity", "learn", "tunet", "campus_card"
        ]
        var result: [String] = []
        for target in quickLaunchTargets where valid.contains(target) && !result.contains(target) {
            result.append(target)
        }
        let defaults = ["library", "classrooms", "laundry", "electricity"]
        for fallback in defaults where result.count < 4 && !result.contains(fallback) {
            result.append(fallback)
        }
        return Array(result.prefix(4))
    }

    var resolvedCampusStatusSlots: [String] {
        let valid: Set<String> = ["electricity", "campus_card", "library", "tunet", "laundry", "thos"]
        var result: [String] = []
        for slot in campusStatusSlots where valid.contains(slot) && !result.contains(slot) {
            result.append(slot)
        }
        let defaults = ["electricity", "campus_card", "library", "tunet"]
        for fallback in defaults where result.count < 4 && !result.contains(fallback) {
            result.append(fallback)
        }
        return Array(result.prefix(4))
    }

    var normalizedOpacity: Double {
        Double(max(80, min(100, backgroundOpacity))) / 100.0
    }
}

// MARK: - Interactive Refresh AppIntent (iOS 17+ / macOS 14+)

#if canImport(AppIntents)
@available(iOS 17.0, macOS 14.0, *)
struct ThudoRefreshWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "刷新 THUdo 小组件"
    static var description = IntentDescription("重新加载 THUdo 小组件时间线并请求同步最新校园数据。")

    @Parameter(title: "Target")
    var target: String

    @Parameter(title: "Widget Kind")
    var widgetKind: String

    init() {
        self.target = "all"
        self.widgetKind = ""
    }

    init(target: String, widgetKind: String = "") {
        self.target = target
        self.widgetKind = widgetKind
    }

    func perform() async throws -> some IntentResult {
        #if os(iOS)
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        if let defaults = UserDefaults(suiteName: ThudoWidgetConfig.appGroupId) {
            defaults.set(nowMs, forKey: ThudoWidgetConfig.refreshRequestedKey)
        }
        #endif

        #if canImport(widgets_kit) && os(iOS)
        let refreshURL = URL(string: "thudo://widget/refresh?scope=\(target)&widgetsKit=1")
        await WidgetsKitBackgroundWorker.run(url: refreshURL, appGroup: ThudoWidgetConfig.appGroupId)
        #endif

        if widgetKind.isEmpty {
            WidgetCenter.shared.reloadAllTimelines()
        } else {
            WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        }
        return .result()
    }
}
#endif

// MARK: - Snapshot Data Model (v1)

enum ThudoAuthState: String, Codable, Equatable {
    case authenticated
    case expired
    case signedOut = "signed_out"
    case secondFactor = "second_factor"
    case unknown

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        self = ThudoAuthState(rawValue: raw) ?? .unknown
    }

    var isAuthenticated: Bool {
        self == .authenticated
    }

    var promptTitle: String {
        switch self {
        case .expired:
            return "登录态已过期"
        case .secondFactor:
            return "需要二次验证"
        case .signedOut, .unknown:
            return "尚未登录 THUdo"
        case .authenticated:
            return "已登录"
        }
    }

    var promptSubtitle: String {
        switch self {
        case .expired:
            return "点击打开 THUdo 重新认证以同步课表与 DDL"
        case .secondFactor:
            return "请在 THUdo 中完成二次验证后刷新小组件"
        case .signedOut, .unknown:
            return "打开 THUdo 登录清华账号以启用桌面小组件"
        case .authenticated:
            return ""
        }
    }
}

struct ThudoWidgetSnapshot: Decodable {
    let version: Int
    let generatedAtMs: Int64?
    let authState: ThudoAuthState
    let accountLabel: String?
    let semesterLabel: String?
    let currentWeek: Int?
    let weekCount: Int?
    let semesterFirstDayMs: Int64?
    let semesterLastDayMs: Int64?
    let config: ThudoWidgetConfig
    let schedule: ScheduleSection?
    let todos: TodoSection?
    let campusStatus: CampusStatusSection?
    let laundry: LaundrySection?
    let tunet: TunetSection?
    let learnUpdates: LearnUpdatesSection?

    enum CodingKeys: String, CodingKey {
        case version
        case generatedAtMs
        case authState
        case accountLabel
        case semesterLabel
        case currentWeek
        case weekCount
        case semesterFirstDayMs
        case semesterLastDayMs
        case config
        case schedule
        case todos
        case campusStatus
        case laundry
        case tunet
        case learnUpdates
    }

    init(
        version: Int = 1,
        generatedAtMs: Int64? = nil,
        authState: ThudoAuthState = .signedOut,
        accountLabel: String? = nil,
        semesterLabel: String? = nil,
        currentWeek: Int? = nil,
        weekCount: Int? = nil,
        semesterFirstDayMs: Int64? = nil,
        semesterLastDayMs: Int64? = nil,
        config: ThudoWidgetConfig = .default,
        schedule: ScheduleSection? = nil,
        todos: TodoSection? = nil,
        campusStatus: CampusStatusSection? = nil,
        laundry: LaundrySection? = nil,
        tunet: TunetSection? = nil,
        learnUpdates: LearnUpdatesSection? = nil
    ) {
        self.version = version
        self.generatedAtMs = generatedAtMs
        self.authState = authState
        self.accountLabel = accountLabel
        self.semesterLabel = semesterLabel
        self.currentWeek = currentWeek
        self.weekCount = weekCount
        self.semesterFirstDayMs = semesterFirstDayMs
        self.semesterLastDayMs = semesterLastDayMs
        self.config = config
        self.schedule = schedule
        self.todos = todos
        self.campusStatus = campusStatus
        self.laundry = laundry
        self.tunet = tunet
        self.learnUpdates = learnUpdates
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.version = (try? c.decode(Int.self, forKey: .version)) ?? 1
        self.generatedAtMs = try? c.decode(Int64.self, forKey: .generatedAtMs)
        self.authState = (try? c.decode(ThudoAuthState.self, forKey: .authState)) ?? .signedOut
        self.accountLabel = try? c.decode(String.self, forKey: .accountLabel)
        self.semesterLabel = try? c.decode(String.self, forKey: .semesterLabel)
        self.currentWeek = try? c.decode(Int.self, forKey: .currentWeek)
        self.weekCount = try? c.decode(Int.self, forKey: .weekCount)
        self.semesterFirstDayMs = try? c.decode(Int64.self, forKey: .semesterFirstDayMs)
        self.semesterLastDayMs = try? c.decode(Int64.self, forKey: .semesterLastDayMs)
        self.config = (try? c.decode(ThudoWidgetConfig.self, forKey: .config)) ?? .default
        self.schedule = try? c.decode(ScheduleSection.self, forKey: .schedule)
        self.todos = try? c.decode(TodoSection.self, forKey: .todos)
        self.campusStatus = try? c.decode(CampusStatusSection.self, forKey: .campusStatus)
        self.laundry = try? c.decode(LaundrySection.self, forKey: .laundry)
        self.tunet = try? c.decode(TunetSection.self, forKey: .tunet)
        self.learnUpdates = try? c.decode(LearnUpdatesSection.self, forKey: .learnUpdates)
    }

    // MARK: Local Self-Evolving Term Progress

    struct TermProgressInfo {
        let currentWeek: Int
        let totalWeeks: Int
        let progress: Double
        let daysElapsed: Int
        let totalDays: Int
        let daysRemaining: Int
        let isBeforeStart: Bool
        let isEnded: Bool
    }

    func termProgress(at now: Date, calendar: Calendar = ThudoCampusClock.calendar) -> TermProgressInfo? {
        if let firstMs = semesterFirstDayMs, let lastMs = semesterLastDayMs, firstMs > 0, lastMs > firstMs {
            let start = calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(firstMs) / 1000.0))
            let end = calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(lastMs) / 1000.0))
            let today = calendar.startOfDay(for: now)

            let totalDays = max(1, (calendar.dateComponents([.day], from: start, to: end).day ?? 1) + 1)
            let rawElapsed = calendar.dateComponents([.day], from: start, to: today).day ?? 0
            let isBeforeStart = rawElapsed < 0
            let isEnded = rawElapsed >= totalDays

            let clampedElapsed = max(0, min(totalDays, rawElapsed + 1))
            let daysRemaining = max(0, totalDays - max(0, rawElapsed + 1))
            let progress = isBeforeStart ? 0.0 : (isEnded ? 1.0 : Double(clampedElapsed) / Double(totalDays))

            let derivedTotalWeeks = weekCount ?? max(1, Int(ceil(Double(totalDays) / 7.0)))
            let derivedWeek: Int
            if isBeforeStart {
                derivedWeek = 0
            } else if isEnded {
                derivedWeek = derivedTotalWeeks
            } else {
                derivedWeek = min(derivedTotalWeeks, (rawElapsed / 7) + 1)
            }

            return TermProgressInfo(
                currentWeek: derivedWeek,
                totalWeeks: derivedTotalWeeks,
                progress: min(1.0, max(0.0, progress)),
                daysElapsed: isBeforeStart ? 0 : clampedElapsed,
                totalDays: totalDays,
                daysRemaining: isBeforeStart ? abs(rawElapsed) : daysRemaining,
                isBeforeStart: isBeforeStart,
                isEnded: isEnded
            )
        }

        if let cur = currentWeek, let total = weekCount, cur > 0, total > 0 {
            let clamped = min(cur, total)
            let progress = Double(clamped) / Double(total)
            let totalDays = total * 7
            let elapsed = clamped * 7
            return TermProgressInfo(
                currentWeek: clamped,
                totalWeeks: total,
                progress: min(1.0, max(0.0, progress)),
                daysElapsed: elapsed,
                totalDays: totalDays,
                daysRemaining: max(0, totalDays - elapsed),
                isBeforeStart: false,
                isEnded: cur > total
            )
        }
        return nil
    }

    func resolvedWeek(at now: Date) -> Int? {
        if let info = termProgress(at: now), info.currentWeek > 0 {
            return info.currentWeek
        }
        if let cur = currentWeek, cur > 0 {
            return cur
        }
        return nil
    }

    var weekBadgeText: String? {
        guard let current = currentWeek, current > 0 else { return nil }
        return "第\(current)周"
    }

    var compactWeekBadgeText: String? {
        guard let current = currentWeek, current > 0 else { return nil }
        return "\(current)周"
    }

    func weekBadgeText(at now: Date) -> String? {
        guard let current = resolvedWeek(at: now) else { return nil }
        return "第\(current)周"
    }

    func compactWeekBadgeText(at now: Date) -> String? {
        guard let current = resolvedWeek(at: now) else { return nil }
        return "\(current)周"
    }
}

// MARK: - Schedule & Exam Section

struct ScheduleSection: Decodable {
    let fetchedAtMs: Int64?
    let staleAfterSec: Int?
    let source: String?
    let events: [ScheduleEvent]

    enum CodingKeys: String, CodingKey {
        case fetchedAtMs, staleAfterSec, source, events
    }

    init(fetchedAtMs: Int64?, staleAfterSec: Int?, source: String?, events: [ScheduleEvent]) {
        self.fetchedAtMs = fetchedAtMs
        self.staleAfterSec = staleAfterSec
        self.source = source
        self.events = events
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.fetchedAtMs = try? c.decode(Int64.self, forKey: .fetchedAtMs)
        self.staleAfterSec = try? c.decode(Int.self, forKey: .staleAfterSec)
        self.source = try? c.decode(String.self, forKey: .source)
        self.events = (try? c.decode([ScheduleEvent].self, forKey: .events)) ?? []
    }

    var hasSyncedData: Bool {
        let fetched = (fetchedAtMs ?? 0) > 0
        let available = (source?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "") != "unavailable"
        return (fetched && available) || !events.isEmpty
    }

    func staleDate(fallbackGeneratedAtMs: Int64?) -> Date? {
        ThudoFreshness.staleDate(fetchedAtMs: fetchedAtMs ?? fallbackGeneratedAtMs, staleAfterSec: staleAfterSec)
    }

    func isStale(at now: Date, fallbackGeneratedAtMs: Int64?) -> Bool {
        ThudoFreshness.isStale(at: now, fetchedAtMs: fetchedAtMs ?? fallbackGeneratedAtMs, staleAfterSec: staleAfterSec)
    }

    func upcomingExams(at now: Date) -> [ScheduleEvent] {
        events
            .filter { $0.isExam && $0.endDate > now }
            .sorted { $0.startsAtMs < $1.startsAtMs }
    }
}

struct ScheduleEvent: Decodable, Identifiable {
    let id: String
    let title: String
    let location: String?
    let kind: String?
    let startsAtMs: Int64
    let endsAtMs: Int64
    let startLabel: String?
    let endLabel: String?
    let accentHex: String?

    var startDate: Date { Date(timeIntervalSince1970: TimeInterval(startsAtMs) / 1000.0) }
    var endDate: Date { Date(timeIntervalSince1970: TimeInterval(endsAtMs) / 1000.0) }

    var isExam: Bool {
        let k = kind?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        return k == "exam" || k == "final" || k == "midterm" || k.contains("exam")
    }

    func isOngoing(at date: Date) -> Bool {
        date >= startDate && date < endDate
    }

    func isUpcoming(at date: Date) -> Bool {
        startDate > date
    }

    var formattedTimeRange: String {
        let s = (startLabel?.isEmpty == false) ? startLabel! : ThudoDateFmt.hhmm(startDate)
        let e = (endLabel?.isEmpty == false) ? endLabel! : ThudoDateFmt.hhmm(endDate)
        return "\(s)–\(e)"
    }

    var cleanLocation: String? {
        guard let loc = location?.trimmingCharacters(in: .whitespacesAndNewlines), !loc.isEmpty else {
            return nil
        }
        return loc
    }

    func daysUntilStart(from now: Date, calendar: Calendar = ThudoCampusClock.calendar) -> Int {
        let startDay = calendar.startOfDay(for: startDate)
        let nowDay = calendar.startOfDay(for: now)
        return calendar.dateComponents([.day], from: nowDay, to: startDay).day ?? 0
    }
}

// MARK: - Todo / DDL Section

struct TodoSection: Decodable {
    let fetchedAtMs: Int64?
    let staleAfterSec: Int?
    let source: String?
    let pendingCount: Int?
    let items: [TodoItem]

    enum CodingKeys: String, CodingKey {
        case fetchedAtMs, staleAfterSec, source, pendingCount, items
    }

    init(fetchedAtMs: Int64?, staleAfterSec: Int?, source: String?, pendingCount: Int?, items: [TodoItem]) {
        self.fetchedAtMs = fetchedAtMs
        self.staleAfterSec = staleAfterSec
        self.source = source
        self.pendingCount = pendingCount
        self.items = items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.fetchedAtMs = try? c.decode(Int64.self, forKey: .fetchedAtMs)
        self.staleAfterSec = try? c.decode(Int.self, forKey: .staleAfterSec)
        self.source = try? c.decode(String.self, forKey: .source)
        self.pendingCount = try? c.decode(Int.self, forKey: .pendingCount)
        self.items = (try? c.decode([TodoItem].self, forKey: .items)) ?? []
    }

    var hasSyncedData: Bool {
        let fetched = (fetchedAtMs ?? 0) > 0
        let available = (source?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "") != "unavailable"
        return (fetched && available) || !items.isEmpty
    }

    var activeItems: [TodoItem] {
        items
            .filter { !($0.isCompleted ?? false) }
            .sorted { lhs, rhs in
                let l = (lhs.dueAtMs ?? 0) > 0 ? lhs.dueAtMs! : Int64.max
                let r = (rhs.dueAtMs ?? 0) > 0 ? rhs.dueAtMs! : Int64.max
                if l != r { return l < r }
                return lhs.title < rhs.title
            }
    }

    /// Incomplete non-overdue todos matching the main app overview (`partitionTodos.upcoming`):
    /// dated upcoming items sorted by soonest deadline first, followed by undated items.
    func upcomingItems(at now: Date) -> [TodoItem] {
        let incomplete = items.filter { !($0.isCompleted ?? false) }
        let upcomingDated = incomplete
            .filter { item in
                guard let due = item.dueDate else { return false }
                return due > now
            }
            .sorted { lhs, rhs in
                let l = lhs.dueAtMs ?? Int64.max
                let r = rhs.dueAtMs ?? Int64.max
                if l != r { return l < r }
                return lhs.title < rhs.title
            }
        let undated = incomplete
            .filter { $0.dueDate == nil }
            .sorted { $0.title < $1.title }
        return upcomingDated + undated
    }

    /// Incomplete todos whose confirmed deadline has already passed at `now`.
    func overdueItems(at now: Date) -> [TodoItem] {
        items
            .filter { !($0.isCompleted ?? false) }
            .filter { item in
                guard let due = item.dueDate else { return false }
                return due <= now
            }
            .sorted { lhs, rhs in
                let l = lhs.dueAtMs ?? 0
                let r = rhs.dueAtMs ?? 0
                if l != r { return l > r }
                return lhs.title < rhs.title
            }
    }

    /// Active non-overdue count adjusted locally as deadlines pass between syncs.
    func resolvedUpcomingCount(at now: Date) -> Int {
        let upcomingCount = upcomingItems(at: now).count
        if let count = pendingCount {
            let expiredSinceSync = overdueItems(at: now).count
            return max(upcomingCount, max(0, count - expiredSinceSync))
        }
        return upcomingCount
    }

    /// Incomplete todos prioritized to match the main app overview:
    /// 1. Upcoming dated items (soonest deadline first)
    /// 2. Undated items (`dueAtMs == nil` or `<= 0`)
    /// 3. Overdue items (most recently expired first)
    func prioritizedItems(at now: Date) -> [TodoItem] {
        upcomingItems(at: now) + overdueItems(at: now)
    }

    var resolvedPendingCount: Int {
        if let count = pendingCount {
            return max(count, activeItems.count)
        }
        return activeItems.count
    }

    func staleDate(fallbackGeneratedAtMs: Int64?) -> Date? {
        ThudoFreshness.staleDate(fetchedAtMs: fetchedAtMs ?? fallbackGeneratedAtMs, staleAfterSec: staleAfterSec)
    }

    func isStale(at now: Date, fallbackGeneratedAtMs: Int64?) -> Bool {
        ThudoFreshness.isStale(at: now, fetchedAtMs: fetchedAtMs ?? fallbackGeneratedAtMs, staleAfterSec: staleAfterSec)
    }
}

struct TodoItem: Decodable, Identifiable {
    let title: String
    let dueLabel: String?
    let dueAtMs: Int64?
    let description: String?
    let isCompleted: Bool?

    var id: String {
        "\(title)-\(dueAtMs ?? 0)-\(dueLabel ?? "")"
    }

    var dueDate: Date? {
        guard let ms = dueAtMs, ms > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(ms) / 1000.0)
    }

    enum Urgency {
        case overdue
        case urgent
        case upcoming
    }

    func urgency(at now: Date, urgentHours: Int = 24) -> Urgency {
        guard let due = dueDate else { return .upcoming }
        let remaining = due.timeIntervalSince(now)
        if remaining <= 0 { return .overdue }
        if remaining <= TimeInterval(max(1, urgentHours)) * 3600 { return .urgent }
        return .upcoming
    }

    var cleanDescription: String? {
        guard var desc = description?.trimmingCharacters(in: .whitespacesAndNewlines), !desc.isEmpty else {
            return nil
        }
        for prefix in ["课程：", "课程:", "所属课程：", "所属课程:"] {
            if desc.hasPrefix(prefix) {
                desc = String(desc.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }
        return desc.isEmpty ? nil : desc
    }
}

// MARK: - Campus Status Section

struct CampusStatusSection: Decodable {
    let fetchedAtMs: Int64?
    let staleAfterSec: Int?
    let campusCardBalance: Double?
    let campusCardBalanceNum: Double?
    let campusCardUpdatedAtMs: Int64?
    let electricityRemain: Double?
    let electricityRemainNum: Double?
    let electricityLow: Bool?
    let electricityUpdatedAtMs: Int64?
    let libraryBooking: LibraryBooking?
    let thosPendingCount: Int?
    let thosUpdatedAtMs: Int64?

    enum CodingKeys: String, CodingKey {
        case fetchedAtMs
        case staleAfterSec
        case campusCardBalance
        case campusCardBalanceNum
        case campusCardUpdatedAtMs
        case electricityRemain
        case electricityRemainNum
        case electricityLow
        case electricityUpdatedAtMs
        case libraryBooking
        case thosPendingCount
        case thosUpdatedAtMs
    }

    init(
        fetchedAtMs: Int64?,
        staleAfterSec: Int?,
        campusCardBalance: Double?,
        campusCardBalanceNum: Double? = nil,
        campusCardUpdatedAtMs: Int64?,
        electricityRemain: Double?,
        electricityRemainNum: Double? = nil,
        electricityLow: Bool?,
        electricityUpdatedAtMs: Int64?,
        libraryBooking: LibraryBooking?,
        thosPendingCount: Int? = nil,
        thosUpdatedAtMs: Int64? = nil
    ) {
        self.fetchedAtMs = fetchedAtMs
        self.staleAfterSec = staleAfterSec
        self.campusCardBalance = campusCardBalance
        self.campusCardBalanceNum = campusCardBalanceNum ?? campusCardBalance
        self.campusCardUpdatedAtMs = campusCardUpdatedAtMs
        self.electricityRemain = electricityRemain
        self.electricityRemainNum = electricityRemainNum ?? electricityRemain
        self.electricityLow = electricityLow
        self.electricityUpdatedAtMs = electricityUpdatedAtMs
        self.libraryBooking = libraryBooking
        self.thosPendingCount = thosPendingCount
        self.thosUpdatedAtMs = thosUpdatedAtMs
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.fetchedAtMs = try? c.decode(Int64.self, forKey: .fetchedAtMs)
        self.staleAfterSec = try? c.decode(Int.self, forKey: .staleAfterSec)
        self.campusCardBalance = ThudoDecodeHelper.decodeFlexibleDouble(from: c, forKey: .campusCardBalance)
        self.campusCardBalanceNum = ThudoDecodeHelper.decodeFlexibleDouble(from: c, forKey: .campusCardBalanceNum)
        self.campusCardUpdatedAtMs = try? c.decode(Int64.self, forKey: .campusCardUpdatedAtMs)
        self.electricityRemain = ThudoDecodeHelper.decodeFlexibleDouble(from: c, forKey: .electricityRemain)
        self.electricityRemainNum = ThudoDecodeHelper.decodeFlexibleDouble(from: c, forKey: .electricityRemainNum)
        self.electricityLow = try? c.decode(Bool.self, forKey: .electricityLow)
        self.electricityUpdatedAtMs = try? c.decode(Int64.self, forKey: .electricityUpdatedAtMs)
        self.libraryBooking = try? c.decode(LibraryBooking.self, forKey: .libraryBooking)
        self.thosPendingCount = try? c.decode(Int.self, forKey: .thosPendingCount)
        self.thosUpdatedAtMs = try? c.decode(Int64.self, forKey: .thosUpdatedAtMs)
    }

    var resolvedCardBalance: Double? {
        campusCardBalanceNum ?? campusCardBalance
    }

    var resolvedElectricityRemain: Double? {
        electricityRemainNum ?? electricityRemain
    }

    var hasAnyMetric: Bool {
        resolvedCardBalance != nil
            || resolvedElectricityRemain != nil
            || libraryBooking != nil
            || thosPendingCount != nil
    }

    var formattedCardBalance: String {
        formattedCardBalance(hideSensitive: false)
    }

    func formattedCardBalance(hideSensitive: Bool) -> String {
        guard let bal = resolvedCardBalance else { return "--" }
        if hideSensitive { return "¥••••" }
        return String(format: "¥%.2f", bal)
    }

    var formattedElectricity: String {
        formattedElectricity(hideSensitive: false)
    }

    func formattedElectricity(hideSensitive: Bool) -> String {
        guard let rem = resolvedElectricityRemain else { return "--" }
        if hideSensitive { return "••••" }
        if abs(rem.rounded() - rem) < 0.05 {
            return String(format: "%.0f", rem)
        }
        return String(format: "%.1f", rem)
    }

    var isElectricityAlert: Bool {
        isElectricityAlert(threshold: 20.0)
    }

    func isElectricityAlert(threshold: Double) -> Bool {
        if let rem = resolvedElectricityRemain {
            return rem < threshold
        }
        return electricityLow ?? false
    }

    func isCampusCardAlert(threshold: Double) -> Bool {
        if let bal = resolvedCardBalance {
            return bal < threshold
        }
        return false
    }

    func staleDate(fallbackGeneratedAtMs: Int64?) -> Date? {
        ThudoFreshness.staleDate(fetchedAtMs: fetchedAtMs ?? fallbackGeneratedAtMs, staleAfterSec: staleAfterSec)
    }

    func isStale(at now: Date, fallbackGeneratedAtMs: Int64?) -> Bool {
        ThudoFreshness.isStale(at: now, fetchedAtMs: fetchedAtMs ?? fallbackGeneratedAtMs, staleAfterSec: staleAfterSec)
    }
}

struct LibraryBooking: Decodable {
    let title: String
    let status: String?
    let startsAtMs: Int64?
    let endsAtMs: Int64?
    let checkInDeadlineMs: Int64?

    var startDate: Date? {
        guard let ms = startsAtMs, ms > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(ms) / 1000.0)
    }

    var endDate: Date? {
        guard let ms = endsAtMs, ms > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(ms) / 1000.0)
    }

    var checkInDeadlineDate: Date? {
        guard let ms = checkInDeadlineMs, ms > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(ms) / 1000.0)
    }

    func isActive(at now: Date) -> Bool {
        if let end = endDate, now >= end {
            return false
        }
        return true
    }
}

// MARK: - Laundry, TUNet, Learn Updates Sections

struct LaundrySection: Decodable {
    let fetchedAtMs: Int64?
    let staleAfterSec: Int?
    let source: String?
    let buildingName: String?
    let freeWashers: Int?
    let totalWashers: Int?
    let freeDryers: Int?
    let totalDryers: Int?
    let soonestFreeMinutes: Int?

    enum CodingKeys: String, CodingKey {
        case fetchedAtMs
        case staleAfterSec
        case source
        case buildingName
        case freeWashers
        case totalWashers
        case freeDryers
        case totalDryers
        case soonestFreeMinutes
    }

    init(
        fetchedAtMs: Int64?,
        staleAfterSec: Int? = 900,
        source: String? = nil,
        buildingName: String? = nil,
        freeWashers: Int? = nil,
        totalWashers: Int? = nil,
        freeDryers: Int? = nil,
        totalDryers: Int? = nil,
        soonestFreeMinutes: Int? = nil
    ) {
        self.fetchedAtMs = fetchedAtMs
        self.staleAfterSec = staleAfterSec
        self.source = source
        self.buildingName = buildingName
        self.freeWashers = freeWashers
        self.totalWashers = totalWashers
        self.freeDryers = freeDryers
        self.totalDryers = totalDryers
        self.soonestFreeMinutes = soonestFreeMinutes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.fetchedAtMs = try? c.decode(Int64.self, forKey: .fetchedAtMs)
        self.staleAfterSec = (try? c.decode(Int.self, forKey: .staleAfterSec)) ?? 900
        self.source = try? c.decode(String.self, forKey: .source)
        self.buildingName = try? c.decode(String.self, forKey: .buildingName)
        self.freeWashers = try? c.decode(Int.self, forKey: .freeWashers)
        self.totalWashers = try? c.decode(Int.self, forKey: .totalWashers)
        self.freeDryers = try? c.decode(Int.self, forKey: .freeDryers)
        self.totalDryers = try? c.decode(Int.self, forKey: .totalDryers)
        self.soonestFreeMinutes = try? c.decode(Int.self, forKey: .soonestFreeMinutes)
    }

    var hasSyncedData: Bool {
        let fetched = (fetchedAtMs ?? 0) > 0
        let available = (source?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "") != "unavailable"
        return (fetched && available) || (totalWashers ?? 0) > 0 || (totalDryers ?? 0) > 0
    }

    var effectiveStaleSec: Int {
        staleAfterSec ?? 900
    }

    func staleDate(fallbackGeneratedAtMs: Int64?) -> Date? {
        ThudoFreshness.staleDate(fetchedAtMs: fetchedAtMs ?? fallbackGeneratedAtMs, staleAfterSec: effectiveStaleSec)
    }

    func isStale(at now: Date, fallbackGeneratedAtMs: Int64?) -> Bool {
        ThudoFreshness.isStale(at: now, fetchedAtMs: fetchedAtMs ?? fallbackGeneratedAtMs, staleAfterSec: effectiveStaleSec)
    }

    func estimatedSoonestFreeDate(fallbackGeneratedAtMs: Int64?) -> Date? {
        guard let mins = soonestFreeMinutes, mins > 0, let baseMs = fetchedAtMs ?? fallbackGeneratedAtMs, baseMs > 0 else {
            return nil
        }
        return Date(timeIntervalSince1970: TimeInterval(baseMs) / 1000.0).addingTimeInterval(TimeInterval(mins * 60))
    }
}

struct TunetSection: Decodable {
    let fetchedAtMs: Int64?
    let staleAfterSec: Int?
    let source: String?
    let usedGb: Double?
    let freeQuotaGb: Double?
    let balanceYuan: Double?
    let onlineDevices: Int?

    enum CodingKeys: String, CodingKey {
        case fetchedAtMs
        case staleAfterSec
        case source
        case usedGb
        case freeQuotaGb
        case balanceYuan
        case onlineDevices
    }

    init(
        fetchedAtMs: Int64?,
        staleAfterSec: Int? = 3600,
        source: String? = nil,
        usedGb: Double? = nil,
        freeQuotaGb: Double? = nil,
        balanceYuan: Double? = nil,
        onlineDevices: Int? = nil
    ) {
        self.fetchedAtMs = fetchedAtMs
        self.staleAfterSec = staleAfterSec
        self.source = source
        self.usedGb = usedGb
        self.freeQuotaGb = freeQuotaGb
        self.balanceYuan = balanceYuan
        self.onlineDevices = onlineDevices
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.fetchedAtMs = try? c.decode(Int64.self, forKey: .fetchedAtMs)
        self.staleAfterSec = (try? c.decode(Int.self, forKey: .staleAfterSec)) ?? 3600
        self.source = try? c.decode(String.self, forKey: .source)
        self.usedGb = ThudoDecodeHelper.decodeFlexibleDouble(from: c, forKey: .usedGb)
        self.freeQuotaGb = ThudoDecodeHelper.decodeFlexibleDouble(from: c, forKey: .freeQuotaGb)
        self.balanceYuan = ThudoDecodeHelper.decodeFlexibleDouble(from: c, forKey: .balanceYuan)
        self.onlineDevices = try? c.decode(Int.self, forKey: .onlineDevices)
    }

    var hasSyncedData: Bool {
        let fetched = (fetchedAtMs ?? 0) > 0
        let available = (source?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "") != "unavailable"
        return (fetched && available) || usedGb != nil || balanceYuan != nil || onlineDevices != nil
    }

    var effectiveQuotaGb: Double? {
        guard let q = freeQuotaGb, q > 0 else { return nil }
        return q
    }

    var usageRatio: Double? {
        guard let used = usedGb, let quota = effectiveQuotaGb else { return nil }
        return max(0, used / quota)
    }

    var isOverQuota: Bool {
        guard let used = usedGb, let quota = effectiveQuotaGb else { return false }
        return used > quota
    }

    var formattedUsed: String {
        guard let used = usedGb else { return "--" }
        return String(format: "%.1f GB", used)
    }

    var formattedQuota: String? {
        guard let q = effectiveQuotaGb else { return nil }
        if abs(q.rounded() - q) < 0.05 {
            return String(format: "%.0f GB", q)
        }
        return String(format: "%.1f GB", q)
    }

    func formattedBalance(hideSensitive: Bool) -> String {
        guard let bal = balanceYuan else { return "--" }
        if hideSensitive { return "¥••••" }
        return String(format: "¥%.2f", bal)
    }

    func staleDate(fallbackGeneratedAtMs: Int64?) -> Date? {
        ThudoFreshness.staleDate(fetchedAtMs: fetchedAtMs ?? fallbackGeneratedAtMs, staleAfterSec: staleAfterSec ?? 3600)
    }

    func isStale(at now: Date, fallbackGeneratedAtMs: Int64?) -> Bool {
        ThudoFreshness.isStale(at: now, fetchedAtMs: fetchedAtMs ?? fallbackGeneratedAtMs, staleAfterSec: staleAfterSec ?? 3600)
    }
}

struct LearnUpdatesSection: Decodable {
    let fetchedAtMs: Int64?
    let staleAfterSec: Int?
    let source: String?
    let unreadCount: Int?
    let items: [LearnUpdateItem]

    enum CodingKeys: String, CodingKey {
        case fetchedAtMs
        case staleAfterSec
        case source
        case unreadCount
        case items
    }

    init(
        fetchedAtMs: Int64?,
        staleAfterSec: Int? = 7200,
        source: String? = nil,
        unreadCount: Int? = nil,
        items: [LearnUpdateItem] = []
    ) {
        self.fetchedAtMs = fetchedAtMs
        self.staleAfterSec = staleAfterSec
        self.source = source
        self.unreadCount = unreadCount
        self.items = items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.fetchedAtMs = try? c.decode(Int64.self, forKey: .fetchedAtMs)
        self.staleAfterSec = (try? c.decode(Int.self, forKey: .staleAfterSec)) ?? 7200
        self.source = try? c.decode(String.self, forKey: .source)
        self.unreadCount = try? c.decode(Int.self, forKey: .unreadCount)
        self.items = (try? c.decode([LearnUpdateItem].self, forKey: .items)) ?? []
    }

    var hasSyncedData: Bool {
        let fetched = (fetchedAtMs ?? 0) > 0
        let available = (source?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "") != "unavailable"
        return (fetched && available) || !items.isEmpty
    }

    var sortedItems: [LearnUpdateItem] {
        items.sorted { ($0.publishedAtMs ?? 0) > ($1.publishedAtMs ?? 0) }
    }

    var resolvedUnreadCount: Int {
        if let count = unreadCount { return max(0, count) }
        return items.count
    }

    func staleDate(fallbackGeneratedAtMs: Int64?) -> Date? {
        ThudoFreshness.staleDate(fetchedAtMs: fetchedAtMs ?? fallbackGeneratedAtMs, staleAfterSec: staleAfterSec ?? 7200)
    }

    func isStale(at now: Date, fallbackGeneratedAtMs: Int64?) -> Bool {
        ThudoFreshness.isStale(at: now, fetchedAtMs: fetchedAtMs ?? fallbackGeneratedAtMs, staleAfterSec: staleAfterSec ?? 7200)
    }
}

struct LearnUpdateItem: Decodable, Identifiable {
    let id: String
    let courseName: String
    let title: String
    let kind: String
    let publishedAtMs: Int64?

    enum CodingKeys: String, CodingKey {
        case id, courseName, title, kind, publishedAtMs
    }

    init(id: String, courseName: String, title: String, kind: String, publishedAtMs: Int64?) {
        self.id = id
        self.courseName = courseName
        self.title = title
        self.kind = kind
        self.publishedAtMs = publishedAtMs
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.courseName = (try? c.decode(String.self, forKey: .courseName)) ?? ""
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.kind = (try? c.decode(String.self, forKey: .kind)) ?? "notice"
        self.publishedAtMs = try? c.decode(Int64.self, forKey: .publishedAtMs)
        self.id = (try? c.decode(String.self, forKey: .id)) ?? "\(self.courseName)-\(self.title)-\(self.publishedAtMs ?? 0)"
    }

    var publishedDate: Date? {
        guard let ms = publishedAtMs, ms > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(ms) / 1000.0)
    }

    var kindLabel: String {
        switch kind.lowercased() {
        case "homework", "assignment", "ddl": return "作业"
        case "file", "courseware", "document": return "课件"
        case "discussion", "forum": return "讨论"
        case "grade", "score": return "成绩"
        default: return "公告"
        }
    }

    var kindSymbol: String {
        switch kind.lowercased() {
        case "homework", "assignment", "ddl": return "doc.badge.clock"
        case "file", "courseware", "document": return "folder.fill"
        case "discussion", "forum": return "bubble.left.and.bubble.right.fill"
        case "grade", "score": return "star.fill"
        default: return "megaphone.fill"
        }
    }
}

// MARK: - Decode, Freshness & Formatting Helpers

enum ThudoDecodeHelper {
    static func decodeFlexibleDouble<K: CodingKey>(
        from container: KeyedDecodingContainer<K>,
        forKey key: K
    ) -> Double? {
        if let value = try? container.decode(Double.self, forKey: key) {
            return value
        }
        if let intValue = try? container.decode(Int.self, forKey: key) {
            return Double(intValue)
        }
        if let strValue = try? container.decode(String.self, forKey: key) {
            let cleaned = strValue
                .replacingOccurrences(of: "¥", with: "")
                .replacingOccurrences(of: "元", with: "")
                .replacingOccurrences(of: "度", with: "")
                .replacingOccurrences(of: "kWh", with: "")
                .replacingOccurrences(of: "GB", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return Double(cleaned)
        }
        return nil
    }
}

enum ThudoCampusClock {
    static let timeZone: TimeZone =
        TimeZone(identifier: "Asia/Shanghai") ?? TimeZone(secondsFromGMT: 8 * 3600) ?? .current

    static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        cal.locale = Locale(identifier: "zh_CN")
        return cal
    }()
}

enum ThudoFreshness {
    static func staleDate(fetchedAtMs: Int64?, staleAfterSec: Int?) -> Date? {
        guard let fetchedMs = fetchedAtMs, fetchedMs > 0, let ttl = staleAfterSec, ttl > 0 else {
            return nil
        }
        let fetchedDate = Date(timeIntervalSince1970: TimeInterval(fetchedMs) / 1000.0)
        return fetchedDate.addingTimeInterval(TimeInterval(ttl))
    }

    static func isStale(at now: Date, fetchedAtMs: Int64?, staleAfterSec: Int?) -> Bool {
        guard let expiry = staleDate(fetchedAtMs: fetchedAtMs, staleAfterSec: staleAfterSec) else {
            return false
        }
        return now >= expiry
    }

    static func syncTimestampLabel(fetchedAtMs: Int64?, fallbackGeneratedAtMs: Int64?) -> String? {
        let resolvedMs = (fetchedAtMs ?? 0) > 0 ? fetchedAtMs : fallbackGeneratedAtMs
        guard let ms = resolvedMs, ms > 0 else { return nil }
        let date = Date(timeIntervalSince1970: TimeInterval(ms) / 1000.0)
        return ThudoDateFmt.hhmm(date)
    }
}

enum ThudoDateFmt {
    private static let hhmmFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        f.locale = Locale(identifier: "zh_CN")
        f.timeZone = ThudoCampusClock.timeZone
        return f
    }()

    private static let mdFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "M/d"
        f.locale = Locale(identifier: "zh_CN")
        f.timeZone = ThudoCampusClock.timeZone
        return f
    }()

    private static let mdHhmmFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "M/d HH:mm"
        f.locale = Locale(identifier: "zh_CN")
        f.timeZone = ThudoCampusClock.timeZone
        return f
    }()

    static func hhmm(_ date: Date) -> String {
        hhmmFormatter.string(from: date)
    }

    static func md(_ date: Date) -> String {
        mdFormatter.string(from: date)
    }

    static func mdHhmm(_ date: Date) -> String {
        mdHhmmFormatter.string(from: date)
    }

    static func compactRelative(from date: Date, to now: Date) -> String {
        let diff = max(0, Int(now.timeIntervalSince(date)))
        if diff < 60 { return "刚刚" }
        if diff < 3600 { return "\(diff / 60)m前" }
        if diff < 86400 { return "\(diff / 3600)h前" }
        return md(date)
    }

    /// Compact duration using `m` / `h` / `d` / `天` without verbose locale units (`hr`, `min`, `sec`):
    /// - `< 60s`       -> `<1m`
    /// - `1m ..< 60m`  -> `45m`
    /// - `1h ..< 24h`  -> `2h50m` (or `2h` when minutes == 0)
    /// - `24h ..< 72h` -> `1d4h`  (or `2d` when hours == 0)
    /// - `>= 72h`      -> `3天`
    static func compactDuration(_ seconds: TimeInterval) -> String {
        let clamped = max(0, seconds)
        if clamped < 60 {
            return "<1m"
        }
        let totalMinutes = Int(ceil(clamped / 60.0))
        if totalMinutes < 60 {
            return "\(totalMinutes)m"
        }
        let totalHours = totalMinutes / 60
        let remMinutes = totalMinutes % 60
        if totalHours < 24 {
            return remMinutes == 0 ? "\(totalHours)h" : "\(totalHours)h\(remMinutes)m"
        }
        let days = totalHours / 24
        let remHours = totalHours % 24
        if totalHours < 72 {
            return remHours == 0 ? "\(days)d" : "\(days)d\(remHours)h"
        }
        return "\(days)天"
    }

    /// Formats a future countdown from `now` to `targetDate` with semantic prefix/suffix.
    /// Uses `imminentLabel` (e.g. "即将开始", "即将下课") when less than 60 seconds remain.
    static func countdown(
        to targetDate: Date,
        from now: Date,
        prefix: String = "",
        suffix: String = "",
        imminentLabel: String? = nil
    ) -> String {
        let remaining = targetDate.timeIntervalSince(now)
        if remaining <= 0 {
            return imminentLabel ?? "0m"
        }
        if remaining < 60, let imminent = imminentLabel {
            return imminent
        }
        return "\(prefix)\(compactDuration(remaining))\(suffix)"
    }
}

// MARK: - Snapshot Loader & Schedule Query Helpers

enum ThudoSnapshotStore {
    static func load() -> ThudoWidgetSnapshot? {
        #if os(macOS)
        let fileSnapshot = loadFromMacOsSharedFile()
        let defaultsSnapshot = loadFromAppGroupDefaults()
        if let fileSnapshot, let defaultsSnapshot {
            let fileSignedOut = fileSnapshot.authState == .signedOut
            let defaultsSignedOut = defaultsSnapshot.authState == .signedOut
            if fileSignedOut && defaultsSignedOut {
                return (defaultsSnapshot.generatedAtMs ?? 0) > (fileSnapshot.generatedAtMs ?? 0)
                    ? defaultsSnapshot
                    : fileSnapshot
            }
            if fileSignedOut { return fileSnapshot }
            if defaultsSignedOut { return defaultsSnapshot }
            return (defaultsSnapshot.generatedAtMs ?? 0) > (fileSnapshot.generatedAtMs ?? 0)
                ? defaultsSnapshot
                : fileSnapshot
        }
        return fileSnapshot ?? defaultsSnapshot
        #else
        return loadFromAppGroupDefaults()
        #endif
    }

    private static func loadFromAppGroupDefaults() -> ThudoWidgetSnapshot? {
        guard let defaults = UserDefaults(suiteName: ThudoWidgetConfig.appGroupId) else {
            return nil
        }
        let rawData: Data?
        if let jsonString = defaults.string(forKey: ThudoWidgetConfig.snapshotKey),
           !jsonString.isEmpty {
            rawData = jsonString.data(using: .utf8)
        } else {
            rawData = defaults.data(forKey: ThudoWidgetConfig.snapshotKey)
        }
        guard let data = rawData else { return nil }
        return try? JSONDecoder().decode(ThudoWidgetSnapshot.self, from: data)
    }

    #if os(macOS)
    private static let macOsSnapshotRelativePath =
        "Library/Application Support/io.github.canxin121.thudo/widget/\(ThudoWidgetConfig.snapshotKey).json"

    private static func realUserHomeDirectory() -> String {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            let path = String(cString: dir)
            if !path.isEmpty {
                return path
            }
        }
        let envHome = NSHomeDirectory()
        if let range = envHome.range(of: "/Library/Containers/") {
            let prefix = String(envHome[..<range.lowerBound])
            if !prefix.isEmpty {
                return prefix
            }
        }
        return envHome
    }

    private static func loadFromMacOsSharedFile() -> ThudoWidgetSnapshot? {
        let url = URL(fileURLWithPath: realUserHomeDirectory(), isDirectory: true)
            .appendingPathComponent(macOsSnapshotRelativePath, isDirectory: false)
        guard let data = try? Data(contentsOf: url), !data.isEmpty else {
            return nil
        }
        return try? JSONDecoder().decode(ThudoWidgetSnapshot.self, from: data)
    }
    #endif

    /// Rich preview snapshot for Widget Gallery and Xcode Previews.
    static func previewSnapshot(reference now: Date = Date()) -> ThudoWidgetSnapshot {
        let nowMs = Int64(now.timeIntervalSince1970 * 1000)
        let minMs: Int64 = 60_000
        let hourMs: Int64 = 3_600_000
        let dayMs: Int64 = 86_400_000

        let events: [ScheduleEvent] = [
            ScheduleEvent(
                id: "preview-1",
                title: "高等微积分(1)",
                location: "六教 6A201",
                kind: "course",
                startsAtMs: nowMs + 22 * minMs,
                endsAtMs: nowMs + 117 * minMs,
                startLabel: ThudoDateFmt.hhmm(now.addingTimeInterval(22 * 60)),
                endLabel: ThudoDateFmt.hhmm(now.addingTimeInterval(117 * 60)),
                accentHex: "#6A1B7A"
            ),
            ScheduleEvent(
                id: "preview-2",
                title: "数据结构与算法",
                location: "三教 3200",
                kind: "course",
                startsAtMs: nowMs + 3 * hourMs,
                endsAtMs: nowMs + 4 * hourMs + 35 * minMs,
                startLabel: ThudoDateFmt.hhmm(now.addingTimeInterval(3 * 3600)),
                endLabel: ThudoDateFmt.hhmm(now.addingTimeInterval(4 * 3600 + 35 * 60)),
                accentHex: "#187A55"
            ),
            ScheduleEvent(
                id: "preview-3",
                title: "线性代数习题课",
                location: "四教 4104",
                kind: "course",
                startsAtMs: nowMs + 6 * hourMs,
                endsAtMs: nowMs + 7 * hourMs + 35 * minMs,
                startLabel: ThudoDateFmt.hhmm(now.addingTimeInterval(6 * 3600)),
                endLabel: ThudoDateFmt.hhmm(now.addingTimeInterval(7 * 3600 + 35 * 60)),
                accentHex: "#9A5F00"
            ),
            ScheduleEvent(
                id: "preview-exam-1",
                title: "数据结构期末考试",
                location: "六教 6C300",
                kind: "exam",
                startsAtMs: nowMs + 4 * dayMs + 2 * hourMs,
                endsAtMs: nowMs + 4 * dayMs + 4 * hourMs,
                startLabel: "08:30",
                endLabel: "10:30",
                accentHex: "#B3261E"
            ),
            ScheduleEvent(
                id: "preview-exam-2",
                title: "高等微积分期末",
                location: "四教 4201",
                kind: "exam",
                startsAtMs: nowMs + 8 * dayMs + 5 * hourMs,
                endsAtMs: nowMs + 8 * dayMs + 7 * hourMs,
                startLabel: "14:00",
                endLabel: "16:00",
                accentHex: "#6A1B7A"
            )
        ]

        let todos: [TodoItem] = [
            TodoItem(
                title: "Lab 3: 最小生成树实验报告",
                dueLabel: "今晚 23:59",
                dueAtMs: nowMs + 5 * hourMs + 20 * minMs,
                description: "数据结构 · 网络学堂",
                isCompleted: false
            ),
            TodoItem(
                title: "第七章课后习题提交",
                dueLabel: "明天 18:00",
                dueAtMs: nowMs + 28 * hourMs,
                description: "高等微积分 · 网络学堂",
                isCompleted: false
            ),
            TodoItem(
                title: "近代史文献阅读笔记",
                dueLabel: "周五 22:00",
                dueAtMs: nowMs + 74 * hourMs,
                description: "中国近现代史纲要",
                isCompleted: false
            )
        ]

        let booking = LibraryBooking(
            title: "李文正馆 3F 南区 318",
            status: "待签到",
            startsAtMs: nowMs + 15 * minMs,
            endsAtMs: nowMs + 3 * hourMs,
            checkInDeadlineMs: nowMs + 35 * minMs
        )

        let learnItems: [LearnUpdateItem] = [
            LearnUpdateItem(
                id: "learn-1",
                courseName: "数据结构与算法",
                title: "期末复习提纲与往年真题已上传",
                kind: "file",
                publishedAtMs: nowMs - 35 * minMs
            ),
            LearnUpdateItem(
                id: "learn-2",
                courseName: "高等微积分(1)",
                title: "第 14 周答疑时间地点调整通知",
                kind: "notice",
                publishedAtMs: nowMs - 3 * hourMs
            ),
            LearnUpdateItem(
                id: "learn-3",
                courseName: "计算机系统概论",
                title: "Lab 4 评分标准与提交说明",
                kind: "homework",
                publishedAtMs: nowMs - 9 * hourMs
            ),
            LearnUpdateItem(
                id: "learn-4",
                courseName: "线性代数",
                title: "期中测验成绩已公布",
                kind: "grade",
                publishedAtMs: nowMs - 26 * hourMs
            )
        ]

        return ThudoWidgetSnapshot(
            version: 1,
            generatedAtMs: nowMs,
            authState: .authenticated,
            accountLabel: "清华学生",
            semesterLabel: "2026-2027 秋",
            currentWeek: 14,
            weekCount: 16,
            semesterFirstDayMs: nowMs - 93 * dayMs,
            semesterLastDayMs: nowMs + 18 * dayMs,
            config: .default,
            schedule: ScheduleSection(
                fetchedAtMs: nowMs,
                staleAfterSec: 7200,
                source: "preview",
                events: events
            ),
            todos: TodoSection(
                fetchedAtMs: nowMs,
                staleAfterSec: 3600,
                source: "preview",
                pendingCount: 5,
                items: todos
            ),
            campusStatus: CampusStatusSection(
                fetchedAtMs: nowMs,
                staleAfterSec: 3600,
                campusCardBalance: 128.50,
                campusCardBalanceNum: 128.50,
                campusCardUpdatedAtMs: nowMs,
                electricityRemain: 42.6,
                electricityRemainNum: 42.6,
                electricityLow: false,
                electricityUpdatedAtMs: nowMs,
                libraryBooking: booking,
                thosPendingCount: 2,
                thosUpdatedAtMs: nowMs
            ),
            laundry: LaundrySection(
                fetchedAtMs: nowMs,
                staleAfterSec: 900,
                source: "preview",
                buildingName: "紫荆 10 号楼",
                freeWashers: 3,
                totalWashers: 8,
                freeDryers: 2,
                totalDryers: 4,
                soonestFreeMinutes: 12
            ),
            tunet: TunetSection(
                fetchedAtMs: nowMs,
                staleAfterSec: 3600,
                source: "preview",
                usedGb: 31.4,
                freeQuotaGb: 50.0,
                balanceYuan: 45.80,
                onlineDevices: 2
            ),
            learnUpdates: LearnUpdatesSection(
                fetchedAtMs: nowMs,
                staleAfterSec: 7200,
                source: "preview",
                unreadCount: 4,
                items: learnItems
            )
        )
    }
}

extension ScheduleSection {
    /// Returns events happening on the same calendar day as `date`, ordered by start time.
    func events(onDay date: Date, calendar: Calendar = ThudoCampusClock.calendar) -> [ScheduleEvent] {
        let dayStart = calendar.startOfDay(for: date)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else {
            return events.sorted { $0.startsAtMs < $1.startsAtMs }
        }
        return events
            .filter { $0.endDate > dayStart && $0.startDate < dayEnd }
            .sorted { $0.startsAtMs < $1.startsAtMs }
    }

    /// Returns events happening tomorrow relative to `now`.
    func tomorrowEvents(from now: Date, calendar: Calendar = ThudoCampusClock.calendar) -> [ScheduleEvent] {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) else { return [] }
        return events(onDay: tomorrow, calendar: calendar)
    }

    /// Returns the currently ongoing event, today's next upcoming event, or (when
    /// `allowTomorrowFallback` is true) tomorrow's first event. Never mislabels
    /// distant future exams/events beyond tomorrow as "明日首节".
    func spotlightEvent(
        at now: Date,
        allowTomorrowFallback: Bool = true,
        calendar: Calendar = ThudoCampusClock.calendar
    ) -> (event: ScheduleEvent, isOngoing: Bool, isToday: Bool)? {
        let sorted = events.sorted { $0.startsAtMs < $1.startsAtMs }
        if let ongoing = sorted.first(where: { $0.isOngoing(at: now) }) {
            return (ongoing, true, true)
        }
        let todayUpcoming = events(onDay: now, calendar: calendar).filter { $0.isUpcoming(at: now) }
        if let nextToday = todayUpcoming.first {
            return (nextToday, false, true)
        }
        if allowTomorrowFallback {
            let tomorrow = tomorrowEvents(from: now, calendar: calendar)
            if let firstTomorrow = tomorrow.first {
                return (firstTomorrow, false, false)
            }
        }
        return nil
    }

    /// Upcoming events on the same day after `excludingId`.
    func remainingTodayEvents(at now: Date, excludingId: String?, calendar: Calendar = ThudoCampusClock.calendar) -> [ScheduleEvent] {
        events(onDay: now, calendar: calendar)
            .filter { $0.endDate > now && $0.id != excludingId }
    }
}

// MARK: - Smart Time-Evolution Timeline Builder

struct ThudoWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: ThudoWidgetSnapshot?
    let isPlaceholder: Bool
}

enum ThudoTimelineScope {
    case schedule
    case todos
    case campusStatus
    case overview
    case exams
    case termProgress
    case laundry
    case tunet
    case learnUpdates
    case quickLaunch
}

enum ThudoTimelineBuilder {
    static func buildTimeline(
        for scope: ThudoTimelineScope,
        snapshot: ThudoWidgetSnapshot?,
        now: Date = Date()
    ) -> Timeline<ThudoWidgetEntry> {
        guard let snapshot = snapshot else {
            let entry = ThudoWidgetEntry(date: now, snapshot: nil, isPlaceholder: false)
            let reload = now.addingTimeInterval(30 * 60)
            return Timeline(entries: [entry], policy: .after(reload))
        }

        let config = snapshot.config
        let horizon24h = now.addingTimeInterval(24 * 3600)
        let horizon36h = now.addingTimeInterval(36 * 3600)
        let cal = ThudoCampusClock.calendar
        var candidateDates: [Date] = [now]

        // 1. Next midnight (00:00:05) so daily schedule, exam day counts, and term progress self-evolve locally.
        if let tomorrowStart = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) {
            let midnightTick = tomorrowStart.addingTimeInterval(5)
            if midnightTick > now && midnightTick <= horizon36h {
                candidateDates.append(midnightTick)
            }
        }

        // For TermProgress, emit local midnight entries for the next 7 days so it evolves 100% offline.
        if scope == .termProgress {
            for dayOffset in 1...7 {
                if let futureDay = cal.date(byAdding: .day, value: dayOffset, to: cal.startOfDay(for: now)) {
                    let tick = futureDay.addingTimeInterval(5)
                    if tick > now {
                        candidateDates.append(tick)
                    }
                }
            }
        }

        // 2. Schedule course & exam start/end transitions.
        if (scope == .schedule || scope == .overview || scope == .exams), let schedule = snapshot.schedule {
            for event in schedule.events {
                let horizon = event.isExam ? horizon36h : horizon24h
                if scope == .exams && !event.isExam { continue }
                if event.startDate > now && event.startDate <= horizon {
                    candidateDates.append(event.startDate)
                }
                if event.endDate > now && event.endDate <= horizon {
                    candidateDates.append(event.endDate.addingTimeInterval(1))
                }
            }
            if let staleAt = schedule.staleDate(fallbackGeneratedAtMs: snapshot.generatedAtMs),
               staleAt > now && staleAt <= horizon24h {
                candidateDates.append(staleAt)
            }
        }

        // 3. Todo DDL due dates and custom `ddlUrgentHours` warning threshold crossings.
        if (scope == .todos || scope == .overview), let todos = snapshot.todos {
            let urgentSec = TimeInterval(max(1, config.ddlUrgentHours)) * 3600
            for item in todos.activeItems {
                guard let due = item.dueDate else { continue }
                if due > now && due <= horizon36h {
                    candidateDates.append(due.addingTimeInterval(1))
                }
                let warnCrossing = due.addingTimeInterval(-urgentSec)
                if warnCrossing > now && warnCrossing <= horizon36h {
                    candidateDates.append(warnCrossing)
                }
            }
            if let staleAt = todos.staleDate(fallbackGeneratedAtMs: snapshot.generatedAtMs),
               staleAt > now && staleAt <= horizon24h {
                candidateDates.append(staleAt)
            }
        }

        // 4. Campus status library booking start / check-in deadline / end + stale.
        if (scope == .campusStatus || scope == .overview), let campus = snapshot.campusStatus {
            if let booking = campus.libraryBooking {
                for tick in [booking.startDate, booking.checkInDeadlineDate, booking.endDate].compactMap({ $0 }) {
                    if tick > now && tick <= horizon36h {
                        candidateDates.append(tick.addingTimeInterval(1))
                    }
                }
            }
            if let staleAt = campus.staleDate(fallbackGeneratedAtMs: snapshot.generatedAtMs),
               staleAt > now && staleAt <= horizon24h {
                candidateDates.append(staleAt)
            }
        }

        // 5. Laundry 15-minute short TTL expiry & soonest free tick.
        if (scope == .laundry || scope == .campusStatus), let laundry = snapshot.laundry {
            if let staleAt = laundry.staleDate(fallbackGeneratedAtMs: snapshot.generatedAtMs),
               staleAt > now && staleAt <= horizon24h {
                candidateDates.append(staleAt)
            }
            if let soonestAt = laundry.estimatedSoonestFreeDate(fallbackGeneratedAtMs: snapshot.generatedAtMs),
               soonestAt > now && soonestAt <= horizon24h {
                candidateDates.append(soonestAt)
            }
        }

        // 6. TUNet stale expiry.
        if (scope == .tunet || scope == .campusStatus), let tunet = snapshot.tunet {
            if let staleAt = tunet.staleDate(fallbackGeneratedAtMs: snapshot.generatedAtMs),
               staleAt > now && staleAt <= horizon24h {
                candidateDates.append(staleAt)
            }
        }

        // 7. Learn Updates stale expiry.
        if scope == .learnUpdates, let learn = snapshot.learnUpdates {
            if let staleAt = learn.staleDate(fallbackGeneratedAtMs: snapshot.generatedAtMs),
               staleAt > now && staleAt <= horizon24h {
                candidateDates.append(staleAt)
            }
        }

        // 8. Minute / half-hour cadence ticks so compact countdowns (`2h50m后`, `剩40m`, etc.)
        // advance smoothly without relying on locale-dependent `Text(_:style:.relative)`.
        let cadence = countdownCadence(for: scope, snapshot: snapshot, now: now)
        let domainMilestones = candidateDates
        var periodicTicks: [Date] = []
        switch cadence {
        case .minute(let minuteHorizon):
            let nextMinuteEpoch = floor(now.timeIntervalSince1970 / 60.0) * 60.0 + 60.5
            for minuteOffset in 0..<minuteHorizon {
                periodicTicks.append(Date(timeIntervalSince1970: nextMinuteEpoch + Double(minuteOffset * 60)))
            }
            if minuteHorizon >= 30 {
                // Graceful fallback ticks if OS delays the 30-minute reload.
                for m in stride(from: 35, through: 60, by: 5) {
                    periodicTicks.append(Date(timeIntervalSince1970: nextMinuteEpoch + Double((m - 1) * 60)))
                }
                for m in stride(from: 75, through: 120, by: 15) {
                    periodicTicks.append(Date(timeIntervalSince1970: nextMinuteEpoch + Double((m - 1) * 60)))
                }
            }
        case .halfHour:
            let nextHalfHourEpoch = floor(now.timeIntervalSince1970 / 1800.0) * 1800.0 + 1800.5
            for step in 0..<12 {
                periodicTicks.append(Date(timeIntervalSince1970: nextHalfHourEpoch + Double(step * 1800)))
            }
        case .none:
            break
        }

        // Preserve exact domain milestones unconditionally; drop periodic ticks that sit
        // within 15 seconds of a domain milestone so transitions fire on the exact second.
        var mergedDates: [Date] = []
        for date in domainMilestones.sorted() {
            if let last = mergedDates.last, date.timeIntervalSince(last) < 10 {
                continue
            }
            mergedDates.append(date)
        }
        let filteredPeriodic = periodicTicks.filter { tick in
            tick > now && !mergedDates.contains { abs($0.timeIntervalSince(tick)) < 15 }
        }
        let periodicBudget = max(0, 64 - mergedDates.count)
        let uniqueDates = (mergedDates + Array(filteredPeriodic.prefix(periodicBudget))).sorted()

        let entries = uniqueDates.map { date in
            ThudoWidgetEntry(date: date, snapshot: snapshot, isPlaceholder: false)
        }

        // Reload policy tailored by scope.
        let defaultInterval: TimeInterval
        switch scope {
        case .laundry:
            defaultInterval = 15 * 60
        case .termProgress, .quickLaunch:
            defaultInterval = 6 * 3600
        default:
            defaultInterval = 30 * 60
        }

        var nextReload = now.addingTimeInterval(defaultInterval)
        let staleCandidates: [Date?] = [
            (scope == .schedule || scope == .overview || scope == .exams)
                ? snapshot.schedule?.staleDate(fallbackGeneratedAtMs: snapshot.generatedAtMs) : nil,
            (scope == .todos || scope == .overview)
                ? snapshot.todos?.staleDate(fallbackGeneratedAtMs: snapshot.generatedAtMs) : nil,
            (scope == .campusStatus || scope == .overview)
                ? snapshot.campusStatus?.staleDate(fallbackGeneratedAtMs: snapshot.generatedAtMs) : nil,
            (scope == .laundry || scope == .campusStatus)
                ? snapshot.laundry?.staleDate(fallbackGeneratedAtMs: snapshot.generatedAtMs) : nil,
            (scope == .tunet || scope == .campusStatus)
                ? snapshot.tunet?.staleDate(fallbackGeneratedAtMs: snapshot.generatedAtMs) : nil,
            (scope == .learnUpdates)
                ? snapshot.learnUpdates?.staleDate(fallbackGeneratedAtMs: snapshot.generatedAtMs) : nil
        ]
        let minReload = now.addingTimeInterval(5 * 60)
        for staleDate in staleCandidates.compactMap({ $0 }) {
            if staleDate > minReload && staleDate < nextReload {
                nextReload = staleDate
            }
        }

        return Timeline(entries: entries, policy: .after(nextReload))
    }

    private enum CountdownCadence {
        case none
        case halfHour
        case minute(horizonMinutes: Int)
    }

    private static func countdownCadence(
        for scope: ThudoTimelineScope,
        snapshot: ThudoWidgetSnapshot,
        now: Date
    ) -> CountdownCadence {
        let horizon24h = now.addingTimeInterval(24 * 3600)
        let horizon72h = now.addingTimeInterval(72 * 3600)

        var needsMinute = false
        var needsHalfHour = false

        if (scope == .schedule || scope == .overview),
           let schedule = snapshot.schedule,
           schedule.hasSyncedData,
           let sp = schedule.spotlightEvent(at: now, allowTomorrowFallback: snapshot.config.showTomorrowPreview) {
            let target = sp.isOngoing ? sp.event.endDate : sp.event.startDate
            if target > now && target <= horizon24h {
                needsMinute = true
            } else if target > now && target <= horizon72h {
                needsHalfHour = true
            }
        }

        if (scope == .todos || scope == .overview),
           let todos = snapshot.todos,
           todos.hasSyncedData {
            for item in todos.upcomingItems(at: now).prefix(6) {
                guard let due = item.dueDate else { continue }
                if due > now && due <= horizon24h {
                    needsMinute = true
                    break
                } else if due > now && due <= horizon72h {
                    needsHalfHour = true
                }
            }
        }

        if scope == .exams,
           let nextExam = snapshot.schedule?.upcomingExams(at: now).first {
            let target = nextExam.isOngoing(at: now) ? nextExam.endDate : nextExam.startDate
            if target > now && target <= horizon24h {
                needsMinute = true
            }
        }

        if scope == .campusStatus,
           let booking = snapshot.campusStatus?.libraryBooking,
           booking.isActive(at: now) {
            for target in [booking.checkInDeadlineDate, booking.startDate].compactMap({ $0 }) {
                if target > now && target <= horizon24h {
                    needsMinute = true
                    break
                }
            }
        }

        if scope == .laundry,
           let laundry = snapshot.laundry,
           laundry.hasSyncedData,
           (laundry.freeWashers ?? 0) == 0,
           let soonest = laundry.estimatedSoonestFreeDate(fallbackGeneratedAtMs: snapshot.generatedAtMs),
           soonest > now && soonest <= now.addingTimeInterval(6 * 3600) {
            return .minute(horizonMinutes: 15)
        }

        if needsMinute {
            return .minute(horizonMinutes: 30)
        }
        if needsHalfHour {
            return .halfHour
        }
        return .none
    }
}
