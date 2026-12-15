import SwiftUI

enum StatsRangeMode: String, CaseIterable, Identifiable {
    case currentMonth = "当月"
    case recent30 = "近30天"
    case allTime = "全部累计"

    var id: String { rawValue }
}

struct CalendarStatsView: View {
    @EnvironmentObject var store: AppStore
    @Binding var selectedGoalFilter: UUID?
    var onOpenDateInDaily: (String) -> Void

    @State private var rangeMode: StatsRangeMode = .allTime
    @State private var viewingYear: Int = 2026
    @State private var viewingMonth: Int = 12
    @State private var inspectedDate: String = ""

    var body: some View {
        let effectiveDate = inspectedDate.isEmpty ? store.selectedDate : inspectedDate
        let statsData = computedStats()

        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                // MARK: 1. 范围切换 + 学习目标筛选
                HStack(spacing: 6) {
                    ForEach(StatsRangeMode.allCases) { mode in
                        let sel = (rangeMode == mode)
                        Button {
                            rangeMode = mode
                        } label: {
                            Text(mode.rawValue)
                                .font(.system(size: 11, weight: sel ? .semibold : .regular))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule().fill(sel ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.045))
                                )
                                .foregroundStyle(sel ? Color.accentColor : .secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer(minLength: 4)

                    Menu {
                        Button("全部目标汇总") { selectedGoalFilter = nil }
                        if !store.goals.isEmpty {
                            Divider()
                            ForEach(store.goals) { g in
                                Button {
                                    selectedGoalFilter = g.id
                                } label: {
                                    Label(g.title, systemImage: g.icon)
                                }
                            }
                        }
                    } label: {
                        let currentGoal = store.goal(for: selectedGoalFilter)
                        HStack(spacing: 4) {
                            Image(systemName: currentGoal?.icon ?? "line.3.horizontal.decrease.circle")
                                .font(.system(size: 11))
                            Text(currentGoal?.title ?? "全部目标")
                                .font(.system(size: 11, weight: .medium))
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8.5, weight: .bold))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.05), in: Capsule())
                        .foregroundStyle(currentGoal?.color.swiftUIColor ?? .primary)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                }

                // MARK: 2. 五大核心统计指标卡片（学习次数、达标次数、未达标、请假次数、休息次数）
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        StatMetricCard(
                            title: "学习次数",
                            value: "\(statsData.totalStudyCount)",
                            unit: "次",
                            subtitle: "累计学习 \(statsData.activeStudyDays) 天",
                            icon: "book.fill",
                            color: .blue
                        )
                        StatMetricCard(
                            title: "达标次数",
                            value: "\(statsData.achievedCount)",
                            unit: "次",
                            subtitle: "达标率 \(statsData.passRateText) · 最长连达 \(statsData.bestStreak)天",
                            icon: "checkmark.seal.fill",
                            color: DayEvaluatedStatus.achieved.color
                        )
                    }

                    HStack(spacing: 8) {
                        StatMetricCard(
                            title: "未达标",
                            value: "\(statsData.unachievedCount)",
                            unit: "次",
                            subtitle: "到期未满目标",
                            icon: "exclamationmark.triangle.fill",
                            color: DayEvaluatedStatus.unachieved.color
                        )
                        StatMetricCard(
                            title: "请假次数",
                            value: "\(statsData.leaveCount)",
                            unit: "次",
                            subtitle: "保护连达不断签",
                            icon: "person.badge.clock.fill",
                            color: DayEvaluatedStatus.leave.color
                        )
                        StatMetricCard(
                            title: "休息次数",
                            value: "\(statsData.restCount)",
                            unit: "次",
                            subtitle: "计划内休整",
                            icon: "cup.and.saucer.fill",
                            color: DayEvaluatedStatus.rest.color
                        )
                    }
                }

                // MARK: 3. 交互式月度打卡与状态日历
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Button {
                            shiftMonth(-1)
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 11, weight: .bold))
                                .frame(width: 24, height: 24)
                                .background(Color.primary.opacity(0.05), in: Circle())
                        }
                        .buttonStyle(.plain)

                        Text(String(format: "%04d年 %02d月", viewingYear, viewingMonth))
                            .font(.system(size: 13, weight: .bold).monospacedDigit())

                        Button {
                            shiftMonth(1)
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .bold))
                                .frame(width: 24, height: 24)
                                .background(Color.primary.opacity(0.05), in: Circle())
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        let todayYM = DateUtil.yearMonth(store.today)
                        if viewingYear != todayYM.year || viewingMonth != todayYM.month {
                            Button("回本月") {
                                viewingYear = todayYM.year
                                viewingMonth = todayYM.month
                                inspectedDate = store.today
                            }
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                            .buttonStyle(.plain)
                        }
                    }

                    // 星期表头
                    let weekdays = ["一", "二", "三", "四", "五", "六", "日"]
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                        ForEach(weekdays, id: \.self) { wd in
                            Text(wd)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                        }

                        let cells = DateUtil.monthGrid(year: viewingYear, month: viewingMonth)
                        ForEach(Array(cells.enumerated()), id: \.offset) { _, dateOpt in
                            if let d = dateOpt {
                                MonthDayCell(
                                    dateStr: d,
                                    isToday: d == store.today,
                                    isSelected: d == effectiveDate,
                                    summary: store.daySummary(for: d, goalFilter: selectedGoalFilter)
                                ) {
                                    inspectedDate = d
                                    store.selectedDate = d
                                }
                            } else {
                                Color.clear.frame(height: 38)
                            }
                        }
                    }

                    // 状态颜色图例
                    HStack(spacing: 10) {
                        LegendDot(label: "达标", color: DayEvaluatedStatus.achieved.color)
                        LegendDot(label: "未达标", color: DayEvaluatedStatus.unachieved.color)
                        LegendDot(label: "请假", color: DayEvaluatedStatus.leave.color)
                        LegendDot(label: "休息", color: DayEvaluatedStatus.rest.color)
                        LegendDot(label: "进行中", color: DayEvaluatedStatus.inProgress.color)
                    }
                    .padding(.top, 2)
                }
                .padding(10)
                .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )

                // MARK: 4. 选中日期的任务次数明细与快速补打卡面板
                InspectedDayDetailCard(
                    date: effectiveDate,
                    goalFilter: selectedGoalFilter,
                    onJumpEdit: { onOpenDateInDaily(effectiveDate) }
                )
            }
            .padding(12)
        }
        .onAppear {
            let ym = DateUtil.yearMonth(store.selectedDate)
            viewingYear = ym.year
            viewingMonth = ym.month
            inspectedDate = store.selectedDate
        }
    }

    private func shiftMonth(_ delta: Int) {
        var m = viewingMonth + delta
        var y = viewingYear
        if m < 1 {
            m = 12
            y -= 1
        } else if m > 12 {
            m = 1
            y += 1
        }
        viewingYear = y
        viewingMonth = m
    }

    private func computedStats() -> StatsOverview {
        switch rangeMode {
        case .currentMonth:
            let monthStart = String(format: "%04d-%02d-01", viewingYear, viewingMonth)
            let cells = DateUtil.monthGrid(year: viewingYear, month: viewingMonth).compactMap { $0 }
            // 月度统计截止到今天（或若查看历史月份则为该月月末）
            let effectiveEnd = monthStart > store.today ? monthStart : min(cells.last ?? store.today, store.today)
            return store.stats(from: monthStart, to: max(monthStart, effectiveEnd), goalFilter: selectedGoalFilter)
        case .recent30:
            let start = max(store.earliestTrackingDate(goalFilter: selectedGoalFilter), DateUtil.addDays(store.today, -29))
            return store.stats(from: start, to: store.today, goalFilter: selectedGoalFilter)
        case .allTime:
            return store.stats(goalFilter: selectedGoalFilter)
        }
    }
}

struct StatMetricCard: View {
    let title: String
    let value: String
    let unit: String
    let subtitle: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(color)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 19, weight: .bold).monospacedDigit())
                    .foregroundStyle(color)
                Text(unit)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            Text(subtitle)
                .font(.system(size: 9.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(color.opacity(0.20), lineWidth: 1)
        )
    }
}

struct MonthDayCell: View {
    let dateStr: String
    let isToday: Bool
    let isSelected: Bool
    let summary: DaySummary
    let action: () -> Void

    var body: some View {
        let dayNum = DateUtil.yearMonth(dateStr).day
        let hasBadgeStatus = (summary.status != .empty && summary.status != .planned)

        Button(action: action) {
            VStack(spacing: 1) {
                Text("\(dayNum)")
                    .font(.system(size: 11.5, weight: (isToday || isSelected) ? .bold : .medium).monospacedDigit())
                    .foregroundStyle(textColor)

                Text(subLabel)
                    .font(.system(size: 8.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(hasBadgeStatus ? summary.status.color : .secondary.opacity(0.6))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(cellFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(
                        isSelected ? Color.accentColor : (isToday ? Color.accentColor.opacity(0.45) : borderStroke),
                        lineWidth: isSelected ? 1.8 : 1
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var subLabel: String {
        switch summary.status {
        case .leave: return "请假"
        case .rest: return "休息"
        case .achieved:
            return summary.studyCount > 0 ? "\(summary.studyCount)次" : "达标"
        case .unachieved:
            return summary.studyCount > 0 ? "\(summary.studyCount)次" : "未达"
        case .inProgress:
            return "\(summary.studyCount)/\(summary.targetTotalCount)"
        case .planned:
            return summary.totalTaskItems > 0 ? "\(summary.totalTaskItems)项" : " "
        case .empty:
            return " "
        }
    }

    private var cellFill: Color {
        switch summary.status {
        case .achieved, .unachieved, .leave, .rest, .inProgress:
            return summary.status.color.opacity(0.13)
        case .planned, .empty:
            return Color.primary.opacity(0.02)
        }
    }

    private var borderStroke: Color {
        switch summary.status {
        case .achieved, .unachieved, .leave, .rest, .inProgress:
            return summary.status.color.opacity(0.28)
        case .planned, .empty:
            return Color.clear
        }
    }

    private var textColor: Color {
        if isToday { return Color.accentColor }
        return .primary
    }
}

struct LegendDot: View {
    let label: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - 日历下方选中日期明细回顾卡

struct InspectedDayDetailCard: View {
    @EnvironmentObject var store: AppStore
    let date: String
    let goalFilter: UUID?
    var onJumpEdit: () -> Void

    var body: some View {
        let summary = store.daySummary(for: date, goalFilter: goalFilter)
        let tasks = store.resolvedTasks(for: date, goalFilter: goalFilter)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: summary.status.icon)
                    .foregroundStyle(summary.status.color)
                    .font(.system(size: 13))
                Text(DateUtil.displayFriendly(date, today: store.today))
                    .font(.system(size: 12.5, weight: .bold))
                Text(summary.status.label)
                    .font(.system(size: 10.5, weight: .semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(summary.status.color.opacity(0.15), in: Capsule())
                    .foregroundStyle(summary.status.color)

                Spacer()

                Button {
                    onJumpEdit()
                } label: {
                    HStack(spacing: 2) {
                        Text("去任务页")
                        Image(systemName: "arrow.right")
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
            }

            Text("当日学习 \(summary.studyCount) 次 · 完成任务 \(summary.completedTaskItems)/\(summary.totalTaskItems) 项")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            if !summary.note.isEmpty {
                Text("备注：\(summary.note)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 6))
            }

            if !tasks.isEmpty {
                Divider()
                VStack(spacing: 5) {
                    ForEach(tasks) { item in
                        HStack(spacing: 6) {
                            Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 12.5))
                                .foregroundStyle(item.isCompleted ? DayEvaluatedStatus.achieved.color : .secondary)
                            Text(item.title)
                                .font(.system(size: 11.5))
                                .lineLimit(1)
                            Spacer()
                            Text("\(item.completedCount)/\(item.targetCount)\(item.unit)")
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(item.isCompleted ? DayEvaluatedStatus.achieved.color : .secondary)
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}
