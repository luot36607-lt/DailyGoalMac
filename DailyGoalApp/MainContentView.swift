import SwiftUI
import AppKit

enum MainTab: Int, CaseIterable, Identifiable {
    case daily = 0
    case goals = 1
    case stats = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .daily: return "每日任务"
        case .goals: return "学习目标"
        case .stats: return "统计日历"
        }
    }

    var icon: String {
        switch self {
        case .daily: return "checklist"
        case .goals: return "target"
        case .stats: return "calendar"
        }
    }
}

struct MainContentView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var settings: WindowSettings
    @EnvironmentObject var timer: FocusTimer
    @Environment(\.collapseState) private var collapseState

    @State private var selectedTab: MainTab = {
        let initial = UserDefaults.standard.integer(forKey: "snapshotTab")
        return MainTab(rawValue: initial) ?? .daily
    }()
    @State private var goalFilterForStats: UUID? = nil
    @State private var showResetConfirm = false

    var body: some View {
        let globalStats = store.stats()
        VStack(spacing: 0) {
            // MARK: 顶部标题与常驻窗口快捷工具栏
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "target")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.accentColor)

                    Text("每日目标")
                        .font(.system(size: 14.5, weight: .bold))

                    if globalStats.currentStreak > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 10))
                            Text("\(globalStats.currentStreak)天")
                                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.16), in: Capsule())
                        .foregroundStyle(.orange)
                        .help("当前连续达标 \(globalStats.currentStreak) 天（请假与休息不断签）")
                    }
                }
                .padding(.leading, (!settings.translucent) ? 56 : 2) // 留出不透明模式下左上角红黄绿窗口按钮的空间

                Spacer(minLength: 4)

                // 1. 专注计时器快捷开关
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        settings.showTimerBar.toggle()
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: (timer.isRunning || timer.isPaused) ? "timer.circle.fill" : "timer")
                            .font(.system(size: 13))
                        if timer.isRunning || timer.isPaused {
                            Text(timer.formattedRemaining)
                                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        }
                    }
                    .foregroundStyle((timer.isRunning || timer.isPaused || settings.showTimerBar) ? Color.orange : Color.secondary)
                }
                .buttonStyle(.borderless)
                .help("开启 / 隐藏专注番茄钟")

                // 2. 深浅色快捷切换菜单按钮（用户重点需求：直观切换浅色 / 深色 / 跟随系统）
                Menu {
                    ForEach(ThemeMode.allCases) { mode in
                        Button {
                            settings.themeMode = mode
                        } label: {
                            HStack {
                                Label(mode.title, systemImage: mode.icon)
                                if settings.themeMode == mode {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Image(systemName: settings.themeMode.icon)
                        .font(.system(size: 13))
                        .foregroundStyle(settings.themeMode == .light ? .orange : (settings.themeMode == .dark ? .indigo : .secondary))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("外观深浅色设置（当前：\(settings.themeMode.title)）")

                // 3. 全局设置菜单
                Menu {
                    settingsMenuContent
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("窗口模式、达标规则、数据备份与退出")

                // 4. 一键缩小成窄条
                if let collapseState {
                    Button {
                        collapseState.collapse()
                    } label: {
                        Image(systemName: "arrow.down.right.and.arrow.up.left")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .help("缩小成一条迷你悬浮栏（双击窄条可恢复）")
                }

                // 5. 钉住置顶开关
                Button {
                    if settings.desktopMode {
                        settings.desktopMode = false
                        settings.pinned = true
                    } else {
                        settings.pinned.toggle()
                    }
                } label: {
                    Image(systemName: settings.pinned && !settings.desktopMode ? "pin.fill" : "pin.slash")
                        .font(.system(size: 12.5))
                        .foregroundStyle(settings.pinned && !settings.desktopMode ? Color.accentColor : .secondary)
                }
                .buttonStyle(.borderless)
                .help(settings.pinned && !settings.desktopMode ? "已钉在最前面（点击取消置顶）" : "点击钉在桌面最前面")
            }
            .padding(.horizontal, 12)
            .padding(.top, settings.translucent ? 12 : 8)
            .padding(.bottom, 8)

            // MARK: 三栏导航切换器（每日任务 / 学习目标 / 统计日历）
            HStack(spacing: 4) {
                ForEach(MainTab.allCases) { tab in
                    let isSelected = (selectedTab == tab)
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            selectedTab = tab
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                            Text(tab.title)
                                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.clear)
                        )
                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            if settings.showTimerBar {
                FocusTimerBarView()
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }

            Divider()

            // MARK: 主页面内容区
            Group {
                switch selectedTab {
                case .daily:
                    TodayScheduleView(
                        onJumpToGoal: { gid in
                            goalFilterForStats = gid
                            selectedTab = .goals
                        },
                        onJumpToCalendar: {
                            selectedTab = .stats
                        }
                    )
                case .goals:
                    GoalsView(
                        onViewGoalStats: { gid in
                            goalFilterForStats = gid
                            selectedTab = .stats
                        }
                    )
                case .stats:
                    CalendarStatsView(
                        selectedGoalFilter: $goalFilterForStats,
                        onOpenDateInDaily: { dateStr in
                            store.selectedDate = dateStr
                            selectedTab = .daily
                        }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(AdaptiveWindowBackground())
        .background {
            Button("") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
                .hidden()
        }
        .alert("确认清空所有学习目标与任务记录？", isPresented: $showResetConfirm) {
            Button("取消", role: .cancel) {}
            Button("清空数据", role: .destructive) {
                store.clearAllData()
            }
        } message: {
            Text("清空后将移除所有学习目标、每日任务与历史统计记录（建议先导出 JSON 备份）。")
        }
    }

    // MARK: - 设置菜单内容

    @ViewBuilder
    private var settingsMenuContent: some View {
        Menu("外观深浅色（\(settings.themeMode.title)）") {
            ForEach(ThemeMode.allCases) { mode in
                Toggle(isOn: Binding(
                    get: { settings.themeMode == mode },
                    set: { if $0 { settings.themeMode = mode } }
                )) {
                    Label(mode.title, systemImage: mode.icon)
                }
            }
        }

        Divider()

        Toggle("钉住置顶（一直在最前面）", isOn: Binding(
            get: { settings.pinned && !settings.desktopMode },
            set: { val in
                if val { settings.desktopMode = false }
                settings.pinned = val
            }
        ))

        Toggle("桌面贴合模式（贴在桌面壁纸上）", isOn: $settings.desktopMode)

        Toggle("半透明背景（桌面小组件毛玻璃）", isOn: $settings.translucent)

        if settings.translucent {
            Menu("毛玻璃衬底浓度") {
                ForEach(0..<WindowSettings.glassTintLabels.count, id: \.self) { idx in
                    Toggle(WindowSettings.glassTintLabels[idx], isOn: Binding(
                        get: { settings.glassTintLevel == idx },
                        set: { if $0 { settings.glassTintLevel = idx } }
                    ))
                }
            }
        }

        Divider()

        Menu("每日达标判定门槛（当前 \(store.passThresholdPercent)%）") {
            ForEach([100, 80, 60], id: \.self) { pct in
                Toggle(pct == 100 ? "100%（全部任务满次数算达标）" : "完成 ≥ \(pct)% 总次数算达标", isOn: Binding(
                    get: { store.passThresholdPercent == pct },
                    set: { if $0 { store.passThresholdPercent = pct } }
                ))
            }
        }

        Toggle("在程序坞（Dock）显示图标", isOn: $settings.showInDock)

        Toggle("开机自动启动", isOn: Binding(
            get: { LoginItemHelper.isEnabled },
            set: { LoginItemHelper.setEnabled($0) }
        ))

        Divider()

        Button("导出数据备份（JSON）…") {
            store.exportBackupInteractive()
        }
        Button("导入数据备份（JSON）…") {
            store.importBackupInteractive()
        }
        Button("载入示例目标与任务") {
            store.loadSampleData()
        }
        Button("清空全部数据…", role: .destructive) {
            showResetConfirm = true
        }

        Divider()

        Button("退出每日目标 (⌘Q)") {
            NSApp.terminate(nil)
        }
    }
}
