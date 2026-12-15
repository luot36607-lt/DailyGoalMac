import Foundation
import SwiftUI
import AppKit
import UserNotifications

// MARK: - 专注番茄钟计时器（支持绑定每日任务，专注完成可一键给任务 +1 次）

final class FocusTimer: ObservableObject {
    static let shared = FocusTimer()

    @Published var totalSeconds: Int = 0
    @Published var remainingSeconds: Int = 0
    @Published var isRunning: Bool = false
    @Published var isPaused: Bool = false
    @Published var linkedTaskID: UUID? = nil
    @Published var customMinutes: Int = {
        let v = UserDefaults.standard.integer(forKey: "dg_customTimerMinutes")
        return v > 0 ? v : 30
    }()
    @Published var justFinishedBanner: Bool = false

    private var timer: Timer?

    private init() {}

    var formattedRemaining: String {
        let m = remainingSeconds / 60
        let s = remainingSeconds % 60
        return String(format: "%02d:%02d", m, s)
    }

    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return Double(totalSeconds - remainingSeconds) / Double(totalSeconds)
    }

    func start(minutes: Int, taskID: UUID? = nil) {
        let mins = max(1, min(600, minutes))
        UserDefaults.standard.set(mins, forKey: "dg_customTimerMinutes")
        if let taskID {
            self.linkedTaskID = taskID
        }
        totalSeconds = mins * 60
        remainingSeconds = totalSeconds
        isRunning = true
        isPaused = false
        justFinishedBanner = false
        scheduleTick()
    }

    func pause() {
        guard isRunning else { return }
        isRunning = false
        isPaused = true
        timer?.invalidate()
        timer = nil
    }

    func resume() {
        guard isPaused, remainingSeconds > 0 else { return }
        isPaused = false
        isRunning = true
        scheduleTick()
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        isRunning = false
        isPaused = false
        remainingSeconds = 0
        totalSeconds = 0
        justFinishedBanner = false
    }

    private func scheduleTick() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self, self.isRunning else { return }
            if self.remainingSeconds > 1 {
                self.remainingSeconds -= 1
            } else {
                self.remainingSeconds = 0
                self.finish()
            }
        }
    }

    private func finish() {
        timer?.invalidate()
        timer = nil
        isRunning = false
        isPaused = false
        NSSound(named: NSSound.Name("Glass"))?.play()

        // 如果绑定了当日任务，自动为该任务完成次数 +1
        if let tid = linkedTaskID {
            AppStore.shared.stepTaskCount(taskID: tid, on: AppStore.shared.today, delta: 1)
        }
        justFinishedBanner = true

        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "专注计时完成"
            if let tid = self.linkedTaskID,
               let task = AppStore.shared.tasks.first(where: { $0.id == tid }) {
                content.body = "已完成一次专注，自动为「\(task.title)」记录 +1 \(task.unit)！"
            } else {
                content.body = "辛苦了！记得勾选你的每日任务进度或稍作休息。"
            }
            let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            center.add(req)
        }
    }
}

struct FocusTimerBarView: View {
    @EnvironmentObject var timer: FocusTimer
    @EnvironmentObject var store: AppStore
    @State private var showCustomInput = false
    @State private var customInputText = "30"

    private let presets = [15, 25, 45, 60]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if timer.isRunning || timer.isPaused {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .stroke(Color.orange.opacity(0.2), lineWidth: 3)
                            .frame(width: 28, height: 28)
                        Circle()
                            .trim(from: 0, to: timer.progress)
                            .stroke(Color.orange, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .frame(width: 28, height: 28)
                        Image(systemName: "timer")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.orange)
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text(timer.formattedRemaining)
                            .font(.system(size: 15, weight: .bold).monospacedDigit())
                        if let tid = timer.linkedTaskID,
                           let task = store.tasks.first(where: { $0.id == tid }) {
                            Text("专注：\(task.title)（完成后自动 +1）")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        } else {
                            Text(timer.isPaused ? "已暂停" : "专注学习中…")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    Button {
                        timer.isRunning ? timer.pause() : timer.resume()
                    } label: {
                        Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 11.5))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.orange.opacity(0.16), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                    .buttonStyle(.plain)

                    Button {
                        timer.cancel()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(5)
                    }
                    .buttonStyle(.plain)
                    .help("结束计时")
                }
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "timer")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.orange)
                    Text("专注：")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)

                    ForEach(presets, id: \.self) { mins in
                        Button("\(mins)分") {
                            timer.start(minutes: mins)
                        }
                        .font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                        .buttonStyle(.plain)
                    }

                    Button("自定义") {
                        customInputText = "\(timer.customMinutes)"
                        showCustomInput.toggle()
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)
                    .popover(isPresented: $showCustomInput) {
                        HStack(spacing: 6) {
                            TextField("分钟", text: $customInputText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 56)
                                .onSubmit {
                                    if let m = Int(customInputText), m > 0 {
                                        timer.start(minutes: m)
                                        showCustomInput = false
                                    }
                                }
                            Text("分钟").font(.caption)
                            Button("开始") {
                                if let m = Int(customInputText), m > 0 {
                                    timer.start(minutes: m)
                                    showCustomInput = false
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        .padding(10)
                    }

                    Spacer(minLength: 0)
                }

                // 可选绑定当日某个任务，计时结束自动 +1 次
                let todayTasks = store.resolvedTasks(for: store.today)
                if !todayTasks.isEmpty {
                    HStack(spacing: 6) {
                        Text("完成后自动 +1：")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                        Menu {
                            Button("不绑定任务") { timer.linkedTaskID = nil }
                            Divider()
                            ForEach(todayTasks) { rt in
                                Button(rt.title) { timer.linkedTaskID = rt.id }
                            }
                        } label: {
                            let labelText = todayTasks.first(where: { $0.id == timer.linkedTaskID })?.title ?? "不绑定任务"
                            HStack(spacing: 3) {
                                Text(labelText).lineLimit(1)
                                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9))
                            }
                            .font(.system(size: 10.5, weight: .medium))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 5))
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                    }
                }
            }

            if timer.justFinishedBanner {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").foregroundStyle(.green)
                    Text("专注已完成！")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.green)
                    Spacer()
                    Button("知道了") { timer.justFinishedBanner = false }
                        .font(.system(size: 10.5))
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.orange.opacity(0.22), lineWidth: 1)
        )
    }
}
