import SwiftUI

enum GoalListFilter: String, CaseIterable, Identifiable {
    case active = "进行中"
    case completed = "已完成"
    case all = "全部"

    var id: String { rawValue }
}

struct GoalsView: View {
    @EnvironmentObject var store: AppStore
    var onViewGoalStats: (UUID) -> Void

    @State private var filter: GoalListFilter = .active

    private var filteredGoals: [LearningGoal] {
        switch filter {
        case .active:
            return store.goals.filter { $0.status == .active || $0.status == .paused }
        case .completed:
            return store.goals.filter { $0.status == .completed }
        case .all:
            return store.goals
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // 顶部筛选与新建目标栏
            HStack(spacing: 6) {
                ForEach(GoalListFilter.allCases) { item in
                    let selected = (filter == item)
                    Button {
                        filter = item
                    } label: {
                        Text(item.rawValue)
                            .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(selected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.045))
                            )
                            .foregroundStyle(selected ? Color.accentColor : .secondary)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button {
                    EditorWindowLauncher.openGoalEditor()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "plus")
                            .font(.system(size: 10.5, weight: .bold))
                        Text("新建目标")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4.5)
                    .background(Color.accentColor, in: Capsule())
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)

            Divider()

            ScrollView {
                if filteredGoals.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "target")
                            .font(.system(size: 30))
                            .foregroundStyle(.secondary.opacity(0.6))
                        Text(filter == .completed ? "还没有已完成的学习目标" : "设定你的第一个阶段性学习目标")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text("可拆解多个子目标（里程碑）并与每日任务联动计数")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                        if filter != .completed {
                            Button("创建学习目标") {
                                EditorWindowLauncher.openGoalEditor()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
                } else {
                    VStack(spacing: 12) {
                        ForEach(filteredGoals) { goal in
                            GoalDetailCardView(
                                goal: goal,
                                onViewStats: { onViewGoalStats(goal.id) }
                            )
                        }
                    }
                    .padding(12)
                }
            }
        }
    }
}

// MARK: - 单个学习目标详情卡片

struct GoalDetailCardView: View {
    @EnvironmentObject var store: AppStore
    let goal: LearningGoal
    var onViewStats: () -> Void

    @State private var expandMilestones: Bool = true
    @State private var showDeleteAlert: Bool = false

    var body: some View {
        let accent = goal.color.swiftUIColor
        let progress = store.goalProgress(goal)
        let goalStats = store.stats(from: goal.startDate, to: max(store.today, store.selectedDate), goalFilter: goal.id)
        let linkedTasks = store.tasks.filter { $0.goalID == goal.id }

        VStack(alignment: .leading, spacing: 10) {
            // 1. 头部：图标 + 标题 + 状态标签 + 菜单
            HStack(alignment: .top, spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(accent.opacity(0.16))
                        .frame(width: 34, height: 34)
                    Image(systemName: goal.icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(goal.title)
                            .font(.system(size: 14, weight: .bold))
                            .lineLimit(2)

                        Text(goal.status.label)
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(goal.status.badgeColor.opacity(0.16), in: Capsule())
                            .foregroundStyle(goal.status.badgeColor)
                    }

                    HStack(spacing: 8) {
                        Text("\(DateUtil.displayShort(goal.startDate)) 开始")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)

                        if let ddl = goal.deadline, !ddl.isEmpty {
                            let remain = DateUtil.daysBetween(store.today, ddl)
                            Text(remain >= 0 ? "截止 \(DateUtil.displayShort(ddl))（剩 \(remain) 天）" : "已超期 \(-remain) 天")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(remain < 0 && goal.status == .active ? .red : .secondary)
                        }
                    }
                }

                Spacer(minLength: 4)

                Menu {
                    Button("编辑学习目标与里程碑…") {
                        EditorWindowLauncher.openGoalEditor(editingGoal: goal)
                    }
                    Button("在此目标下添加每日任务…") {
                        EditorWindowLauncher.openTaskEditor(initialDate: store.selectedDate, preselectedGoalID: goal.id)
                    }
                    Button("查看该目标统计日历") {
                        onViewStats()
                    }
                    Divider()
                    if goal.status != .completed {
                        Button("标记目标为「已完成」") {
                            var updated = goal
                            updated.status = .completed
                            store.upsertGoal(updated)
                        }
                    } else {
                        Button("重新设为「进行中」") {
                            var updated = goal
                            updated.status = .active
                            store.upsertGoal(updated)
                        }
                    }
                    if goal.status != .paused && goal.status == .active {
                        Button("暂停目标") {
                            var updated = goal
                            updated.status = .paused
                            store.upsertGoal(updated)
                        }
                    }
                    if goal.status != .archived {
                        Button("归档目标") {
                            var updated = goal
                            updated.status = .archived
                            store.upsertGoal(updated)
                        }
                    }
                    Divider()
                    Button("删除学习目标…", role: .destructive) {
                        showDeleteAlert = true
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }

            if !goal.note.isEmpty {
                Text(goal.note)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }

            // 2. 总进度条
            VStack(spacing: 4) {
                HStack {
                    Text("目标综合进度")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if goal.expectedStudyCount > 0 {
                        Text("学习次数 \(goalStats.totalStudyCount)/\(goal.expectedStudyCount) · ")
                            .font(.system(size: 10.5).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Text("\(Int(round(progress * 100)))%")
                        .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(accent)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(accent.opacity(0.14))
                        Capsule()
                            .fill(accent)
                            .frame(width: max(0, geo.size.width * progress))
                            .animation(.easeInOut(duration: 0.22), value: progress)
                    }
                }
                .frame(height: 7)
            }

            // 3. 该目标关联的五维统计胶囊（学习次数 / 达标 / 未达标 / 请假 / 休息）
            HStack(spacing: 4) {
                GoalMetricChip(label: "学习", value: "\(goalStats.totalStudyCount)次", color: accent)
                GoalMetricChip(label: "达标", value: "\(goalStats.achievedCount)天", color: DayEvaluatedStatus.achieved.color)
                GoalMetricChip(label: "未达", value: "\(goalStats.unachievedCount)天", color: DayEvaluatedStatus.unachieved.color)
                GoalMetricChip(
                    label: "请假",
                    value: goal.maxLeaveCount > 0 ? "\(goalStats.leaveCount)/\(goal.maxLeaveCount)" : "\(goalStats.leaveCount)次",
                    color: DayEvaluatedStatus.leave.color
                )
                GoalMetricChip(
                    label: "休息",
                    value: goal.maxRestCount > 0 ? "\(goalStats.restCount)/\(goal.maxRestCount)" : "\(goalStats.restCount)次",
                    color: DayEvaluatedStatus.rest.color
                )
            }

            // 4. 里程碑（子目标）列表，支持次数推进
            if !goal.milestones.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    let doneCount = goal.milestones.filter(\.isCompleted).count
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            expandMilestones.toggle()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: expandMilestones ? "chevron.down" : "chevron.right")
                                .font(.system(size: 9.5, weight: .bold))
                            Text("阶段子目标（已完成 \(doneCount)/\(goal.milestones.count)）")
                                .font(.system(size: 11.5, weight: .semibold))
                            Spacer()
                        }
                        .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)

                    if expandMilestones {
                        VStack(spacing: 5) {
                            ForEach(goal.milestones) { ms in
                                MilestoneRowView(goalID: goal.id, milestone: ms, accent: accent)
                            }
                        }
                    }
                }
                .padding(8)
                .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 8))
            }

            // 5. 底部关联每日任务与快捷操作栏
            HStack {
                Label("已关联 \(linkedTasks.count) 项每日任务", systemImage: "link")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    onViewStats()
                } label: {
                    Text("统计日历")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)

                Text("·").foregroundStyle(.tertiary)

                Button {
                    EditorWindowLauncher.openTaskEditor(initialDate: store.selectedDate, preselectedGoalID: goal.id)
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "plus.circle.fill")
                        Text("关联每日任务")
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(accent)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(accent.opacity(0.28), lineWidth: 1)
        )
        .alert("确认删除学习目标「\(goal.title)」？", isPresented: $showDeleteAlert) {
            Button("取消", role: .cancel) {}
            Button("删除目标", role: .destructive) {
                store.deleteGoal(goal.id)
            }
        } message: {
            Text("关联的每日任务不会被删除，只会解除目标绑定。")
        }
    }
}

struct GoalMetricChip: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        HStack(spacing: 3) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
    }
}

struct MilestoneRowView: View {
    @EnvironmentObject var store: AppStore
    let goalID: UUID
    let milestone: Milestone
    let accent: Color

    var body: some View {
        let done = milestone.isCompleted
        HStack(spacing: 7) {
            Button {
                store.toggleMilestone(goalID: goalID, milestoneID: milestone.id)
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14))
                    .foregroundStyle(done ? DayEvaluatedStatus.achieved.color : accent)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 1) {
                Text(milestone.title)
                    .font(.system(size: 12, weight: done ? .regular : .medium))
                    .strikethrough(done, color: .secondary)
                    .foregroundStyle(done ? .secondary : .primary)
                    .lineLimit(1)
                if let due = milestone.dueDate, !due.isEmpty {
                    Text("节点：\(DateUtil.displayShort(due))")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer(minLength: 4)

            HStack(spacing: 3) {
                Button {
                    store.stepMilestone(goalID: goalID, milestoneID: milestone.id, delta: -1)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 8.5, weight: .bold))
                        .frame(width: 16, height: 18)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .disabled(milestone.completedCount == 0)

                Text("\(milestone.completedCount)/\(milestone.targetCount)\(milestone.unit)")
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(done ? DayEvaluatedStatus.achieved.color : accent)
                    .padding(.horizontal, 4)

                Button {
                    store.stepMilestone(goalID: goalID, milestoneID: milestone.id, delta: 1)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 8.5, weight: .bold))
                        .frame(width: 16, height: 18)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 2)
    }
}
