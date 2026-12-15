import Foundation
import SwiftUI
import AppKit

// MARK: - 核心数据仓库与统计引擎

final class AppStore: ObservableObject {
    static let shared = AppStore()

    @Published var goals: [LearningGoal] = []
    @Published var tasks: [DailyTask] = []
    @Published var dayRecords: [String: DayRecord] = [:]
    @Published var passThresholdPercent: Int = 100 {
        didSet { save() }
    }

    @Published var today: String = DateUtil.todayString()
    @Published var selectedDate: String = DateUtil.todayString()

    let dataDirectory: URL
    private let databaseURL: URL
    private var isBatchUpdating = false

    init(customDirectory: URL? = nil) {
        if let customDirectory {
            self.dataDirectory = customDirectory
        } else if let argDir = UserDefaults.standard.string(forKey: "dataDir"), !argDir.isEmpty {
            self.dataDirectory = URL(fileURLWithPath: argDir)
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.dataDirectory = appSupport.appendingPathComponent("DailyGoal", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: dataDirectory, withIntermediateDirectories: true)
        self.databaseURL = dataDirectory.appendingPathComponent("database.json")

        let currentToday = DateUtil.todayString()
        self.today = currentToday
        self.selectedDate = currentToday

        load()
    }

    // MARK: - 持久化读写与示例模板

    func load() {
        if FileManager.default.fileExists(atPath: databaseURL.path),
           let data = try? Data(contentsOf: databaseURL),
           let db = try? JSONDecoder().decode(AppDatabase.self, from: data) {
            self.isBatchUpdating = true
            self.goals = db.goals
            self.tasks = db.tasks
            self.dayRecords = db.dayRecords
            self.passThresholdPercent = max(20, min(100, db.passThresholdPercent))
            self.isBatchUpdating = false
        } else {
            loadSampleData()
        }
    }

    func save() {
        guard !isBatchUpdating else { return }
        let db = AppDatabase(
            version: 1,
            goals: goals,
            tasks: tasks,
            dayRecords: dayRecords,
            passThresholdPercent: passThresholdPercent
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(db) {
            try? data.write(to: databaseURL, options: .atomic)
        }
    }

    /// 跨零点自动更新今日日期
    func refreshToday() {
        let newToday = DateUtil.todayString()
        if newToday != today {
            let wasViewingToday = (selectedDate == today)
            today = newToday
            if wasViewingToday {
                selectedDate = newToday
            }
            objectWillChange.send()
        }
    }

    /// 首次启动提供直观的示例目标与带达成次数的每日任务（可随时编辑或一键清空）
    func loadSampleData() {
        isBatchUpdating = true
        let t = DateUtil.todayString()
        let twoDaysAgo = DateUtil.addDays(t, -2)
        let yesterday = DateUtil.addDays(t, -1)
        let deadline1 = DateUtil.addDays(t, 45)
        let deadline2 = DateUtil.addDays(t, 30)

        let m1 = Milestone(title: "高频核心词汇突破", targetCount: 15, completedCount: 3, unit: "轮", dueDate: DateUtil.addDays(t, 15))
        let m2 = Milestone(title: "精听与口语跟读训练", targetCount: 10, completedCount: 2, unit: "次", dueDate: DateUtil.addDays(t, 30))
        let m3 = Milestone(title: "全真模拟套题模考", targetCount: 5, completedCount: 0, unit: "套", dueDate: deadline1)

        let goal1 = LearningGoal(
            title: "英语进阶冲刺计划",
            note: "每天坚持词汇多轮记忆与听力输入，先输入后输出。",
            icon: "globe.asia.australia.fill",
            color: .blue,
            startDate: twoDaysAgo,
            deadline: deadline1,
            expectedStudyCount: 90,
            maxLeaveCount: 3,
            maxRestCount: 5,
            milestones: [m1, m2, m3],
            status: .active,
            createdAt: twoDaysAgo
        )

        let gm1 = Milestone(title: "基础语法与核心概念精读", targetCount: 6, completedCount: 2, unit: "章", dueDate: DateUtil.addDays(t, 12))
        let gm2 = Milestone(title: "独立完成实战小项目", targetCount: 3, completedCount: 0, unit: "个", dueDate: deadline2)

        let goal2 = LearningGoal(
            title: "专业技能与项目实战",
            note: "结合官方文档与代码实操，每学完一节立刻动手验证。",
            icon: "chevron.left.forwardslash.chevron.right",
            color: .emerald,
            startDate: twoDaysAgo,
            deadline: deadline2,
            expectedStudyCount: 45,
            maxLeaveCount: 2,
            maxRestCount: 4,
            milestones: [gm1, gm2],
            status: .active,
            createdAt: twoDaysAgo
        )

        let task1 = DailyTask(
            title: "核心单词记忆与复习",
            note: "早中晚各刷 1 轮，利用碎片时间巩固记忆",
            goalID: goal1.id,
            milestoneID: m1.id,
            targetCount: 3,
            unit: "次",
            priority: .high,
            startDate: twoDaysAgo,
            repeatRule: TaskRepeatRule(kind: .daily),
            createdAt: twoDaysAgo
        )

        let task2 = DailyTask(
            title: "听力精听与跟读练习",
            note: "每组 15 分钟盲听 + 逐句复述",
            goalID: goal1.id,
            milestoneID: m2.id,
            targetCount: 2,
            unit: "组",
            priority: .normal,
            startDate: twoDaysAgo,
            repeatRule: TaskRepeatRule(kind: .daily),
            createdAt: twoDaysAgo
        )

        let task3 = DailyTask(
            title: "专业课程学习与代码实操",
            note: "至少完成 2 个番茄钟的沉浸学习",
            goalID: goal2.id,
            milestoneID: gm1.id,
            targetCount: 2,
            unit: "番茄",
            priority: .high,
            startDate: twoDaysAgo,
            repeatRule: TaskRepeatRule(kind: .weekdays),
            createdAt: twoDaysAgo
        )

        let task4 = DailyTask(
            title: "今日学习复盘与笔记整理",
            note: "花 10 分钟回顾当日收获",
            goalID: nil,
            targetCount: 1,
            unit: "次",
            priority: .low,
            startDate: t,
            repeatRule: TaskRepeatRule(kind: .daily),
            createdAt: t
        )

        self.goals = [goal1, goal2]
        self.tasks = [task1, task2, task3, task4]

        // 预置前两天的真实感打卡记录（前天已达标，昨天休息或达标，今天进行中）
        let recTwoDaysAgo = DayRecord(
            date: twoDaysAgo,
            taskCounts: [task1.id: 3, task2.id: 2, task3.id: 2],
            manualStatus: .auto,
            note: "状态很好，全部按计划达成"
        )
        let recYesterday = DayRecord(
            date: yesterday,
            taskCounts: [task1.id: 3, task2.id: 2, task3.id: 2],
            manualStatus: .auto,
            note: "连续第二天稳步推进"
        )
        let recToday = DayRecord(
            date: t,
            taskCounts: [task1.id: 1],
            manualStatus: .auto,
            note: ""
        )
        self.dayRecords = [
            twoDaysAgo: recTwoDaysAgo,
            yesterday: recYesterday,
            t: recToday
        ]
        isBatchUpdating = false
        save()
    }

    func clearAllData() {
        goals = []
        tasks = []
        dayRecords = [:]
        save()
    }

    // MARK: - 备份导出与导入

    func exportBackupInteractive() {
        let panel = NSSavePanel()
        panel.title = "导出每日目标与任务备份"
        panel.nameFieldStringValue = "DailyGoal-Backup-\(today).json"
        panel.allowedContentTypes = [.json]
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            let db = AppDatabase(version: 1, goals: goals, tasks: tasks, dayRecords: dayRecords, passThresholdPercent: passThresholdPercent)
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            if let data = try? enc.encode(db) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    func importBackupInteractive() {
        let panel = NSOpenPanel()
        panel.title = "导入每日目标与任务备份"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url,
           let data = try? Data(contentsOf: url),
           let db = try? JSONDecoder().decode(AppDatabase.self, from: data) {
            isBatchUpdating = true
            self.goals = db.goals
            self.tasks = db.tasks
            self.dayRecords = db.dayRecords
            self.passThresholdPercent = max(20, min(100, db.passThresholdPercent))
            isBatchUpdating = false
            save()
        }
    }

    // MARK: - 学习目标管理

    func goal(for id: UUID?) -> LearningGoal? {
        guard let id else { return nil }
        return goals.first { $0.id == id }
    }

    func upsertGoal(_ goal: LearningGoal) {
        if let idx = goals.firstIndex(where: { $0.id == goal.id }) {
            goals[idx] = goal
        } else {
            goals.insert(goal, at: 0)
        }
        save()
    }

    func deleteGoal(_ id: UUID) {
        goals.removeAll { $0.id == id }
        for i in tasks.indices where tasks[i].goalID == id {
            tasks[i].goalID = nil
            tasks[i].milestoneID = nil
        }
        save()
    }

    func stepMilestone(goalID: UUID, milestoneID: UUID, delta: Int) {
        guard let gIdx = goals.firstIndex(where: { $0.id == goalID }),
              let mIdx = goals[gIdx].milestones.firstIndex(where: { $0.id == milestoneID }) else { return }
        let next = max(0, goals[gIdx].milestones[mIdx].completedCount + delta)
        goals[gIdx].milestones[mIdx].completedCount = next
        save()
    }

    func toggleMilestone(goalID: UUID, milestoneID: UUID) {
        guard let gIdx = goals.firstIndex(where: { $0.id == goalID }),
              let mIdx = goals[gIdx].milestones.firstIndex(where: { $0.id == milestoneID }) else { return }
        let target = max(1, goals[gIdx].milestones[mIdx].targetCount)
        if goals[gIdx].milestones[mIdx].completedCount >= target {
            goals[gIdx].milestones[mIdx].completedCount = 0
        } else {
            goals[gIdx].milestones[mIdx].completedCount = target
        }
        save()
    }

    /// 计算学习目标的综合完成率（0.0 ~ 1.0）
    func goalProgress(_ goal: LearningGoal) -> Double {
        if goal.status == .completed { return 1.0 }

        let hasMilestones = !goal.milestones.isEmpty
        let hasExpectedCount = goal.expectedStudyCount > 0

        let milestoneProgress: Double = {
            guard hasMilestones else { return 0 }
            let totalTarget = goal.milestones.reduce(0) { $0 + max(1, $1.targetCount) }
            let totalDone = goal.milestones.reduce(0) { $0 + min(max(1, $1.targetCount), max(0, $1.completedCount)) }
            return totalTarget > 0 ? Double(totalDone) / Double(totalTarget) : 0
        }()

        let studyProgress: Double = {
            guard hasExpectedCount else { return 0 }
            let goalStats = stats(from: goal.startDate, to: max(today, selectedDate), goalFilter: goal.id)
            return min(1.0, Double(goalStats.totalStudyCount) / Double(goal.expectedStudyCount))
        }()

        if hasMilestones && hasExpectedCount {
            return min(1.0, milestoneProgress * 0.5 + studyProgress * 0.5)
        } else if hasMilestones {
            return milestoneProgress
        } else if hasExpectedCount {
            return studyProgress
        } else {
            let s = stats(from: goal.startDate, to: today, goalFilter: goal.id)
            let denom = s.achievedCount + s.unachievedCount
            return denom > 0 ? Double(s.achievedCount) / Double(denom) : 0
        }
    }

    // MARK: - 每日任务查询与次数操作

    func resolvedTasks(for date: String, goalFilter: UUID? = nil) -> [ResolvedDailyTask] {
        let filtered = tasks.filter { task in
            if let goalFilter, task.goalID != goalFilter {
                return false
            }
            return task.isActive(on: date)
        }
        let rec = dayRecords[date]
        return filtered
            .sorted { lhs, rhs in
                if lhs.priority.sortWeight != rhs.priority.sortWeight {
                    return lhs.priority.sortWeight < rhs.priority.sortWeight
                }
                return lhs.createdAt < rhs.createdAt
            }
            .map { task in
                ResolvedDailyTask(
                    task: task,
                    date: date,
                    title: task.effectiveTitle(on: date),
                    note: task.effectiveNote(on: date),
                    targetCount: task.effectiveTargetCount(on: date),
                    completedCount: max(0, rec?.taskCounts[task.id] ?? 0),
                    unit: task.effectiveUnit(on: date)
                )
            }
    }

    func upsertTask(_ task: DailyTask) {
        if let idx = tasks.firstIndex(where: { $0.id == task.id }) {
            tasks[idx] = task
        } else {
            tasks.append(task)
        }
        save()
    }

    /// 调整某天某项每日任务的完成次数（支持 +1 / -1，自动联动绑定的子目标里程碑）
    func stepTaskCount(taskID: UUID, on date: String, delta: Int) {
        guard let task = tasks.first(where: { $0.id == taskID }) else { return }
        var record = dayRecords[date] ?? DayRecord(date: date)
        let oldCount = max(0, record.taskCounts[taskID] ?? 0)
        let newCount = max(0, oldCount + delta)
        guard newCount != oldCount else { return }

        let target = task.effectiveTargetCount(on: date)
        let wasCompleted = oldCount >= target
        let nowCompleted = newCount >= target

        record.taskCounts[taskID] = newCount
        dayRecords[date] = record

        // 当该项任务在当天跨过完成阈值时，自动同步推进绑定的里程碑次数
        if let goalID = task.goalID, let milestoneID = task.milestoneID {
            if !wasCompleted && nowCompleted {
                stepMilestone(goalID: goalID, milestoneID: milestoneID, delta: 1)
            } else if wasCompleted && !nowCompleted {
                stepMilestone(goalID: goalID, milestoneID: milestoneID, delta: -1)
            }
        }
        save()
    }

    /// 一键完成或重置某天某项每日任务
    func toggleTaskCompletion(taskID: UUID, on date: String) {
        guard let task = tasks.first(where: { $0.id == taskID }) else { return }
        let current = max(0, dayRecords[date]?.taskCounts[taskID] ?? 0)
        let target = task.effectiveTargetCount(on: date)
        if current >= target {
            stepTaskCount(taskID: taskID, on: date, delta: -current)
        } else {
            stepTaskCount(taskID: taskID, on: date, delta: target - current)
        }
    }

    /// 重复任务：仅修改指定日期这一天
    func overrideTaskOnSingleDay(taskID: UUID, date: String, title: String, targetCount: Int, unit: String, note: String) {
        guard let idx = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        var ov = tasks[idx].overrides[date] ?? TaskDayOverride()
        ov.title = title
        ov.targetCount = max(1, targetCount)
        ov.unit = unit
        ov.note = note
        tasks[idx].overrides[date] = ov
        save()
    }

    /// 删除任务（支持：仅删除当天 / 从当天起今后不再出现 / 彻底删除）
    func deleteTask(taskID: UUID, on date: String, scope: TaskEditScope) {
        guard let idx = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        switch scope {
        case .onlyThisDay:
            if tasks[idx].isRecurring {
                var ov = tasks[idx].overrides[date] ?? TaskDayOverride()
                ov.isDeleted = true
                tasks[idx].overrides[date] = ov
            } else {
                tasks.remove(at: idx)
            }
        case .thisAndFuture:
            if tasks[idx].isRecurring && date > tasks[idx].startDate {
                tasks[idx].endDate = DateUtil.addDays(date, -1)
            } else {
                tasks.remove(at: idx)
            }
        case .allOccurrences:
            tasks.remove(at: idx)
        }
        save()
    }

    // MARK: - 每日状态管理（请假 / 休息 / 达标 / 未达标 / 备注）

    func setDayManualStatus(_ status: DayManualStatus, on date: String, note: String? = nil) {
        var rec = dayRecords[date] ?? DayRecord(date: date)
        rec.manualStatus = status
        if let note {
            rec.note = note
        }
        dayRecords[date] = rec
        save()
    }

    func updateDayNote(_ note: String, on date: String) {
        var rec = dayRecords[date] ?? DayRecord(date: date)
        rec.note = note
        dayRecords[date] = rec
        save()
    }

    // MARK: - 日度评估与核心统计（学习次数、达标次数、未达标、请假、休息、连续达标）

    func daySummary(for date: String, goalFilter: UUID? = nil) -> DaySummary {
        let dayTasks = resolvedTasks(for: date, goalFilter: goalFilter)
        let rec = dayRecords[date]
        let manual = rec?.manualStatus ?? .auto
        let note = rec?.note ?? ""

        let totalItems = dayTasks.count
        let completedItems = dayTasks.filter(\.isCompleted).count
        let targetTotal = dayTasks.reduce(0) { $0 + $1.targetCount }
        let cappedDone = dayTasks.reduce(0) { $0 + min($1.targetCount, $1.completedCount) }

        // 计算当日实际学习次数（包含所有有效任务及已归档/已删覆盖前留下的有效计数）
        var studyCount = dayTasks.reduce(0) { $0 + $1.completedCount }
        if let counts = rec?.taskCounts {
            let activeIDs = Set(dayTasks.map(\.id))
            for (tid, cnt) in counts where cnt > 0 && !activeIDs.contains(tid) {
                if let goalFilter {
                    if tasks.first(where: { $0.id == tid })?.goalID == goalFilter {
                        studyCount += cnt
                    }
                } else {
                    studyCount += cnt
                }
            }
        }

        let evaluated: DayEvaluatedStatus = {
            switch manual {
            case .leave:
                return .leave
            case .rest:
                return .rest
            case .achieved:
                return .achieved
            case .unachieved:
                return .unachieved
            case .auto:
                if totalItems == 0 {
                    return studyCount > 0 ? .achieved : .empty
                }
                let pct = targetTotal > 0 ? (cappedDone * 100 / targetTotal) : 0
                if pct >= passThresholdPercent {
                    return .achieved
                }
                if date < today {
                    return .unachieved
                } else if date == today {
                    return .inProgress
                } else {
                    return .planned
                }
            }
        }()

        return DaySummary(
            date: date,
            status: evaluated,
            manualStatus: manual,
            totalTaskItems: totalItems,
            completedTaskItems: completedItems,
            targetTotalCount: targetTotal,
            cappedCompletedCount: cappedDone,
            studyCount: studyCount,
            note: note
        )
    }

    /// 找出最早有任务/目标/记录的起始日期，避免统计无意义的上古空白日期
    func earliestTrackingDate(goalFilter: UUID? = nil) -> String {
        var candidates: [String] = [today]
        if let goalFilter {
            if let g = goal(for: goalFilter) {
                candidates.append(g.startDate)
            }
            candidates.append(contentsOf: tasks.filter { $0.goalID == goalFilter }.map(\.startDate))
        } else {
            candidates.append(contentsOf: goals.map(\.startDate))
            candidates.append(contentsOf: tasks.map(\.startDate))
            candidates.append(contentsOf: dayRecords.keys)
        }
        return candidates.min() ?? today
    }

    /// 计算任意日期区间的完整统计指标
    func stats(from startDate: String? = nil, to endDate: String? = nil, goalFilter: UUID? = nil) -> StatsOverview {
        let end = endDate ?? today
        let rawStart = startDate ?? earliestTrackingDate(goalFilter: goalFilter)
        let start = min(rawStart, end)

        var overview = StatsOverview()
        let dates = DateUtil.dateRange(from: start, to: end)
        var runningStreak = 0

        for d in dates {
            let summary = daySummary(for: d, goalFilter: goalFilter)
            overview.totalStudyCount += summary.studyCount
            if summary.studyCount > 0 {
                overview.activeStudyDays += 1
            }

            switch summary.status {
            case .achieved:
                overview.achievedCount += 1
                runningStreak += 1
                overview.bestStreak = max(overview.bestStreak, runningStreak)
            case .unachieved:
                overview.unachievedCount += 1
                runningStreak = 0
            case .leave:
                overview.leaveCount += 1
                // 请假保护连续达标不断签
            case .rest:
                overview.restCount += 1
                // 休息保护连续达标不断签
            case .inProgress, .planned, .empty:
                // 当日尚在进行中或无任务安排时不断签
                break
            }
        }
        overview.currentStreak = runningStreak
        return overview
    }
}

enum TaskEditScope {
    case onlyThisDay
    case thisAndFuture
    case allOccurrences
}
