import AppKit
import SwiftUI

/// 设置页：面板里点齿轮进来；Cmd+, 打开的设置窗口也用它。
struct SettingsPage: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var model: PomodoroModel
    @EnvironmentObject private var panelState: PanelState

    var showsHeader = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsHeader {
                PageHeader(title: "设置")
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
                    .padding(.bottom, 8)
            }

            VStack(alignment: .leading, spacing: 14) {
                SettingsGroup(title: "时长") {
                    StepperRow(title: "专注", value: $settings.focusMinutes, range: 1...180, suffix: "分钟")
                    RowDivider()
                    StepperRow(title: "短休息", value: $settings.shortBreakMinutes, range: 1...60, suffix: "分钟")
                    RowDivider()
                    StepperRow(title: "长休息", value: $settings.longBreakMinutes, range: 1...90, suffix: "分钟")
                    RowDivider()
                    StepperRow(title: "长休息间隔", value: $settings.longBreakInterval, range: 2...12, prefix: "每 ", suffix: "个番茄")
                }

                SettingsGroup(title: "自动开始") {
                    ToggleRow(title: "专注结束后自动开始休息",
                              detail: settings.fullScreenAlert ? "开着全屏提醒时，到点总是直接开始" : nil,
                              isOn: $settings.autoStartBreaks)
                    RowDivider()
                    ToggleRow(title: "休息结束后自动开始下一个番茄", isOn: $settings.autoStartFocus)
                }

                SettingsGroup(title: "提醒与显示") {
                    ToggleRow(title: "到点响铃", detail: "没人理会最多响 5 分钟", isOn: $settings.alarmSoundEnabled)
                    RowDivider()
                    ToggleRow(title: "到点全屏提醒", detail: "休息时中间倒计时，点一下或按键就退出",
                              isOn: $settings.fullScreenAlert)
                    RowDivider()
                    ButtonRow(title: "全屏提醒长什么样", buttonTitle: "预览") { panelState.previewFullScreenAlert() }
                    RowDivider()
                    ToggleRow(title: "菜单栏显示倒计时", isOn: $settings.showTimeInMenuBar)
                    RowDivider()
                    ToggleRow(
                        title: "开机自动启动",
                        detail: settings.loginItemStatus == .requiresApproval ? "还需要在 系统设置 › 通用 › 登录项 里允许" : nil,
                        isOn: Binding(
                            get: { settings.launchAtLogin },
                            set: { settings.setLaunchAtLogin($0) }
                        )
                    )
                }

                if model.notificationPermissionDenied {
                    Button {
                        Self.openNotificationSettings()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "bell.slash.fill")
                            Text("通知没打开，到点可能看不到弹窗。去系统设置打开")
                                .multilineTextAlignment(.leading)
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 4)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, showsHeader ? 0 : 14)
            .padding(.bottom, 14)
        }
        .onAppear { settings.refreshLoginItemStatus() }
    }

    private static func openNotificationSettings() {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.tomatoclock.app"
        let candidates = [
            "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(bundleID)",
            "x-apple.systempreferences:com.apple.preference.notifications"
        ]
        for raw in candidates {
            if let url = URL(string: raw), NSWorkspace.shared.open(url) { return }
        }
    }
}

private struct SettingsGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            VStack(spacing: 0) {
                content
            }
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.subtleFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Theme.hairline, lineWidth: 1)
            )
        }
    }
}

private struct RowDivider: View {
    var body: some View {
        Divider().padding(.leading, 12)
    }
}

private struct StepperRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var prefix = ""
    let suffix: String

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 13))
            Spacer()
            Text("\(prefix)\(value) \(suffix)")
                .font(.system(size: 13))
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Stepper("", value: $value, in: range)
                .labelsHidden()
                .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
    }
}

private struct ButtonRow: View {
    let title: String
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 13))
            Spacer()
            Button(buttonTitle, action: action)
                .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
    }
}

private struct ToggleRow: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13))
                if let detail {
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(Theme.tomato)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .frame(minHeight: 36)
    }
}
