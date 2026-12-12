import AppKit
import SwiftUI

/// 点菜单栏图标弹出的面板：上面计时，下面任务清单。
struct PanelView: View {
    @EnvironmentObject private var panel: PanelState

    var body: some View {
        Group {
            switch panel.page {
            case .main:
                MainPanelPage()
            case .settings:
                SettingsPage(showsHeader: true)
            case .stats:
                StatsPage()
            }
        }
        .frame(width: PanelMetrics.width)
        .onExitCommand { panel.close() }
    }
}

private struct MainPanelPage: View {
    var body: some View {
        VStack(spacing: 0) {
            PanelHeader()
                .padding(.horizontal, 12)
                .padding(.top, 10)
            TimerSection()
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 16)
            Divider()
                .padding(.horizontal, 16)
            TaskSection()
                .padding(.horizontal, 10)
                .padding(.top, 12)
                .padding(.bottom, 8)
            Divider()
                .padding(.horizontal, 16)
            PanelFooter()
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
        }
    }
}

// MARK: - 标题栏

private struct PanelHeader: View {
    @EnvironmentObject private var panel: PanelState

    var body: some View {
        HStack(spacing: 4) {
            TomatoIconView(size: 15)
                .padding(.leading, 4)
            Text("番茄钟")
                .font(.system(size: 13, weight: .semibold))
                .padding(.leading, 3)
            Spacer()
            IconButton(
                symbol: panel.isPinned ? "pin.fill" : "pin",
                help: panel.isPinned ? "已固定：点面板外面也不会收起" : "固定面板：点外面不收起",
                isActive: panel.isPinned
            ) {
                panel.isPinned.toggle()
            }
            IconButton(symbol: "chart.bar.xaxis", help: "番茄统计") {
                panel.page = .stats
            }
            IconButton(symbol: "gearshape", help: "设置") {
                panel.page = .settings
            }
        }
    }
}

// MARK: - 计时区

private struct TimerSection: View {
    @EnvironmentObject private var model: PomodoroModel
    @EnvironmentObject private var stats: StatsStore

    var body: some View {
        let color = Theme.color(for: model.kind)
        VStack(spacing: 14) {
            KindPicker(selection: model.kind, isEnabled: model.canChangeKind) { kind in
                model.selectKind(kind)
            }

            ZStack {
                ProgressRing(progress: model.progress, color: color, lineWidth: 9)
                VStack(spacing: 3) {
                    Text(model.timeText)
                        .font(.system(size: 44, weight: .medium, design: .rounded))
                        .monospacedDigit()
                    Text(statusLine)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(model.state == .ringing ? color : Color.secondary)
                }
            }
            .frame(width: 164, height: 164)

            CurrentTaskButton()

            ControlsRow()
        }
    }

    private var statusLine: String {
        switch model.state {
        case .idle:
            switch model.kind {
            case .focus: return "准备开始专注"
            case .shortBreak: return "准备短休息"
            case .longBreak: return "准备长休息"
            }
        case .running:
            switch model.kind {
            case .focus: return "专注中 · 今天第 \(stats.todayPomodoroCount() + 1) 个"
            case .shortBreak: return "休息一下，离开屏幕"
            case .longBreak: return "长休息，起来走走"
            }
        case .paused:
            return "已暂停"
        case .ringing:
            return model.kind == .focus ? "休息结束，开始下一个吧" : "番茄完成，该休息了"
        }
    }
}

private struct KindPicker: View {
    let selection: SessionKind
    let isEnabled: Bool
    let onSelect: (SessionKind) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(SessionKind.allCases) { kind in
                let selected = kind == selection
                Button {
                    // 计时中点了没反应（model 里也拦着），只把没选中的几项调淡
                    if isEnabled { onSelect(kind) }
                } label: {
                    Text(kind.title)
                        .font(.system(size: 12, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? Theme.color(for: kind) : Color.secondary)
                        .opacity(selected || isEnabled ? 1 : 0.45)
                        .frame(maxWidth: .infinity)
                        .frame(height: 26)
                        .background {
                            if selected {
                                Capsule(style: .continuous)
                                    .fill(Theme.color(for: kind).opacity(0.15))
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule(style: .continuous).fill(Theme.subtleFill))
        .help(isEnabled ? "" : "计时中不能切换；先重置或跳过")
    }
}

private struct ControlsRow: View {
    @EnvironmentObject private var model: PomodoroModel

    var body: some View {
        HStack(spacing: 18) {
            CircleControlButton(
                symbol: model.state == .ringing ? "bell.slash.fill" : "arrow.counterclockwise",
                help: model.state == .ringing ? "停止提醒" : "重置这一段"
            ) {
                model.reset()
            }
            .disabled(!model.canReset)

            Button {
                model.primaryAction()
            } label: {
                Label(model.primaryTitle, systemImage: model.primarySymbol)
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 136, height: 38)
                    .contentShape(Capsule())
            }
            .buttonStyle(PrimaryButtonStyle(color: Theme.color(for: model.kind)))

            CircleControlButton(symbol: "forward.end.fill", help: model.skipTitle) {
                model.skip()
            }
        }
    }
}

// MARK: - 当前任务

private struct CurrentTaskButton: View {
    @EnvironmentObject private var tasks: TaskStore
    @State private var showingPicker = false
    @State private var hovering = false

    var body: some View {
        let current = tasks.currentTask
        Button {
            showingPicker.toggle()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "scope")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(current == nil ? Color.secondary : Theme.tomato)
                Text(current.map { Self.shortened($0.title) } ?? "选一个任务，番茄会记到它上面")
                    .lineLimit(1)
                    .foregroundStyle(current == nil ? Color.secondary : Color.primary)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(Capsule(style: .continuous).fill(hovering ? Theme.hoverFill : Theme.subtleFill))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("番茄完成后记到这个任务上")
        .popover(isPresented: $showingPicker, arrowEdge: .bottom) {
            TaskPicker {
                showingPicker = false
            }
            .environmentObject(tasks)
        }
    }

    private static func shortened(_ title: String) -> String {
        title.count > 16 ? String(title.prefix(15)) + "…" : title
    }
}

private struct TaskPicker: View {
    @EnvironmentObject private var tasks: TaskStore
    let onDone: () -> Void

    var body: some View {
        let active = tasks.activeTasks
        VStack(alignment: .leading, spacing: 2) {
            Text("这个番茄记到哪个任务？")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)

            if active.isEmpty {
                Text("还没有任务，先在面板下方添加一个。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(8)
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(active) { task in
                            PickerRow(title: task.title, isSelected: tasks.currentTaskID == task.id) {
                                tasks.setCurrent(task.id)
                                onDone()
                            }
                        }
                    }
                }
                .frame(height: min(CGFloat(active.count) * 30, 240))
            }

            if tasks.currentTaskID != nil {
                Divider()
                    .padding(.vertical, 3)
                PickerRow(title: "不指定任务", isSelected: false, isMuted: true) {
                    tasks.setCurrent(nil)
                    onDone()
                }
            }
        }
        .padding(8)
        .frame(width: 250)
    }
}

private struct PickerRow: View {
    let title: String
    let isSelected: Bool
    var isMuted = false
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.tomato)
                    .opacity(isSelected ? 1 : 0)
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(isMuted ? Color.secondary : Color.primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(hovering ? Theme.hoverFill : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: - 底栏

private struct PanelFooter: View {
    @EnvironmentObject private var stats: StatsStore
    @EnvironmentObject private var model: PomodoroModel
    @EnvironmentObject private var panel: PanelState

    var body: some View {
        HStack(spacing: 8) {
            Text(summary)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 8)
            if model.notificationPermissionDenied {
                Button {
                    panel.page = .settings
                } label: {
                    Image(systemName: "bell.slash.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                }
                .buttonStyle(.plain)
                .help("通知没打开，到点可能看不到弹窗")
            }
            Button("退出") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .help("退出番茄钟")
        }
    }

    private var summary: String {
        let count = stats.todayPomodoroCount()
        guard count > 0 else { return "今天还没有完成的番茄" }
        return "今天 \(count) 个番茄 · 专注 \(PomodoroModel.formatDuration(minutes: stats.todayFocusMinutes()))"
    }
}
