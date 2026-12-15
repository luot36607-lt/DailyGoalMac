import SwiftUI

@main
struct DailyGoalApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // 常驻浮动主面板由 AppDelegate 管理，此处保留空 Settings 满足 SwiftUI App 协议
        Settings {
            EmptyView()
        }
    }
}
