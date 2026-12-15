import AppKit
import SwiftUI
import ServiceManagement
import Combine

// MARK: - 窗口固定模式与全局外观设置

enum WindowPinMode: String {
    case pinned   // 钉在最前面 (.floating)
    case normal   // 普通窗口
    case desktop  // 贴在桌面图标上一层
}

final class WindowSettings: ObservableObject {
    static let shared = WindowSettings()

    @Published var pinned: Bool {
        didSet { UserDefaults.standard.set(pinned, forKey: "dg_pinned"); changed.send() }
    }
    @Published var desktopMode: Bool {
        didSet { UserDefaults.standard.set(desktopMode, forKey: "dg_desktopMode"); changed.send() }
    }
    @Published var translucent: Bool {
        didSet { UserDefaults.standard.set(translucent, forKey: "dg_translucent"); changed.send() }
    }
    @Published var glassTintLevel: Int {
        didSet { UserDefaults.standard.set(glassTintLevel, forKey: "dg_glassTintLevel"); changed.send() }
    }
    @Published var themeMode: ThemeMode {
        didSet { UserDefaults.standard.set(themeMode.rawValue, forKey: "dg_themeMode"); changed.send() }
    }
    @Published var showInDock: Bool {
        didSet { UserDefaults.standard.set(showInDock, forKey: "dg_showInDock"); dockChanged.send() }
    }
    @Published var showTimerBar: Bool {
        didSet { UserDefaults.standard.set(showTimerBar, forKey: "dg_showTimerBar") }
    }

    static let glassTintLabels = ["清透原样", "柔和衬底", "加深衬底（防壁纸刺眼）"]

    let changed = PassthroughSubject<Void, Never>()
    let dockChanged = PassthroughSubject<Void, Never>()

    var mode: WindowPinMode {
        desktopMode ? .desktop : (pinned ? .pinned : .normal)
    }

    private init() {
        UserDefaults.standard.register(defaults: [
            "dg_pinned": true,
            "dg_desktopMode": false,
            "dg_translucent": false,
            "dg_glassTintLevel": 1,
            "dg_themeMode": ThemeMode.system.rawValue,
            "dg_showInDock": true,
            "dg_showTimerBar": false
        ])
        self.pinned = UserDefaults.standard.bool(forKey: "dg_pinned")
        self.desktopMode = UserDefaults.standard.bool(forKey: "dg_desktopMode")
        self.translucent = UserDefaults.standard.bool(forKey: "dg_translucent")
        self.glassTintLevel = UserDefaults.standard.integer(forKey: "dg_glassTintLevel")
        let rawTheme = UserDefaults.standard.string(forKey: "dg_themeMode") ?? ThemeMode.system.rawValue
        if let debugTheme = UserDefaults.standard.string(forKey: "snapshotTheme"),
           let forced = ThemeMode(rawValue: debugTheme) {
            self.themeMode = forced
        } else {
            self.themeMode = ThemeMode(rawValue: rawTheme) ?? .system
        }
        self.showInDock = UserDefaults.standard.bool(forKey: "dg_showInDock")
        self.showTimerBar = UserDefaults.standard.bool(forKey: "dg_showTimerBar")
    }
}

// MARK: - 开机启动辅助（用户主动在设置中开关）

enum LoginItemHelper {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("DailyGoal 开机启动切换失败：\(error.localizedDescription)")
        }
    }
}

// MARK: - 窗口折叠成窄条状态管理

final class PanelCollapseState: ObservableObject {
    @Published var collapsed = false
    let autosaveName: String
    var normalMinSize: NSSize
    weak var panel: FloatingPanel?

    static let barHeight: CGFloat = 42

    init(autosaveName: String, normalMinSize: NSSize) {
        self.autosaveName = autosaveName
        self.normalMinSize = normalMinSize
    }

    private var frameKey: String { "dg_collapsedFrame_\(autosaveName)" }

    static func setTrafficLights(_ window: NSWindow, hidden: Bool) {
        for btn in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(btn)?.isHidden = hidden
        }
    }

    func restoreIfNeeded() {
        guard let p = panel, UserDefaults.standard.string(forKey: frameKey) != nil else { return }
        collapsed = true
        Self.setTrafficLights(p, hidden: true)
        p.minSize = NSSize(width: 240, height: Self.barHeight)
        p.maxSize = NSSize(width: 10_000, height: Self.barHeight)
        var f = p.frame
        if f.height != Self.barHeight {
            f.origin.y = f.maxY - Self.barHeight
            f.size.height = Self.barHeight
            p.setFrame(f, display: true)
        }
    }

    func toggle() {
        collapsed ? expand() : collapse()
    }

    func collapse() {
        guard let p = panel, !collapsed else { return }
        UserDefaults.standard.set(NSStringFromRect(p.frame), forKey: frameKey)
        p.makeFirstResponder(nil)
        collapsed = true
        Self.setTrafficLights(p, hidden: true)
        let f = p.frame
        p.minSize = NSSize(width: 240, height: Self.barHeight)
        p.maxSize = NSSize(width: 10_000, height: Self.barHeight)
        p.setFrame(NSRect(x: f.minX, y: f.maxY - Self.barHeight, width: f.width, height: Self.barHeight),
                   display: true, animate: true)
    }

    func expand() {
        guard let p = panel, collapsed else { return }
        let saved = UserDefaults.standard.string(forKey: frameKey).map(NSRectFromString)
        UserDefaults.standard.removeObject(forKey: frameKey)
        let targetSize = (saved?.size).flatMap { $0.height > Self.barHeight ? $0 : nil }
            ?? NSSize(width: max(360, p.frame.width), height: 600)
        p.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        p.minSize = normalMinSize
        let cur = p.frame
        var f = NSRect(x: cur.minX, y: cur.maxY - targetSize.height, width: targetSize.width, height: targetSize.height)
        if let visible = (p.screen ?? NSScreen.main)?.visibleFrame, f.minY < visible.minY {
            f.origin.y = visible.minY
        }
        collapsed = false
        Self.setTrafficLights(p, hidden: WindowSettings.shared.translucent)
        p.setFrame(f, display: true, animate: true)
    }
}

private struct CollapseStateEnvKey: EnvironmentKey {
    static let defaultValue: PanelCollapseState? = nil
}

extension EnvironmentValues {
    var collapseState: PanelCollapseState? {
        get { self[CollapseStateEnvKey.self] }
        set { self[CollapseStateEnvKey.self] = newValue }
    }
}

// MARK: - 桌面常驻浮动面板 NSPanel

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { !WindowSettings.shared.translucent }

    var collapseState: PanelCollapseState?

    override func sendEvent(_ event: NSEvent) {
        // 折叠为窄条时：按住左侧区域可拖动，双击可直接展开
        if event.type == .leftMouseDown, let st = collapseState, st.collapsed {
            let x = event.locationInWindow.x
            if x < frame.width - 48 {
                if event.clickCount >= 2 {
                    st.expand()
                } else {
                    performDrag(with: event)
                }
                return
            }
        }
        super.sendEvent(event)
    }
}

// MARK: - 应用生命周期与窗口控制器

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    static private(set) var shared: AppDelegate!

    var panel: FloatingPanel!
    private var statusItem: NSStatusItem!
    private var extraWindows: [NSWindow] = []
    private var cancellables = Set<AnyCancellable>()
    private var dayCheckTimer: Timer?
    private var hiddenForFullScreen = false

    private static let glassViewID = NSUserInterfaceItemIdentifier("DailyGoalGlassBackground")
    private static let glassTintID = NSUserInterfaceItemIdentifier("DailyGoalGlassTint")

    private static let titledMask: NSWindow.StyleMask = [
        .titled, .closable, .miniaturizable, .resizable, .fullSizeContentView, .nonactivatingPanel
    ]
    private static let borderlessGlassMask: NSWindow.StyleMask = [
        .borderless, .resizable, .nonactivatingPanel
    ]

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        applyDockPolicy(bringToFront: false)
        setupMainPanel()
        setupStatusItem()

        WindowSettings.shared.changed
            .receive(on: RunLoop.main)
            .sink { [weak self] in
                self?.applyWindowModeAndLook()
            }
            .store(in: &cancellables)

        WindowSettings.shared.dockChanged
            .receive(on: RunLoop.main)
            .sink { [weak self] in
                self?.applyDockPolicy(bringToFront: true)
            }
            .store(in: &cancellables)

        // 其他应用进入全屏空间时自动隐藏悬浮窗，退出全屏自动恢复
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(activeSpaceDidChange),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )

        // 零点跨天与系统唤醒自动刷新“今天”日期
        dayCheckTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            AppStore.shared.refreshToday()
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { _ in
            AppStore.shared.refreshToday()
        }

        #if DEBUG
        if let snapshotPath = UserDefaults.standard.string(forKey: "snapshot") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                guard let view = self?.panel.contentView,
                      let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
                    NSApp.terminate(nil)
                    return
                }
                view.cacheDisplay(in: view.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: snapshotPath))
                }
                NSApp.terminate(nil)
            }
        }
        #endif
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainPanel()
        return true
    }

    // MARK: - 主浮动窗口构建

    private func setupMainPanel() {
        let defaultSize = NSSize(width: 396, height: 620)
        let minSize = NSSize(width: 340, height: 430)
        let p = FloatingPanel(
            contentRect: NSRect(origin: .zero, size: defaultSize),
            styleMask: Self.titledMask,
            backing: .buffered,
            defer: false
        )
        p.title = "每日目标与任务"
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.isMovableByWindowBackground = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.minSize = minSize
        p.delegate = self

        let collapseState = PanelCollapseState(autosaveName: "DailyGoalMainPanel", normalMinSize: minSize)
        collapseState.panel = p
        p.collapseState = collapseState

        let container = NSView(frame: NSRect(origin: .zero, size: defaultSize))

        // 毛玻璃层（用于半透明桌面小组件模式）
        let visualEffect = NSVisualEffectView(frame: container.bounds)
        visualEffect.identifier = Self.glassViewID
        visualEffect.autoresizingMask = [.width, .height]
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.wantsLayer = true
        visualEffect.layer?.cornerRadius = 20
        visualEffect.layer?.masksToBounds = true
        container.addSubview(visualEffect)

        // 衬底调节层（提高亮/暗壁纸下的可读性）
        let tintOverlay = NSView(frame: container.bounds)
        tintOverlay.identifier = Self.glassTintID
        tintOverlay.autoresizingMask = [.width, .height]
        tintOverlay.wantsLayer = true
        tintOverlay.layer?.cornerRadius = 20
        tintOverlay.layer?.masksToBounds = true
        container.addSubview(tintOverlay)

        // SwiftUI 内容宿主
        let rootView = CollapsibleContainerView(state: collapseState) {
            MainContentView()
        }
        .environmentObject(AppStore.shared)
        .environmentObject(WindowSettings.shared)
        .environmentObject(FocusTimer.shared)

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.sizingOptions = []
        hostingView.frame = container.bounds
        hostingView.autoresizingMask = [.width, .height]
        container.addSubview(hostingView)

        p.contentView = container
        self.panel = p

        applyWindowModeAndLook()

        if !p.setFrameUsingName("DailyGoalMainPanel") {
            if let screen = NSScreen.main {
                let vf = screen.visibleFrame
                p.setFrameOrigin(NSPoint(x: vf.maxX - defaultSize.width - 18, y: vf.maxY - defaultSize.height - 18))
            }
        }
        p.setFrameAutosaveName("DailyGoalMainPanel")
        collapseState.restoreIfNeeded()
        p.orderFrontRegardless()
    }

    // MARK: - 外观（深浅色 + 半透明毛玻璃）与置顶层级应用

    func resolvedAppearance(for theme: ThemeMode) -> NSAppearance? {
        switch theme {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    private func isCurrentlyDarkAppearance() -> Bool {
        switch WindowSettings.shared.themeMode {
        case .light:
            return false
        case .dark:
            return true
        case .system:
            let match = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
            return match == .darkAqua
        }
    }

    func applyWindowModeAndLook() {
        guard let p = panel else { return }
        let settings = WindowSettings.shared
        let appearance = resolvedAppearance(for: settings.themeMode)
        NSApp.appearance = appearance
        p.appearance = appearance
        for w in extraWindows {
            w.appearance = appearance
        }

        // 1. 半透明小组件样式 vs 经典不透明圆角窗口
        let isGlass = settings.translucent
        let savedFrame = p.frame
        let desiredMask = isGlass ? Self.borderlessGlassMask : Self.titledMask
        if p.styleMask != desiredMask {
            p.styleMask = desiredMask
            if !isGlass {
                p.titleVisibility = .hidden
                p.titlebarAppearsTransparent = true
            }
            p.setFrame(savedFrame, display: true)
        }

        p.isMovableByWindowBackground = true
        p.hasShadow = true
        p.becomesKeyOnlyIfNeeded = isGlass
        p.isOpaque = !isGlass
        p.backgroundColor = isGlass ? .clear : .windowBackgroundColor
        PanelCollapseState.setTrafficLights(p, hidden: isGlass || p.collapseState?.collapsed == true)

        let isDark = isCurrentlyDarkAppearance()
        if let glass = p.contentView?.subviews.first(where: { $0.identifier == Self.glassViewID }) as? NSVisualEffectView {
            glass.isHidden = !isGlass
            glass.material = isDark ? .hudWindow : .popover
            glass.appearance = appearance
        }
        if let tintView = p.contentView?.subviews.first(where: { $0.identifier == Self.glassTintID }) {
            tintView.isHidden = !isGlass
            let level = max(0, min(2, settings.glassTintLevel))
            let alpha: CGFloat = [0.0, 0.22, 0.42][level]
            let color = isDark
                ? NSColor(white: 0.06, alpha: alpha)
                : NSColor(white: 0.98, alpha: alpha)
            tintView.layer?.backgroundColor = color.cgColor
        }
        p.invalidateShadow()

        // 2. 窗口层级（钉住置顶 / 普通窗口 / 贴在桌面图标层）
        switch settings.mode {
        case .pinned:
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone]
        case .normal:
            p.level = .normal
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone]
        case .desktop:
            p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        }

        if p.isVisible {
            p.orderFrontRegardless()
        }
        rebuildStatusMenu()
    }

    func applyDockPolicy(bringToFront: Bool) {
        let policy: NSApplication.ActivationPolicy = WindowSettings.shared.showInDock ? .regular : .accessory
        if NSApp.activationPolicy() != policy {
            NSApp.setActivationPolicy(policy)
        }
        if bringToFront, panel != nil {
            DispatchQueue.main.async {
                self.showMainPanel()
            }
        }
        rebuildStatusMenu()
    }

    func toggleMainPanel() {
        if panel.isVisible && (panel.isKeyWindow || WindowSettings.shared.mode != .normal) {
            panel.orderOut(nil)
        } else {
            showMainPanel()
        }
        rebuildStatusMenu()
    }

    func showMainPanel() {
        hiddenForFullScreen = false
        AppStore.shared.refreshToday()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
        rebuildStatusMenu()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if sender === panel {
            panel.orderOut(nil)
            rebuildStatusMenu()
            return false
        }
        extraWindows.removeAll { $0 === sender }
        return true
    }

    // MARK: - 独立编辑子窗口（新建/编辑目标、新建/编辑任务，不被置顶主面板遮挡）

    func openEditorWindow<V: View>(title: String, size: NSSize = NSSize(width: 460, height: 540), @ViewBuilder content: (_ close: @escaping () -> Void) -> V) {
        let win = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = title
        win.minSize = NSSize(width: min(380, size.width), height: min(360, size.height))
        win.isReleasedWhenClosed = false
        win.level = .floating
        win.appearance = resolvedAppearance(for: WindowSettings.shared.themeMode)
        win.delegate = self

        let closeAction: () -> Void = { [weak self, weak win] in
            guard let win else { return }
            win.close()
            self?.extraWindows.removeAll { $0 === win }
        }

        let hosted = content(closeAction)
            .environmentObject(AppStore.shared)
            .environmentObject(WindowSettings.shared)
            .environmentObject(FocusTimer.shared)

        win.contentView = NSHostingView(rootView: hosted)
        win.center()
        extraWindows.append(win)
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }

    // MARK: - 全屏空间自动避让

    @objc private func activeSpaceDidChange() {
        guard let p = panel else { return }
        if FullScreenDetector.isActive(on: p.screen) {
            if p.isVisible {
                p.orderOut(nil)
                hiddenForFullScreen = true
            }
        } else if hiddenForFullScreen {
            hiddenForFullScreen = false
            p.orderFrontRegardless()
        }
    }

    // MARK: - 菜单栏常驻图标与右键菜单

    private var statusMenu = NSMenu()

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "target", accessibilityDescription: "每日目标与任务")
            button.target = self
            button.action = #selector(handleStatusBarClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        rebuildStatusMenu()
    }

    private func rebuildStatusMenu() {
        let menu = NSMenu()
        guard panel != nil else { return }

        let toggleItem = NSMenuItem(
            title: panel.isVisible ? "隐藏主窗口" : "显示主窗口",
            action: #selector(menuToggleWindow),
            keyEquivalent: ""
        )
        menu.addItem(toggleItem)

        let collapseItem = NSMenuItem(
            title: panel.collapseState?.collapsed == true ? "展开窗口" : "折叠成迷你窄条",
            action: #selector(menuToggleCollapse),
            keyEquivalent: ""
        )
        menu.addItem(collapseItem)
        menu.addItem(.separator())

        // 深浅色外观子菜单
        let themeSubmenu = NSMenu()
        for mode in ThemeMode.allCases {
            let item = NSMenuItem(title: mode.title, action: #selector(menuSelectTheme(_:)), keyEquivalent: "")
            item.representedObject = mode.rawValue
            item.state = (WindowSettings.shared.themeMode == mode) ? .on : .off
            item.target = self
            themeSubmenu.addItem(item)
        }
        let themeRoot = NSMenuItem(title: "外观深浅色（\(WindowSettings.shared.themeMode.title)）", action: nil, keyEquivalent: "")
        themeRoot.submenu = themeSubmenu
        menu.addItem(themeRoot)

        let pinItem = NSMenuItem(title: "钉住置顶（一直在最前）", action: #selector(menuTogglePin), keyEquivalent: "")
        pinItem.state = WindowSettings.shared.pinned ? .on : .off
        pinItem.isEnabled = !WindowSettings.shared.desktopMode
        menu.addItem(pinItem)

        let deskItem = NSMenuItem(title: "桌面模式（贴在桌面图标层）", action: #selector(menuToggleDesktop), keyEquivalent: "")
        deskItem.state = WindowSettings.shared.desktopMode ? .on : .off
        menu.addItem(deskItem)

        let glassItem = NSMenuItem(title: "半透明背景（桌面小组件风）", action: #selector(menuToggleGlass), keyEquivalent: "")
        glassItem.state = WindowSettings.shared.translucent ? .on : .off
        menu.addItem(glassItem)

        let dockItem = NSMenuItem(title: "在程序坞显示图标", action: #selector(menuToggleDock), keyEquivalent: "")
        dockItem.state = WindowSettings.shared.showInDock ? .on : .off
        menu.addItem(dockItem)

        let loginItem = NSMenuItem(title: "开机自动启动", action: #selector(menuToggleLogin), keyEquivalent: "")
        loginItem.state = LoginItemHelper.isEnabled ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "退出每日目标", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)

        for item in menu.items where item.action != nil && item.action != #selector(NSApplication.terminate(_:)) {
            item.target = self
        }
        self.statusMenu = menu
    }

    @objc private func handleStatusBarClick(_ sender: NSStatusBarButton) {
        let isRight = NSApp.currentEvent?.type == .rightMouseUp
            || NSApp.currentEvent?.modifierFlags.contains(.control) == true
        if isRight {
            rebuildStatusMenu()
            statusItem.menu = statusMenu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else {
            toggleMainPanel()
        }
    }

    @objc private func menuToggleWindow() { toggleMainPanel() }
    @objc private func menuToggleCollapse() {
        if !panel.isVisible { showMainPanel() }
        panel.collapseState?.toggle()
    }
    @objc private func menuSelectTheme(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let mode = ThemeMode(rawValue: raw) {
            WindowSettings.shared.themeMode = mode
        }
    }
    @objc private func menuTogglePin() { WindowSettings.shared.pinned.toggle() }
    @objc private func menuToggleDesktop() { WindowSettings.shared.desktopMode.toggle() }
    @objc private func menuToggleGlass() { WindowSettings.shared.translucent.toggle() }
    @objc private func menuToggleDock() { WindowSettings.shared.showInDock.toggle() }
    @objc private func menuToggleLogin() {
        LoginItemHelper.setEnabled(!LoginItemHelper.isEnabled)
        rebuildStatusMenu()
    }
}

// MARK: - 折叠容器视图（展开显示完整界面，折叠显示单行悬浮进度条）

struct CollapsibleContainerView<Content: View>: View {
    @ObservedObject var state: PanelCollapseState
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var settings: WindowSettings
    let content: Content

    init(state: PanelCollapseState, @ViewBuilder content: () -> Content) {
        self.state = state
        self.content = content()
    }

    var body: some View {
        ZStack(alignment: .top) {
            content
                .opacity(state.collapsed ? 0 : 1)
                .allowsHitTesting(!state.collapsed)
                .accessibilityHidden(state.collapsed)
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        .clipped()
        .overlay(alignment: .top) {
            if state.collapsed {
                CollapsedMiniBar(state: state)
                    .ignoresSafeArea()
            }
        }
        .environment(\.collapseState, state)
        .preferredColorScheme(settings.themeMode.colorScheme)
    }
}

struct CollapsedMiniBar: View {
    @ObservedObject var state: PanelCollapseState
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var settings: WindowSettings
    @EnvironmentObject var timer: FocusTimer

    var body: some View {
        let summary = store.daySummary(for: store.selectedDate)
        HStack(spacing: 8) {
            Image(systemName: summary.status.icon)
                .foregroundStyle(summary.status.color)
                .font(.system(size: 14, weight: .semibold))

            Text(DateUtil.displayShort(store.selectedDate))
                .font(.system(size: 12.5, weight: .semibold))
                .lineLimit(1)

            Text("· \(summary.status.label)")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(summary.status.color)

            Text("(\(summary.cappedCompletedCount)/\(summary.targetTotalCount)次)")
                .font(.system(size: 11.5).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer(minLength: 4)

            if timer.isRunning || timer.isPaused {
                Text(timer.formattedRemaining)
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.orange)
            }

            Button {
                state.expand()
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderless)
            .help("展开窗口（或双击窄条任意空白处）")
        }
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity, minHeight: PanelCollapseState.barHeight, maxHeight: PanelCollapseState.barHeight)
        .background(AdaptiveWindowBackground())
    }
}

/// 自适应窗口背景（半透明模式透出底层毛玻璃，不透明模式使用系统窗口背景色）
struct AdaptiveWindowBackground: View {
    @EnvironmentObject var settings: WindowSettings

    var body: some View {
        if settings.translucent {
            Color.clear
        } else {
            Color(nsColor: .windowBackgroundColor)
        }
    }
}

// MARK: - 全屏检测（防止置顶窗口遮挡全屏视频或演示）

enum FullScreenDetector {
    private typealias MainConn = @convention(c) () -> Int32
    private typealias CopySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?

    static func isActive(on screen: NSScreen?) -> Bool {
        let handle = dlopen(nil, RTLD_NOW)
        guard let symA = dlsym(handle, "CGSMainConnectionID"),
              let symB = dlsym(handle, "CGSCopyManagedDisplaySpaces"),
              let arr = unsafeBitCast(symB, to: CopySpaces.self)(unsafeBitCast(symA, to: MainConn.self)())?
                .takeRetainedValue() as? [[String: Any]] else {
            return false
        }
        func checkFull(_ dict: [String: Any]) -> Bool {
            ((dict["Current Space"] as? [String: Any])?["type"] as? Int) == 4
        }
        if let screen,
           let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
           let cf = CGDisplayCreateUUIDFromDisplayID(num)?.takeRetainedValue(),
           let uuid = CFUUIDCreateString(nil, cf) as String?,
           let matched = arr.first(where: { ($0["Display Identifier"] as? String)?.caseInsensitiveCompare(uuid) == .orderedSame }) {
            return checkFull(matched)
        }
        return arr.contains(where: checkFull)
    }
}
