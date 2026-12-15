import Foundation
import SwiftUI

// MARK: - 日期工具（统一使用公历 yyyy-MM-dd，支持跨日自动刷新与调试日期）

enum DateUtil {
    static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "zh_CN")
        cal.timeZone = .current
        cal.firstWeekday = 2 // 周一作为每周第一天
        return cal
    }()

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = calendar
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// 获取今天日期字符串（支持命令行 `-debugToday 2026-12-14` 方便测试）
    static func todayString() -> String {
        if let debug = UserDefaults.standard.string(forKey: "debugToday"),
           parse(debug) != nil {
            return debug
        }
        return format(Date())
    }

    static func format(_ date: Date) -> String {
        formatter.string(from: date)
    }

    static func parse(_ dateStr: String) -> Date? {
        formatter.date(from: dateStr)
    }

    static func addDays(_ dateStr: String, _ delta: Int) -> String {
        guard let d = parse(dateStr),
              let next = calendar.date(byAdding: .day, value: delta, to: d) else {
            return dateStr
        }
        return format(next)
    }

    static func daysBetween(_ fromStr: String, _ toStr: String) -> Int {
        guard let d1 = parse(fromStr), let d2 = parse(toStr) else { return 0 }
        let s1 = calendar.startOfDay(for: d1)
        let s2 = calendar.startOfDay(for: d2)
        return calendar.dateComponents([.day], from: s1, to: s2).day ?? 0
    }

    /// 返回 ISO 星期几：1 = 周一 ... 7 = 周日
    static func isoWeekday(_ dateStr: String) -> Int {
        guard let d = parse(dateStr) else { return 1 }
        let wd = calendar.component(.weekday, from: d) // 1=周日, 2=周一 ... 7=周六
        return wd == 1 ? 7 : (wd - 1)
    }

    static func weekdayShort(_ isoWeekday: Int) -> String {
        let names = ["一", "二", "三", "四", "五", "六", "日"]
        let idx = max(1, min(7, isoWeekday)) - 1
        return names[idx]
    }

    static func yearMonth(_ dateStr: String) -> (year: Int, month: Int, day: Int) {
        guard let d = parse(dateStr) else { return (2026, 1, 1) }
        let comps = calendar.dateComponents([.year, .month, .day], from: d)
        return (comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }

    /// 例如 "12月14日 周一"
    static func displayShort(_ dateStr: String) -> String {
        let ym = yearMonth(dateStr)
        let wd = weekdayShort(isoWeekday(dateStr))
        return "\(ym.month)月\(ym.day)日 周\(wd)"
    }

    /// 带今天/明天/昨天前缀的友好展示
    static func displayFriendly(_ dateStr: String, today: String) -> String {
        let diff = daysBetween(today, dateStr)
        let base = displayShort(dateStr)
        switch diff {
        case 0: return "今天 · \(base)"
        case 1: return "明天 · \(base)"
        case -1: return "昨天 · \(base)"
        default:
            let todayYear = yearMonth(today).year
            let y = yearMonth(dateStr).year
            return y == todayYear ? base : "\(y)年\(base)"
        }
    }

    /// 获取给定日期所在周（周一到周日）的 7 个日期字符串
    static func weekDates(around dateStr: String) -> [String] {
        let wd = isoWeekday(dateStr) // 1..7
        let monday = addDays(dateStr, -(wd - 1))
        return (0..<7).map { addDays(monday, $0) }
    }

    /// 生成指定年月的月历网格（周一为首列，前置空白用 nil 表示）
    static func monthGrid(year: Int, month: Int) -> [String?] {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = 1
        guard let firstDay = calendar.date(from: comps),
              let range = calendar.range(of: .day, in: .month, for: firstDay) else {
            return []
        }
        let firstStr = format(firstDay)
        let leadingEmpty = isoWeekday(firstStr) - 1
        var cells: [String?] = Array(repeating: nil, count: leadingEmpty)
        for day in range {
            cells.append(String(format: "%04d-%02d-%02d", year, month, day))
        }
        while cells.count % 7 != 0 {
            cells.append(nil)
        }
        return cells
    }

    /// 生成闭区间内所有日期字符串
    static func dateRange(from startStr: String, to endStr: String) -> [String] {
        guard startStr <= endStr else { return [] }
        var result: [String] = []
        var cur = startStr
        var guardCount = 0
        while cur <= endStr && guardCount < 3660 {
            result.append(cur)
            cur = addDays(cur, 1)
            guardCount += 1
        }
        return result
    }
}

// MARK: - 深浅色外观模式

enum ThemeMode: String, Codable, CaseIterable, Identifiable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色模式"
        case .dark: return "深色模式"
        }
    }

    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.stars.fill"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var next: ThemeMode {
        switch self {
        case .system: return .light
        case .light: return .dark
        case .dark: return .system
        }
    }
}

// MARK: - 主题色与优先级

enum GoalColor: String, Codable, CaseIterable, Identifiable {
    case blue
    case indigo
    case emerald
    case orange
    case rose
    case purple
    case teal

    var id: String { rawValue }

    var name: String {
        switch self {
        case .blue: return "晴空蓝"
        case .indigo: return "靛青紫"
        case .emerald: return "翡翠绿"
        case .orange: return "暖阳橙"
        case .rose: return "珊瑚粉"
        case .purple: return "星云紫"
        case .teal: return "松石青"
        }
    }

    var swiftUIColor: Color {
        switch self {
        case .blue: return Color(red: 0.18, green: 0.52, blue: 0.96)
        case .indigo: return Color(red: 0.36, green: 0.38, blue: 0.92)
        case .emerald: return Color(red: 0.13, green: 0.72, blue: 0.48)
        case .orange: return Color(red: 0.95, green: 0.55, blue: 0.16)
        case .rose: return Color(red: 0.92, green: 0.32, blue: 0.48)
        case .purple: return Color(red: 0.62, green: 0.34, blue: 0.90)
        case .teal: return Color(red: 0.12, green: 0.66, blue: 0.72)
        }
    }
}

enum TaskPriority: String, Codable, CaseIterable, Identifiable {
    case high
    case normal
    case low

    var id: String { rawValue }

    var label: String {
        switch self {
        case .high: return "重要"
        case .normal: return "常规"
        case .low: return "轻量"
        }
    }

    var color: Color {
        switch self {
        case .high: return .red
        case .normal: return .blue
        case .low: return .secondary
        }
    }

    var sortWeight: Int {
        switch self {
        case .high: return 0
        case .normal: return 1
        case .low: return 2
        }
    }
}

// MARK: - 学习目标与里程碑（子目标）

enum GoalStatus: String, Codable, CaseIterable, Identifiable {
    case active = "active"
    case completed = "completed"
    case paused = "paused"
    case archived = "archived"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .active: return "进行中"
        case .completed: return "已完成"
        case .paused: return "已暂停"
        case .archived: return "已归档"
        }
    }

    var badgeColor: Color {
        switch self {
        case .active: return .blue
        case .completed: return .green
        case .paused: return .orange
        case .archived: return .secondary
        }
    }
}

/// 学习目标下的阶段子目标（里程碑），也支持设置达成次数
struct Milestone: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var targetCount: Int = 1
    var completedCount: Int = 0
    var unit: String = "次"
    var dueDate: String? = nil

    var isCompleted: Bool {
        completedCount >= max(1, targetCount)
    }

    var progressRatio: Double {
        let t = Double(max(1, targetCount))
        return min(1.0, Double(max(0, completedCount)) / t)
    }
}

/// 学习目标：包含里程碑拆解、目标学习次数、请假/休息额度参考，并与每日任务联动
struct LearningGoal: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var note: String = ""
    var icon: String = "graduationcap.fill"
    var color: GoalColor = .blue
    var startDate: String = DateUtil.todayString()
    var deadline: String? = nil
    /// 目标期望累计学习次数（0 表示仅根据里程碑计算进度）
    var expectedStudyCount: Int = 0
    /// 建议请假次数参考上限（0 表示不限）
    var maxLeaveCount: Int = 3
    /// 建议休息次数参考上限（0 表示不限）
    var maxRestCount: Int = 4
    var milestones: [Milestone] = []
    var status: GoalStatus = .active
    var createdAt: String = DateUtil.todayString()

    static let presetIcons: [String] = [
        "graduationcap.fill", "book.closed.fill", "brain.head.profile",
        "chevron.left.forwardslash.chevron.right", "character.book.closed.fill",
        "globe.asia.australia.fill", "chart.line.uptrend.xyaxis", "flame.fill",
        "pencil.and.outline", "desktopcomputer", "sparkles", "trophy.fill"
    ]
}

// MARK: - 每日任务与重复规则

enum RepeatKind: String, Codable, CaseIterable, Identifiable {
    case once = "once"
    case daily = "daily"
    case weekdays = "weekdays"
    case weekends = "weekends"
    case customWeekdays = "customWeekdays"
    case intervalDays = "intervalDays"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .once: return "仅当天"
        case .daily: return "每天"
        case .weekdays: return "工作日（周一至周五）"
        case .weekends: return "周末（周六、周日）"
        case .customWeekdays: return "每周指定星期"
        case .intervalDays: return "每隔 N 天"
        }
    }
}

struct TaskRepeatRule: Codable, Equatable {
    var kind: RepeatKind = .once
    /// 用于 customWeekdays：1=周一 ... 7=周日
    var weekdays: Set<Int> = []
    /// 用于 intervalDays：每隔几天（>=2）
    var interval: Int = 2

    var shortSummary: String {
        switch kind {
        case .once:
            return "单日"
        case .daily:
            return "每天"
        case .weekdays:
            return "工作日"
        case .weekends:
            return "周末"
        case .customWeekdays:
            let sorted = weekdays.sorted()
            if sorted.isEmpty { return "指定日" }
            return "周" + sorted.map { DateUtil.weekdayShort($0) }.joined(separator: "/")
        case .intervalDays:
            return "每\(max(2, interval))天"
        }
    }

    func matches(date: String, startDate: String, endDate: String?) -> Bool {
        if kind == .once {
            return date == startDate
        }
        if date < startDate { return false }
        if let end = endDate, !end.isEmpty, date > end { return false }

        switch kind {
        case .once:
            return date == startDate
        case .daily:
            return true
        case .weekdays:
            let wd = DateUtil.isoWeekday(date)
            return wd >= 1 && wd <= 5
        case .weekends:
            let wd = DateUtil.isoWeekday(date)
            return wd == 6 || wd == 7
        case .customWeekdays:
            let wd = DateUtil.isoWeekday(date)
            return weekdays.contains(wd)
        case .intervalDays:
            let step = max(2, interval)
            let diff = DateUtil.daysBetween(startDate, date)
            return diff >= 0 && diff % step == 0
        }
    }
}

/// 重复任务在某一天单独修改或删除的覆盖记录
struct TaskDayOverride: Codable, Equatable {
    var title: String? = nil
    var targetCount: Int? = nil
    var unit: String? = nil
    var note: String? = nil
    var isDeleted: Bool = false
}

/// 每日任务模型：每一项都具备独立的目标达成次数（targetCount）与单位
struct DailyTask: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var note: String = ""
    /// 关联的学习目标 ID（可选）
    var goalID: UUID? = nil
    /// 关联的子目标 ID（可选，勾选时可同步给子目标计数）
    var milestoneID: UUID? = nil
    /// 当天该项需要达成的次数（1 ~ 99）
    var targetCount: Int = 1
    /// 计数单位（次 / 组 / 篇 / 番茄 / 节）
    var unit: String = "次"
    var priority: TaskPriority = .normal
    /// 生效起始日期（单日任务即为任务所在日期）
    var startDate: String = DateUtil.todayString()
    /// 重复任务可选结束日期
    var endDate: String? = nil
    var repeatRule: TaskRepeatRule = TaskRepeatRule(kind: .once)
    /// 按日期存储的“仅改当天”覆盖
    var overrides: [String: TaskDayOverride] = [:]
    var createdAt: String = DateUtil.todayString()

    var isRecurring: Bool {
        repeatRule.kind != .once
    }

    static let commonUnits = ["次", "组", "篇", "节", "番茄", "小时", "页"]

    /// 判断任务在指定日期是否出现
    func isActive(on date: String) -> Bool {
        if overrides[date]?.isDeleted == true {
            return false
        }
        return repeatRule.matches(date: date, startDate: startDate, endDate: endDate)
    }

    func effectiveTitle(on date: String) -> String {
        overrides[date]?.title ?? title
    }

    func effectiveTargetCount(on date: String) -> Int {
        max(1, overrides[date]?.targetCount ?? targetCount)
    }

    func effectiveUnit(on date: String) -> String {
        let u = overrides[date]?.unit ?? unit
        return u.isEmpty ? "次" : u
    }

    func effectiveNote(on date: String) -> String {
        overrides[date]?.note ?? note
    }
}

/// 某一天某个任务的运行时展示快照
struct ResolvedDailyTask: Identifiable, Equatable {
    let task: DailyTask
    let date: String
    let title: String
    let note: String
    let targetCount: Int
    let completedCount: Int
    let unit: String

    var id: UUID { task.id }

    var isCompleted: Bool {
        completedCount >= targetCount
    }

    var progressRatio: Double {
        min(1.0, Double(max(0, completedCount)) / Double(max(1, targetCount)))
    }
}

// MARK: - 每日状态与打卡记录（达标 / 未达标 / 请假 / 休息 / 学习次数）

enum DayManualStatus: String, Codable, CaseIterable, Identifiable {
    case auto = "auto"
    case achieved = "achieved"
    case unachieved = "unachieved"
    case leave = "leave"
    case rest = "rest"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: return "自动判定"
        case .achieved: return "标记达标"
        case .unachieved: return "标记未达标"
        case .leave: return "请假"
        case .rest: return "休息"
        }
    }
}

enum DayEvaluatedStatus: String, Equatable {
    case achieved      // 达标
    case unachieved    // 未达标
    case leave         // 请假
    case rest          // 休息
    case inProgress    // 今日进行中
    case planned       // 未来计划中
    case empty         // 无任务安排

    var label: String {
        switch self {
        case .achieved: return "已达标"
        case .unachieved: return "未达标"
        case .leave: return "请假"
        case .rest: return "休息"
        case .inProgress: return "进行中"
        case .planned: return "待开始"
        case .empty: return "无任务"
        }
    }

    var shortBadge: String {
        switch self {
        case .achieved: return "达标"
        case .unachieved: return "未达"
        case .leave: return "请假"
        case .rest: return "休息"
        case .inProgress: return "进行"
        case .planned: return "计划"
        case .empty: return ""
        }
    }

    var icon: String {
        switch self {
        case .achieved: return "checkmark.seal.fill"
        case .unachieved: return "exclamationmark.triangle.fill"
        case .leave: return "person.badge.clock.fill"
        case .rest: return "cup.and.saucer.fill"
        case .inProgress: return "flame.circle.fill"
        case .planned: return "calendar.badge.clock"
        case .empty: return "circle.dotted"
        }
    }

    var color: Color {
        switch self {
        case .achieved: return Color(red: 0.13, green: 0.72, blue: 0.45)
        case .unachieved: return Color(red: 0.93, green: 0.32, blue: 0.32)
        case .leave: return Color(red: 0.62, green: 0.38, blue: 0.92)
        case .rest: return Color(red: 0.20, green: 0.60, blue: 0.94)
        case .inProgress: return Color(red: 0.95, green: 0.58, blue: 0.15)
        case .planned: return .secondary
        case .empty: return .secondary.opacity(0.45)
        }
    }
}

/// 每一天的实际执行记录（存储在本地 JSON）
struct DayRecord: Codable, Equatable {
    var date: String
    /// 任务 ID -> 当日已完成次数
    var taskCounts: [UUID: Int] = [:]
    /// 手动状态（请假 / 休息 / 手动覆盖达标状态）
    var manualStatus: DayManualStatus = .auto
    /// 请假原因、休息备注或每日复盘小结
    var note: String = ""
    /// 当日归属到特定目标的请假/休息关联（为空表示全局请假/休息，对所有活跃目标生效）
    var scopedGoalIDs: [UUID]? = nil
}

/// 某一天汇总后的统计快照
struct DaySummary: Equatable {
    let date: String
    let status: DayEvaluatedStatus
    let manualStatus: DayManualStatus
    let totalTaskItems: Int
    let completedTaskItems: Int
    /// 当日计划总次数（所有有效任务的 targetCount 之和）
    let targetTotalCount: Int
    /// 当日有效达成进度次数（每项封顶到 targetCount，用于算完成率）
    let cappedCompletedCount: Int
    /// 当日实际累计学习总次数（包含超额完成的所有次数）
    let studyCount: Int
    let note: String

    var completionRatio: Double {
        guard targetTotalCount > 0 else {
            return status == .achieved ? 1.0 : 0.0
        }
        return min(1.0, Double(cappedCompletedCount) / Double(targetTotalCount))
    }
}

/// 统计面板汇总指标（全局、月度或单个学习目标通用）
struct StatsOverview: Equatable {
    /// 累计学习次数（完成任务的次数总和）
    var totalStudyCount: Int = 0
    /// 有学习行为的天数
    var activeStudyDays: Int = 0
    /// 达标次数（达标天数）
    var achievedCount: Int = 0
    /// 未达标次数（未达标天数）
    var unachievedCount: Int = 0
    /// 请假次数（请假天数）
    var leaveCount: Int = 0
    /// 休息次数（休息天数）
    var restCount: Int = 0
    /// 当前连续达标天数（请假与休息不断签）
    var currentStreak: Int = 0
    /// 历史最长连续达标天数
    var bestStreak: Int = 0

    var passRateText: String {
        let denom = achievedCount + unachievedCount
        guard denom > 0 else { return "—" }
        let pct = Int(round(Double(achievedCount) * 100.0 / Double(denom)))
        return "\(pct)%"
    }
}

/// 本地完整持久化存档结构
struct AppDatabase: Codable {
    var version: Int = 1
    var goals: [LearningGoal] = []
    var tasks: [DailyTask] = []
    /// 日期 yyyy-MM-dd -> 当日记录
    var dayRecords: [String: DayRecord] = [:]
    /// 每日达标判定比例阈值（默认 100，表示当天任务 100% 达成算达标；也可调为 80 / 60）
    var passThresholdPercent: Int = 100
}
