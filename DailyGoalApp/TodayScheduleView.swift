import SwiftUI

struct TodayScheduleView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var settings: WindowSettings
    @EnvironmentObject var timer: FocusTimer

    var onJumpToGoal: (UUID) -> Void
    var onJumpToCalendar: () -> Void

    @State private var showDatePickerPopover = false
    @State private var quickTitle: String = ""
    @State private var quickTargetCount: Int = 1
    @State private var quickGoalID: UUID? = nil
    @State private var filterGoalID: UUID? = nil
    @State private var showDayNoteField: Bool = false

    var body: some View {
        let date = store.selectedDate
        let summary = store.daySummary(for: date, goalFilter: filterGoalID)
        let dayTasks = store.resolvedTasks(for: date, goalFilter: filterGoalID)
        let activeGoals = store.goals.filter { $0.status == .active }
        let quickStats = store.stats()

        VStack(spacing: 0) {
            // MARK: 1. 日期切换栏 + 周日历状态速览条
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Button {
                        store.selectedDate = DateUtil.addDays(date, -1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(width: 24, height: 24)
                            .background(Color.primary.opacity(0.05), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("前一天")

                    Button {
                        showDatePickerPopover.toggle()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "calendar")
                                .font(.system(size: 11.5))
                                .foregroundStyle(Color.accentColor)
                            Text(DateUtil.displayFriendly(date, today: store.today))
                                .font(.system(size: 13, weight: .bold))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.04), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showDatePickerPopover) {
                        DateJumpPopoverView(
                            selectedDateString: $store.selectedDate,
                            todayString: store.today,
                            onDone: { showDatePickerPopover = false }
                        )
                    }

                    Button {
                        store.selectedDate = DateUtil.addDays(date, 1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(width: 24, height: 24)
                            .background(Color.primary.opacity(0.05), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("后一天")

                    if date != store.today {
                        Button("回今天") {
                            store.selectedDate = store.today
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                        .foregroundStyle(Color.accentColor)
                        .buttonStyle(.plain)
                    }

                    Spacer(minLength: 4)

                    Button {
                        EditorWindowLauncher.openTaskEditor(initialDate: date, preselectedGoalID: filterGoalID)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "plus")
                                .font(.system(size: 10.5, weight: .bold))
                            Text("新任务")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(Color.accentColor, in: Capsule())
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .help("打开完整每日任务编辑器（支持重复规则、关联目标与目标次数）")
                }

                // 周一 ~ 周日 7 天迷你状态日历条
                WeekStripBar(selectedDate: $store.selectedDate, today: store.today)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 8)

            // MARK: 2. 主滚动区（当日达标/请假/休息状态卡 + 统计胶囊 + 关联目标 + 任务列表）
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    // 当日状态与请假/休息控制卡
                    DayStatusHeroCard(
                        date: date,
                        summary: summary,
                        showNoteField: $showDayNoteField
                    )

                    // 五项核心统计迷你速览条（点击跳到统计日历页）
                    Button(action: onJumpToCalendar) {
                        HStack(spacing: 0) {
                            MiniStatPill(title: "学习次数", value: "\(quickStats.totalStudyCount)", color: .blue)
                            Divider().frame(height: 18)
                            MiniStatPill(title: "达标", value: "\(quickStats.achievedCount)", color: DayEvaluatedStatus.achieved.color)
                            Divider().frame(height: 18)
                            MiniStatPill(title: "未达标", value: "\(quickStats.unachievedCount)", color: DayEvaluatedStatus.unachieved.color)
                            Divider().frame(height: 18)
                            MiniStatPill(title: "请假", value: "\(quickStats.leaveCount)", color: DayEvaluatedStatus.leave.color)
                            Divider().frame(height: 18)
                            MiniStatPill(title: "休息", value: "\(quickStats.restCount)", color: DayEvaluatedStatus.rest.color)
                        }
                        .padding(.vertical, 6)
                        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 9))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9)
                                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .help("点击查看详细日历与统计分析")

                    // 学习目标筛选与进度联动横条
                    if !activeGoals.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                GoalFilterChip(
                                    title: "全部任务",
                                    icon: "square.grid.2x2.fill",
                                    color: .accentColor,
                                    progressText: nil,
                                    isSelected: filterGoalID == nil
                                ) {
                                    filterGoalID = nil
                                }

                                ForEach(activeGoals) { g in
                                    let pct = Int(round(store.goalProgress(g) * 100))
                                    GoalFilterChip(
                                        title: g.title,
                                        icon: g.icon,
                                        color: g.color.swiftUIColor,
                                        progressText: "\(pct)%",
                                        isSelected: filterGoalID == g.id
                                    ) {
                                        if filterGoalID == g.id {
                                            filterGoalID = nil
                                        } else {
                                            filterGoalID = g.id
                                        }
                                    }
                                    .contextMenu {
                                        Button("查看目标详情") { onJumpToGoal(g.id) }
                                        Button("在此目标下新建每日任务") {
                                            EditorWindowLauncher.openTaskEditor(initialDate: date, preselectedGoalID: g.id)
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 1)
                        }
                    }

                    // 当日每日任务列表
                    if dayTasks.isEmpty {
                        EmptyTasksPlaceholder(date: date, filterGoalID: filterGoalID)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(dayTasks) { item in
                                DailyTaskRowCard(
                                    item: item,
                                    goal: store.goal(for: item.task.goalID),
                                    onTapGoalTag: { gid in onJumpToGoal(gid) }
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }

            Divider()

            // MARK: 3. 底部极速添加任务栏（直接设定名称、目标次数与关联学习目标）
            QuickAddTaskBar(
                date: date,
                title: $quickTitle,
                targetCount: $quickTargetCount,
                selectedGoalID: $quickGoalID,
                activeGoals: activeGoals
            )
        }
    }
}

// MARK: - 周一至周日 7 天迷你状态日历条

struct WeekStripBar: View {
    @EnvironmentObject var store: AppStore
    @Binding var selectedDate: String
    let today: String

    var body: some View {
        let dates = DateUtil.weekDates(around: selectedDate)
        HStack(spacing: 4) {
            ForEach(dates, id: \.self) { d in
                let isSelected = (d == selectedDate)
                let isToday = (d == today)
                let dayNum = DateUtil.yearMonth(d).day
                let wd = DateUtil.weekdayShort(DateUtil.isoWeekday(d))
                let summary = store.daySummary(for: d)

                Button {
                    selectedDate = d
                } label: {
                    VStack(spacing: 3) {
                        Text(wd)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(isSelected ? Color.accentColor : .secondary)

                        Text("\(dayNum)")
                            .font(.system(size: 12.5, weight: (isSelected || isToday) ? .bold : .medium).monospacedDigit())
                            .foregroundStyle(isSelected ? .white : (isToday ? Color.accentColor : .primary))
                            .frame(width: 24, height: 24)
                            .background(
                                Circle()
                                    .fill(isSelected ? Color.accentColor : (isToday ? Color.accentColor.opacity(0.14) : Color.clear))
                            )

                        // 状态圆点指示器
                        Circle()
                            .fill(dotColor(for: summary))
                            .frame(width: 5, height: 5)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(isSelected ? Color.accentColor.opacity(0.09) : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func dotColor(for summary: DaySummary) -> Color {
        switch summary.status {
        case .achieved, .unachieved, .leave, .rest, .inProgress:
            return summary.status.color
        case .planned:
            return summary.totalTaskItems > 0 ? Color.secondary.opacity(0.35) : Color.clear
        case .empty:
            return Color.clear
        }
    }
}

// MARK: - 当日状态总览与请假/休息卡片

struct DayStatusHeroCard: View {
    @EnvironmentObject var store: AppStore
    let date: String
    let summary: DaySummary
    @Binding var showNoteField: Bool

    @State private var draftNote: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                // 环形完成率指示器
                ZStack {
                    Circle()
                        .stroke(summary.status.color.opacity(0.18), lineWidth: 4.5)
                        .frame(width: 42, height: 42)
                    Circle()
                        .trim(from: 0, to: summary.completionRatio)
                        .stroke(summary.status.color, style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 42, height: 42)
                        .animation(.easeInOut(duration: 0.2), value: summary.completionRatio)

                    if summary.status == .leave || summary.status == .rest {
                        Image(systemName: summary.status.icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(summary.status.color)
                    } else {
                        Text("\(Int(round(summary.completionRatio * 100)))%")
                            .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                            .foregroundStyle(summary.status.color)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(summary.status.label)
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(summary.status.color)

                        if summary.manualStatus != .auto && summary.manualStatus != .leave && summary.manualStatus != .rest {
                            Text("手动")
                                .font(.system(size: 9.5, weight: .semibold))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Color.secondary.opacity(0.15), in: Capsule())
                                .foregroundStyle(.secondary)
                        }
                    }

                    Text("任务 \(summary.completedTaskItems)/\(summary.totalTaskItems) 项 · 学习 \(summary.studyCount) 次（目标 \(summary.targetTotalCount) 次）")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 2)

                // 请假 / 休息 / 更多状态按钮组
                HStack(spacing: 5) {
                    let isLeave = (summary.manualStatus == .leave)
                    Button {
                        store.setDayManualStatus(isLeave ? .auto : .leave, on: date)
                        if !isLeave {
                            draftNote = summary.note
                            showNoteField = true
                        }
                    } label: {
                        Text(isLeave ? "取消请假" : "请假")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(
                                isLeave ? DayEvaluatedStatus.leave.color : Color.primary.opacity(0.06),
                                in: RoundedRectangle(cornerRadius: 6)
                            )
                            .foregroundStyle(isLeave ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                    .help("将当天标记为请假（计入请假次数，不计未达标，连续达标不断签）")

                    let isRest = (summary.manualStatus == .rest)
                    Button {
                        store.setDayManualStatus(isRest ? .auto : .rest, on: date)
                    } label: {
                        Text(isRest ? "取消休息" : "休息")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(
                                isRest ? DayEvaluatedStatus.rest.color : Color.primary.opacity(0.06),
                                in: RoundedRectangle(cornerRadius: 6)
                            )
                            .foregroundStyle(isRest ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                    .help("将当天标记为休息日（计入休息次数，不计未达标，连续达标不断签）")

                    Menu {
                        Button("自动判定当日状态（默认）") {
                            store.setDayManualStatus(.auto, on: date)
                        }
                        Divider()
                        Button("手动标记为「已达标」") {
                            store.setDayManualStatus(.achieved, on: date)
                        }
                        Button("手动标记为「未达标」") {
                            store.setDayManualStatus(.unachieved, on: date)
                        }
                        Button("标记为「请假」") {
                            store.setDayManualStatus(.leave, on: date)
                        }
                        Button("标记为「休息」") {
                            store.setDayManualStatus(.rest, on: date)
                        }
                        Divider()
                        Button(showNoteField ? "收起当日备注" : "填写请假原因 / 当日小结…") {
                            draftNote = summary.note
                            showNoteField.toggle()
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
            }

            if showNoteField || !summary.note.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "note.text")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextField(
                        summary.manualStatus == .leave ? "填写请假事由（选填）…" : "写一句当日学习小结或备注…",
                        text: Binding(
                            get: { store.dayRecords[date]?.note ?? "" },
                            set: { store.updateDayNote($0, on: date) }
                        )
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))

                    if showNoteField && summary.note.isEmpty {
                        Button {
                            showNoteField = false
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(10)
        .background(summary.status.color.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(summary.status.color.opacity(0.22), lineWidth: 1)
        )
    }
}

struct MiniStatPill: View {
    let title: String
    let value: String
    let color: Color

    var body: some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.system(size: 12.5, weight: .bold).monospacedDigit())
                .foregroundStyle(color)
            Text(title)
                .font(.system(size: 9.5))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct GoalFilterChip: View {
    let title: String
    let icon: String
    let color: Color
    let progressText: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                if let progressText {
                    Text(progressText)
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .opacity(0.85)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(isSelected ? color.opacity(0.2) : Color.primary.opacity(0.045))
            )
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? color.opacity(0.55) : Color.clear, lineWidth: 1)
            )
            .foregroundStyle(isSelected ? color : .primary)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 每日任务卡片（核心：每项任务具备独立达成次数、环形进度、+1/-1 步进与目标联动）

struct DailyTaskRowCard: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var settings: WindowSettings
    @EnvironmentObject var timer: FocusTimer

    let item: ResolvedDailyTask
    let goal: LearningGoal?
    var onTapGoalTag: (UUID) -> Void

    @State private var showNoteExpanded = false
    @State private var showDeleteDialog = false

    var body: some View {
        let done = item.isCompleted
        let accent = goal?.color.swiftUIColor ?? Color.accentColor

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 9) {
                // 左侧环形次数勾选按钮（点击一键满次数完成或重置）
                Button {
                    store.toggleTaskCompletion(taskID: item.id, on: item.date)
                } label: {
                    ZStack {
                        if done {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(DayEvaluatedStatus.achieved.color)
                        } else {
                            Circle()
                                .stroke(Color.secondary.opacity(0.32), lineWidth: 2)
                                .frame(width: 19, height: 19)
                            if item.completedCount > 0 {
                                Circle()
                                    .trim(from: 0, to: item.progressRatio)
                                    .stroke(accent, style: StrokeStyle(lineWidth: 2.3, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                                    .frame(width: 19, height: 19)
                            }
                        }
                    }
                    .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help(done ? "点击重置为 0 \(item.unit)" : "点击直接达成 \(item.targetCount) \(item.unit)")

                // 中间标题与关联学习目标徽章
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        if item.task.priority == .high && !done {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 6, height: 6)
                                .help("重要任务")
                        }

                        Text(item.title)
                            .font(.system(size: 13, weight: done ? .regular : .semibold))
                            .strikethrough(done, color: .secondary)
                            .foregroundStyle(done ? .secondary : .primary)
                            .lineLimit(2)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if !item.note.isEmpty {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                showNoteExpanded.toggle()
                            }
                        } else {
                            EditorWindowLauncher.openTaskEditor(editingTask: item.task, initialDate: item.date)
                        }
                    }

                    HStack(spacing: 5) {
                        if let goal {
                            Button {
                                onTapGoalTag(goal.id)
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: goal.icon)
                                        .font(.system(size: 9))
                                    Text(goal.title)
                                        .font(.system(size: 10, weight: .medium))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(goal.color.swiftUIColor.opacity(0.14), in: Capsule())
                                .foregroundStyle(goal.color.swiftUIColor)
                            }
                            .buttonStyle(.plain)
                        }

                        if item.task.isRecurring {
                            HStack(spacing: 2) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 8.5))
                                Text(item.task.repeatRule.shortSummary)
                                    .font(.system(size: 10))
                            }
                            .foregroundStyle(.secondary)
                        }

                        if !item.note.isEmpty {
                            Button {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    showNoteExpanded.toggle()
                                }
                            } label: {
                                Image(systemName: showNoteExpanded ? "chevron.up.circle" : "text.bubble")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("查看任务说明")
                        }
                    }
                }

                Spacer(minLength: 4)

                // 右侧次数达成步进器：[-]  1 / 3 次  [+]
                HStack(spacing: 4) {
                    Button {
                        store.stepTaskCount(taskID: item.id, on: item.date, delta: -1)
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 10, weight: .bold))
                            .frame(width: 20, height: 22)
                            .background(Color.primary.opacity(item.completedCount > 0 ? 0.06 : 0.02), in: RoundedRectangle(cornerRadius: 5))
                            .foregroundStyle(item.completedCount > 0 ? .primary : .tertiary)
                    }
                    .buttonStyle(.plain)
                    .disabled(item.completedCount == 0)
                    .help("减少 1 \(item.unit)")

                    Text("\(item.completedCount)/\(item.targetCount)\(item.unit)")
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(
                            done ? DayEvaluatedStatus.achieved.color.opacity(0.16) : accent.opacity(0.10),
                            in: RoundedRectangle(cornerRadius: 6)
                        )
                        .foregroundStyle(done ? DayEvaluatedStatus.achieved.color : accent)
                        .help("已完成 \(item.completedCount) \(item.unit) / 目标 \(item.targetCount) \(item.unit)")

                    Button {
                        store.stepTaskCount(taskID: item.id, on: item.date, delta: 1)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 10.5, weight: .bold))
                            .frame(width: 22, height: 22)
                            .background(
                                done ? Color.primary.opacity(0.06) : accent,
                                in: RoundedRectangle(cornerRadius: 5)
                            )
                            .foregroundStyle(done ? Color.primary : Color.white)
                    }
                    .buttonStyle(.plain)
                    .help("完成次数 +1 \(item.unit)")
                }

                // 更多操作菜单
                Menu {
                    Button("完成 +1 \(item.unit)") {
                        store.stepTaskCount(taskID: item.id, on: item.date, delta: 1)
                    }
                    if !done {
                        Button("直接达成全部 (\(item.targetCount) \(item.unit))") {
                            store.toggleTaskCompletion(taskID: item.id, on: item.date)
                        }
                    } else {
                        Button("重置今日次数为 0") {
                            store.toggleTaskCompletion(taskID: item.id, on: item.date)
                        }
                    }
                    Button("用番茄钟专注此任务 (25分钟)") {
                        settings.showTimerBar = true
                        timer.start(minutes: 25, taskID: item.id)
                    }
                    Divider()
                    Button("编辑任务…") {
                        EditorWindowLauncher.openTaskEditor(editingTask: item.task, initialDate: item.date)
                    }
                    Divider()
                    if item.task.isRecurring {
                        Button("仅在当天（\(DateUtil.displayShort(item.date))）移除", role: .destructive) {
                            store.deleteTask(taskID: item.id, on: item.date, scope: .onlyThisDay)
                        }
                        Button("从当天起今后不再重复", role: .destructive) {
                            store.deleteTask(taskID: item.id, on: item.date, scope: .thisAndFuture)
                        }
                        Button("彻底删除该任务及历史设置", role: .destructive) {
                            showDeleteDialog = true
                        }
                    } else {
                        Button("删除任务", role: .destructive) {
                            store.deleteTask(taskID: item.id, on: item.date, scope: .allOccurrences)
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 22)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }

            if showNoteExpanded && !item.note.isEmpty {
                Text(item.note)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 31)
                    .padding(.top, 2)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8.5)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(done ? Color.primary.opacity(0.025) : Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(
                    done ? DayEvaluatedStatus.achieved.color.opacity(0.22) : Color.primary.opacity(0.08),
                    lineWidth: 1
                )
        )
        .alert("确认彻底删除任务「\(item.title)」？", isPresented: $showDeleteDialog) {
            Button("取消", role: .cancel) {}
            Button("彻底删除", role: .destructive) {
                store.deleteTask(taskID: item.id, on: item.date, scope: .allOccurrences)
            }
        }
    }
}

// MARK: - 空状态引导

struct EmptyTasksPlaceholder: View {
    let date: String
    let filterGoalID: UUID?

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 26))
                .foregroundStyle(.secondary.opacity(0.7))
            Text(filterGoalID == nil ? "这一天还没有安排每日任务" : "该学习目标在此日期暂无关联任务")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
            Button("添加一条每日任务") {
                EditorWindowLauncher.openTaskEditor(initialDate: date, preselectedGoalID: filterGoalID)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }
}

// MARK: - 底部极速新建栏（一键输入任务名称 + 设定需达成次数 + 关联目标）

struct QuickAddTaskBar: View {
    @EnvironmentObject var store: AppStore
    let date: String
    @Binding var title: String
    @Binding var targetCount: Int
    @Binding var selectedGoalID: UUID?
    let activeGoals: [LearningGoal]

    var body: some View {
        HStack(spacing: 6) {
            // 选择关联学习目标
            Menu {
                Button("不关联学习目标") { selectedGoalID = nil }
                if !activeGoals.isEmpty {
                    Divider()
                    ForEach(activeGoals) { g in
                        Button {
                            selectedGoalID = g.id
                        } label: {
                            Label(g.title, systemImage: g.icon)
                        }
                    }
                }
            } label: {
                let matched = activeGoals.first { $0.id == selectedGoalID }
                Image(systemName: matched?.icon ?? "folder.badge.plus")
                    .font(.system(size: 12.5))
                    .foregroundStyle(matched?.color.swiftUIColor ?? .secondary)
                    .frame(width: 24, height: 24)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(activeGoals.first(where: { $0.id == selectedGoalID }).map { "关联目标：\($0.title)" } ?? "点击选择关联的学习目标（选填）")

            TextField("快速添加任务（回车创建）…", text: $title)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .onSubmit {
                    submitQuickTask()
                }

            // 目标达成次数微调
            HStack(spacing: 3) {
                Button {
                    if targetCount > 1 { targetCount -= 1 }
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 9, weight: .bold))
                        .frame(width: 16, height: 18)
                }
                .buttonStyle(.plain)
                .disabled(targetCount <= 1)

                Text("\(targetCount)次")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.secondary)

                Button {
                    if targetCount < 99 { targetCount += 1 }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 9, weight: .bold))
                        .frame(width: 16, height: 18)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
            .help("设置该任务当天需要达成的次数")

            Button {
                submitQuickTask()
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.secondary.opacity(0.4) : Color.accentColor)
            }
            .buttonStyle(.plain)
            .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .help("添加到当前日期（默认每天重复，可在任务菜单调整）")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.02))
    }

    private func submitQuickTask() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let newTask = DailyTask(
            title: trimmed,
            goalID: selectedGoalID,
            targetCount: max(1, targetCount),
            unit: "次",
            priority: .normal,
            startDate: date,
            repeatRule: TaskRepeatRule(kind: .once),
            createdAt: store.today
        )
        store.upsertTask(newTask)
        title = ""
        targetCount = 1
    }
}

// MARK: - 日期跳转弹出日历面板

struct DateJumpPopoverView: View {
    @Binding var selectedDateString: String
    let todayString: String
    var onDone: () -> Void

    @State private var pickerDate: Date = Date()

    var body: some View {
        VStack(spacing: 8) {
            DatePicker(
                "选择日期",
                selection: $pickerDate,
                displayedComponents: [.date]
            )
            .datePickerStyle(.graphical)
            .labelsHidden()
            .onChange(of: pickerDate) { _, newValue in
                selectedDateString = DateUtil.format(newValue)
            }

            HStack {
                Button("回到今天") {
                    selectedDateString = todayString
                    if let d = DateUtil.parse(todayString) {
                        pickerDate = d
                    }
                    onDone()
                }
                .controlSize(.small)
                Spacer()
                Button("确定") {
                    onDone()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(10)
        .frame(width: 260)
        .onAppear {
            if let d = DateUtil.parse(selectedDateString) {
                pickerDate = d
            }
        }
    }
}
