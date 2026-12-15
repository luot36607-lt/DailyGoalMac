import SwiftUI
import AppKit

// MARK: - 独立编辑窗口启动器

enum EditorWindowLauncher {
    static func openTaskEditor(editingTask: DailyTask? = nil, initialDate: String, preselectedGoalID: UUID? = nil) {
        let title = editingTask == nil ? "新建每日任务" : "编辑每日任务"
        AppDelegate.shared?.openEditorWindow(title: title, size: NSSize(width: 460, height: 540)) { close in
            TaskEditorView(
                editingTask: editingTask,
                contextDate: initialDate,
                preselectedGoalID: preselectedGoalID,
                onClose: close
            )
        }
    }

    static func openGoalEditor(editingGoal: LearningGoal? = nil) {
        let title = editingGoal == nil ? "新建学习目标" : "编辑学习目标"
        AppDelegate.shared?.openEditorWindow(title: title, size: NSSize(width: 500, height: 610)) { close in
            GoalEditorView(
                editingGoal: editingGoal,
                onClose: close
            )
        }
    }
}

// MARK: - 每日任务编辑器（含达成次数、单位、目标&里程碑联动、日期与重复规则）

struct TaskEditorView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var settings: WindowSettings

    let editingTask: DailyTask?
    let contextDate: String
    let preselectedGoalID: UUID?
    let onClose: () -> Void

    @State private var title: String = ""
    @State private var note: String = ""
    @State private var targetCount: Int = 1
    @State private var unit: String = "次"
    @State private var priority: TaskPriority = .normal
    @State private var selectedGoalID: UUID? = nil
    @State private var selectedMilestoneID: UUID? = nil

    @State private var repeatKind: RepeatKind = .daily
    @State private var customWeekdays: Set<Int> = [1, 3, 5]
    @State private var intervalDays: Int = 2
    @State private var startDateObj: Date = Date()
    @State private var hasEndDate: Bool = false
    @State private var endDateObj: Date = Date()

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // 1. 任务名称与备注
                    VStack(alignment: .leading, spacing: 6) {
                        Text("任务名称")
                            .font(.system(size: 12, weight: .semibold))
                        TextField("例如：核心词汇巩固、听力精听、算法专题训练…", text: $title)
                            .textFieldStyle(.roundedBorder)
                    }

                    // 2. 每日需要达成的次数与单位（核心需求）
                    VStack(alignment: .leading, spacing: 8) {
                        Text("每日需达成次数")
                            .font(.system(size: 12, weight: .semibold))

                        HStack(spacing: 10) {
                            Stepper(value: $targetCount, in: 1...99) {
                                HStack(spacing: 4) {
                                    Text("目标：")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                    Text("\(targetCount)")
                                        .font(.system(size: 15, weight: .bold).monospacedDigit())
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                            .frame(width: 120)

                            // 常用次数快捷点选
                            HStack(spacing: 4) {
                                ForEach([1, 2, 3, 4, 5], id: \.self) { n in
                                    Button("\(n)") {
                                        targetCount = n
                                    }
                                    .font(.system(size: 11, weight: targetCount == n ? .bold : .regular))
                                    .frame(width: 24, height: 22)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5)
                                            .fill(targetCount == n ? Color.accentColor : Color.primary.opacity(0.06))
                                    )
                                    .foregroundStyle(targetCount == n ? .white : .primary)
                                    .buttonStyle(.plain)
                                }
                            }

                            Spacer()

                            HStack(spacing: 4) {
                                Text("单位")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                Menu {
                                    ForEach(DailyTask.commonUnits, id: \.self) { u in
                                        Button(u) { unit = u }
                                    }
                                } label: {
                                    HStack(spacing: 3) {
                                        Text(unit)
                                        Image(systemName: "chevron.down").font(.system(size: 9))
                                    }
                                    .font(.system(size: 12, weight: .medium))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                                }
                                .menuStyle(.borderlessButton)
                                .menuIndicator(.hidden)
                            }
                        }
                    }
                    .padding(10)
                    .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))

                    // 3. 关联学习目标与里程碑联动
                    VStack(alignment: .leading, spacing: 8) {
                        Text("关联学习目标（联动累计该目标学习次数与进度）")
                            .font(.system(size: 12, weight: .semibold))

                        Picker("关联目标", selection: $selectedGoalID) {
                            Text("不关联学习目标").tag(UUID?.none)
                            ForEach(store.goals.filter { $0.status != .archived }) { g in
                                Text(g.title).tag(UUID?.some(g.id))
                            }
                        }
                        .labelsHidden()
                        .onChange(of: selectedGoalID) { _, newGoalID in
                            if let gid = newGoalID,
                               let g = store.goal(for: gid),
                               !g.milestones.contains(where: { $0.id == selectedMilestoneID }) {
                                selectedMilestoneID = nil
                            } else if newGoalID == nil {
                                selectedMilestoneID = nil
                            }
                        }

                        if let gid = selectedGoalID,
                           let goal = store.goal(for: gid),
                           !goal.milestones.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("联动阶段子目标（当日满次数达成时自动给子目标 +1）")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                Picker("关联子目标", selection: $selectedMilestoneID) {
                                    Text("不绑定具体子目标").tag(UUID?.none)
                                    ForEach(goal.milestones) { ms in
                                        Text("\(ms.title) (\(ms.completedCount)/\(ms.targetCount)\(ms.unit))")
                                            .tag(UUID?.some(ms.id))
                                    }
                                }
                                .labelsHidden()
                            }
                        }
                    }

                    // 4. 日期与重复规则
                    VStack(alignment: .leading, spacing: 8) {
                        Text("日期与重复频率")
                            .font(.system(size: 12, weight: .semibold))

                        HStack(spacing: 12) {
                            DatePicker(
                                repeatKind == .once ? "任务日期：" : "起始日期：",
                                selection: $startDateObj,
                                displayedComponents: [.date]
                            )
                            .font(.system(size: 12))

                            Spacer()

                            Picker("优先级", selection: $priority) {
                                ForEach(TaskPriority.allCases) { p in
                                    Text(p.label).tag(p)
                                }
                            }
                            .frame(width: 125)
                            .font(.system(size: 12))
                        }

                        Picker("重复方式：", selection: $repeatKind) {
                            ForEach(RepeatKind.allCases) { rk in
                                Text(rk.label).tag(rk)
                            }
                        }
                        .font(.system(size: 12))

                        if repeatKind == .customWeekdays {
                            HStack(spacing: 5) {
                                ForEach(1...7, id: \.self) { wd in
                                    let on = customWeekdays.contains(wd)
                                    Button("周\(DateUtil.weekdayShort(wd))") {
                                        if on && customWeekdays.count > 1 {
                                            customWeekdays.remove(wd)
                                        } else {
                                            customWeekdays.insert(wd)
                                        }
                                    }
                                    .font(.system(size: 11, weight: on ? .semibold : .regular))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 4)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(on ? Color.accentColor : Color.primary.opacity(0.06))
                                    )
                                    .foregroundStyle(on ? .white : .primary)
                                    .buttonStyle(.plain)
                                }
                            }
                        } else if repeatKind == .intervalDays {
                            Stepper("每隔 \(intervalDays) 天重复一次", value: $intervalDays, in: 2...60)
                                .font(.system(size: 12))
                        }

                        if repeatKind != .once {
                            HStack(spacing: 10) {
                                Toggle("设置结束日期", isOn: $hasEndDate)
                                    .font(.system(size: 12))
                                if hasEndDate {
                                    DatePicker("", selection: $endDateObj, in: startDateObj..., displayedComponents: [.date])
                                        .labelsHidden()
                                }
                            }
                        }
                    }
                    .padding(10)
                    .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))

                    // 5. 备注说明
                    VStack(alignment: .leading, spacing: 6) {
                        Text("执行要点 / 备注（选填）")
                            .font(.system(size: 12, weight: .semibold))
                        TextEditor(text: $note)
                            .font(.system(size: 12))
                            .frame(height: 64)
                            .padding(4)
                            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                            )
                    }
                }
                .padding(16)
            }

            Divider()

            // 底部保存按钮栏
            HStack(spacing: 8) {
                Button("取消") {
                    onClose()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                if let existing = editingTask, existing.isRecurring {
                    Button("仅修改 \(DateUtil.displayShort(contextDate)) 当天") {
                        saveSingleDayOverride(for: existing)
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                Button(editingTask == nil ? "创建任务" : "保存任务") {
                    saveFullTask()
                }
                .buttonStyle(.borderedProminent)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
        }
        .preferredColorScheme(settings.themeMode.colorScheme)
        .onAppear(perform: populateInitialValues)
    }

    private func populateInitialValues() {
        if let t = editingTask {
            title = t.effectiveTitle(on: contextDate)
            note = t.effectiveNote(on: contextDate)
            targetCount = t.effectiveTargetCount(on: contextDate)
            unit = t.effectiveUnit(on: contextDate)
            priority = t.priority
            selectedGoalID = t.goalID
            selectedMilestoneID = t.milestoneID
            repeatKind = t.repeatRule.kind
            if !t.repeatRule.weekdays.isEmpty {
                customWeekdays = t.repeatRule.weekdays
            }
            intervalDays = max(2, t.repeatRule.interval)
            startDateObj = DateUtil.parse(t.startDate) ?? Date()
            if let end = t.endDate, let d = DateUtil.parse(end) {
                hasEndDate = true
                endDateObj = d
            } else {
                hasEndDate = false
                endDateObj = DateUtil.calendar.date(byAdding: .day, value: 30, to: startDateObj) ?? Date()
            }
        } else {
            selectedGoalID = preselectedGoalID
            startDateObj = DateUtil.parse(contextDate) ?? Date()
            endDateObj = DateUtil.calendar.date(byAdding: .day, value: 30, to: startDateObj) ?? Date()
            repeatKind = .daily
        }
    }

    private func saveSingleDayOverride(for existing: DailyTask) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.overrideTaskOnSingleDay(
            taskID: existing.id,
            date: contextDate,
            title: trimmed,
            targetCount: targetCount,
            unit: unit,
            note: note
        )
        onClose()
    }

    private func saveFullTask() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let startStr = DateUtil.format(startDateObj)
        let endStr: String? = (repeatKind != .once && hasEndDate) ? max(startStr, DateUtil.format(endDateObj)) : nil

        let rule = TaskRepeatRule(
            kind: repeatKind,
            weekdays: repeatKind == .customWeekdays ? (customWeekdays.isEmpty ? [1] : customWeekdays) : [],
            interval: max(2, intervalDays)
        )

        var model = editingTask ?? DailyTask(title: trimmed, createdAt: store.today)
        model.title = trimmed
        model.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        model.targetCount = max(1, targetCount)
        model.unit = unit.isEmpty ? "次" : unit
        model.priority = priority
        model.goalID = selectedGoalID
        model.milestoneID = selectedGoalID == nil ? nil : selectedMilestoneID
        model.startDate = startStr
        model.endDate = endStr
        model.repeatRule = rule
        // 若全局保存则清理当天同字段覆盖，以新配置为准
        model.overrides[contextDate] = nil

        store.upsertTask(model)
        onClose()
    }
}

// MARK: - 学习目标编辑器（含阶段里程碑拆解、目标学习次数与请假/休息参考上限）

struct GoalEditorView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var settings: WindowSettings

    let editingGoal: LearningGoal?
    let onClose: () -> Void

    @State private var title: String = ""
    @State private var note: String = ""
    @State private var icon: String = "graduationcap.fill"
    @State private var color: GoalColor = .blue
    @State private var startDateObj: Date = Date()
    @State private var hasDeadline: Bool = true
    @State private var deadlineObj: Date = Date()
    @State private var expectedStudyCount: Int = 30
    @State private var maxLeaveCount: Int = 3
    @State private var maxRestCount: Int = 4
    @State private var milestones: [Milestone] = []

    @State private var newMilestoneTitle: String = ""
    @State private var newMilestoneTarget: Int = 5
    @State private var newMilestoneUnit: String = "次"

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // 1. 名称与图标配色
                    VStack(alignment: .leading, spacing: 8) {
                        Text("学习目标名称")
                            .font(.system(size: 12, weight: .semibold))
                        TextField("例如：雅思 7.5 冲刺、SwiftUI 独立开发实战、考研数学一轮…", text: $title)
                            .textFieldStyle(.roundedBorder)

                        HStack(spacing: 12) {
                            // 颜色选择
                            HStack(spacing: 6) {
                                ForEach(GoalColor.allCases) { c in
                                    Button {
                                        color = c
                                    } label: {
                                        Circle()
                                            .fill(c.swiftUIColor)
                                            .frame(width: 20, height: 20)
                                            .overlay(
                                                Circle()
                                                    .strokeBorder(Color.white, lineWidth: color == c ? 2.5 : 0)
                                                    .padding(2)
                                            )
                                            .shadow(color: color == c ? c.swiftUIColor.opacity(0.6) : .clear, radius: 3)
                                    }
                                    .buttonStyle(.plain)
                                    .help(c.name)
                                }
                            }

                            Spacer()
                        }

                        // 图标选择
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(LearningGoal.presetIcons, id: \.self) { ic in
                                    let sel = (icon == ic)
                                    Button {
                                        icon = ic
                                    } label: {
                                        Image(systemName: ic)
                                            .font(.system(size: 13, weight: .semibold))
                                            .frame(width: 28, height: 28)
                                            .background(
                                                RoundedRectangle(cornerRadius: 7)
                                                    .fill(sel ? color.swiftUIColor : Color.primary.opacity(0.06))
                                            )
                                            .foregroundStyle(sel ? .white : .primary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    // 2. 起止日期与目标学习次数 / 请假休息额度
                    VStack(alignment: .leading, spacing: 8) {
                        Text("周期、目标学习次数与请假/休息参考额度")
                            .font(.system(size: 12, weight: .semibold))

                        HStack(spacing: 12) {
                            DatePicker("开始日期：", selection: $startDateObj, displayedComponents: [.date])
                                .font(.system(size: 12))

                            Toggle("设截止日期", isOn: $hasDeadline)
                                .font(.system(size: 12))

                            if hasDeadline {
                                DatePicker("", selection: $deadlineObj, in: startDateObj..., displayedComponents: [.date])
                                    .labelsHidden()
                            }
                        }

                        Divider()

                        HStack(spacing: 14) {
                            Stepper(value: $expectedStudyCount, in: 0...9999, step: 5) {
                                Text("期望学习：\(expectedStudyCount == 0 ? "不限" : "\(expectedStudyCount)次")")
                                    .font(.system(size: 11.5).monospacedDigit())
                            }

                            Stepper(value: $maxLeaveCount, in: 0...99) {
                                Text("请假额度：\(maxLeaveCount == 0 ? "不限" : "\(maxLeaveCount)次")")
                                    .font(.system(size: 11.5).monospacedDigit())
                            }

                            Stepper(value: $maxRestCount, in: 0...99) {
                                Text("休息额度：\(maxRestCount == 0 ? "不限" : "\(maxRestCount)次")")
                                    .font(.system(size: 11.5).monospacedDigit())
                            }
                        }
                    }
                    .padding(10)
                    .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))

                    // 3. 阶段子目标（里程碑）拆解与次数设定
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("拆解阶段子目标 / 里程碑（每项可设需达成次数）")
                                .font(.system(size: 12, weight: .semibold))
                            Spacer()
                            Text("共 \(milestones.count) 项")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }

                        if !milestones.isEmpty {
                            VStack(spacing: 6) {
                                ForEach($milestones) { $ms in
                                    HStack(spacing: 6) {
                                        Image(systemName: "flag.fill")
                                            .font(.system(size: 10))
                                            .foregroundStyle(color.swiftUIColor)

                                        TextField("子目标名称", text: $ms.title)
                                            .textFieldStyle(.roundedBorder)
                                            .font(.system(size: 12))

                                        Stepper(value: $ms.targetCount, in: 1...999) {
                                            Text("\(ms.targetCount)\(ms.unit)")
                                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                                .frame(width: 44, alignment: .trailing)
                                        }

                                        Button {
                                            let idToRemove = ms.id
                                            milestones.removeAll { $0.id == idToRemove }
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 11))
                                                .foregroundStyle(.red.opacity(0.8))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }

                        // 新增一条子目标输入行
                        HStack(spacing: 6) {
                            TextField("输入新子目标（如：刷完高频词库），回车添加…", text: $newMilestoneTitle)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12))
                                .onSubmit { appendMilestone() }

                            Stepper(value: $newMilestoneTarget, in: 1...999) {
                                Text("\(newMilestoneTarget)")
                                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                            }
                            .frame(width: 72)

                            Menu {
                                ForEach(["次", "轮", "章", "套", "篇", "个", "节"], id: \.self) { u in
                                    Button(u) { newMilestoneUnit = u }
                                }
                            } label: {
                                Text(newMilestoneUnit)
                                    .font(.system(size: 11.5))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()

                            Button("添加") {
                                appendMilestone()
                            }
                            .controlSize(.small)
                            .disabled(newMilestoneTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .padding(10)
                    .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))

                    // 4. 资料链接与备注
                    VStack(alignment: .leading, spacing: 6) {
                        Text("学习资料 / 目标备注（选填）")
                            .font(.system(size: 12, weight: .semibold))
                        TextEditor(text: $note)
                            .font(.system(size: 12))
                            .frame(height: 58)
                            .padding(4)
                            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                            )
                    }
                }
                .padding(16)
            }

            Divider()

            HStack {
                Button("取消") {
                    onClose()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button(editingGoal == nil ? "创建学习目标" : "保存修改") {
                    saveGoal()
                }
                .buttonStyle(.borderedProminent)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
        }
        .preferredColorScheme(settings.themeMode.colorScheme)
        .onAppear(perform: loadInitialGoal)
    }

    private func loadInitialGoal() {
        if let g = editingGoal {
            title = g.title
            note = g.note
            icon = g.icon
            color = g.color
            startDateObj = DateUtil.parse(g.startDate) ?? Date()
            if let ddl = g.deadline, let d = DateUtil.parse(ddl) {
                hasDeadline = true
                deadlineObj = d
            } else {
                hasDeadline = false
                deadlineObj = DateUtil.calendar.date(byAdding: .day, value: 30, to: startDateObj) ?? Date()
            }
            expectedStudyCount = g.expectedStudyCount
            maxLeaveCount = g.maxLeaveCount
            maxRestCount = g.maxRestCount
            milestones = g.milestones
        } else {
            startDateObj = DateUtil.parse(store.today) ?? Date()
            deadlineObj = DateUtil.calendar.date(byAdding: .day, value: 30, to: startDateObj) ?? Date()
        }
    }

    private func appendMilestone() {
        let trimmed = newMilestoneTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        milestones.append(
            Milestone(
                title: trimmed,
                targetCount: max(1, newMilestoneTarget),
                completedCount: 0,
                unit: newMilestoneUnit
            )
        )
        newMilestoneTitle = ""
        newMilestoneTarget = 1
    }

    private func saveGoal() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // 若输入框里还有未点“添加”的子目标草稿，顺手一并保存
        let pendingMilestone = newMilestoneTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        var finalMilestones = milestones.filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if !pendingMilestone.isEmpty {
            finalMilestones.append(
                Milestone(
                    title: pendingMilestone,
                    targetCount: max(1, newMilestoneTarget),
                    completedCount: 0,
                    unit: newMilestoneUnit
                )
            )
        }

        let startStr = DateUtil.format(startDateObj)
        let ddlStr: String? = hasDeadline ? max(startStr, DateUtil.format(deadlineObj)) : nil

        var model = editingGoal ?? LearningGoal(title: trimmed, createdAt: store.today)
        model.title = trimmed
        model.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        model.icon = icon
        model.color = color
        model.startDate = startStr
        model.deadline = ddlStr
        model.expectedStudyCount = max(0, expectedStudyCount)
        model.maxLeaveCount = max(0, maxLeaveCount)
        model.maxRestCount = max(0, maxRestCount)
        model.milestones = finalMilestones

        store.upsertGoal(model)
        onClose()
    }
}
