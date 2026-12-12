import Foundation
import ServiceManagement

/// 用户设置，保存在 UserDefaults 中。
final class AppSettings: ObservableObject {
    private enum Key {
        static let focusMinutes = "focusMinutes"
        static let shortBreakMinutes = "shortBreakMinutes"
        static let longBreakMinutes = "longBreakMinutes"
        static let longBreakInterval = "longBreakInterval"
        static let autoStartBreaks = "autoStartBreaks"
        static let autoStartFocus = "autoStartFocus"
        static let showTimeInMenuBar = "showTimeInMenuBar"
        static let alarmSoundEnabled = "alarmSoundEnabled"
        static let fullScreenAlert = "fullScreenAlert"
    }

    /// 调试用：环境变量 TOMATO_TIME_SCALE=60 时，1 分钟按 1 秒走。
    static let timeScale: Double = {
        guard let raw = ProcessInfo.processInfo.environment["TOMATO_TIME_SCALE"],
              let value = Double(raw), value > 0 else { return 1 }
        return value
    }()

    /// 自检时用单独的一份设置，不碰真实设置。
    static let defaultStore: UserDefaults = {
        if ProcessInfo.processInfo.arguments.contains("--selftest"),
           let suite = UserDefaults(suiteName: "TomatoClockSelfTest") {
            return suite
        }
        return .standard
    }()

    private let defaults: UserDefaults

    @Published var focusMinutes: Int { didSet { defaults.set(focusMinutes, forKey: Key.focusMinutes) } }
    @Published var shortBreakMinutes: Int { didSet { defaults.set(shortBreakMinutes, forKey: Key.shortBreakMinutes) } }
    @Published var longBreakMinutes: Int { didSet { defaults.set(longBreakMinutes, forKey: Key.longBreakMinutes) } }
    @Published var longBreakInterval: Int { didSet { defaults.set(longBreakInterval, forKey: Key.longBreakInterval) } }
    @Published var autoStartBreaks: Bool { didSet { defaults.set(autoStartBreaks, forKey: Key.autoStartBreaks) } }
    @Published var autoStartFocus: Bool { didSet { defaults.set(autoStartFocus, forKey: Key.autoStartFocus) } }
    @Published var showTimeInMenuBar: Bool { didSet { defaults.set(showTimeInMenuBar, forKey: Key.showTimeInMenuBar) } }
    @Published var alarmSoundEnabled: Bool { didSet { defaults.set(alarmSoundEnabled, forKey: Key.alarmSoundEnabled) } }
    /// 到点全屏提醒（默认开启）
    @Published var fullScreenAlert: Bool { didSet { defaults.set(fullScreenAlert, forKey: Key.fullScreenAlert) } }
    @Published private(set) var loginItemStatus: SMAppService.Status

    init(defaults: UserDefaults = AppSettings.defaultStore) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.focusMinutes: 25,
            Key.shortBreakMinutes: 5,
            Key.longBreakMinutes: 15,
            Key.longBreakInterval: 4,
            Key.autoStartBreaks: false,
            Key.autoStartFocus: false,
            Key.showTimeInMenuBar: true,
            Key.alarmSoundEnabled: true,
            Key.fullScreenAlert: true
        ])
        focusMinutes = Self.clamped(defaults.integer(forKey: Key.focusMinutes), 1...180)
        shortBreakMinutes = Self.clamped(defaults.integer(forKey: Key.shortBreakMinutes), 1...60)
        longBreakMinutes = Self.clamped(defaults.integer(forKey: Key.longBreakMinutes), 1...90)
        longBreakInterval = Self.clamped(defaults.integer(forKey: Key.longBreakInterval), 2...12)
        autoStartBreaks = defaults.bool(forKey: Key.autoStartBreaks)
        autoStartFocus = defaults.bool(forKey: Key.autoStartFocus)
        showTimeInMenuBar = defaults.bool(forKey: Key.showTimeInMenuBar)
        alarmSoundEnabled = defaults.bool(forKey: Key.alarmSoundEnabled)
        fullScreenAlert = defaults.bool(forKey: Key.fullScreenAlert)
        loginItemStatus = SMAppService.mainApp.status
    }

    func minutes(for kind: SessionKind) -> Int {
        switch kind {
        case .focus: return focusMinutes
        case .shortBreak: return shortBreakMinutes
        case .longBreak: return longBreakMinutes
        }
    }

    func seconds(for kind: SessionKind) -> Int {
        max(1, Int((Double(minutes(for: kind) * 60) / Self.timeScale).rounded()))
    }

    // MARK: - 开机自动启动

    var launchAtLogin: Bool { loginItemStatus == .enabled }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("番茄钟：设置开机自动启动失败 \(error.localizedDescription)")
        }
        loginItemStatus = SMAppService.mainApp.status
    }

    func refreshLoginItemStatus() {
        let status = SMAppService.mainApp.status
        if status != loginItemStatus { loginItemStatus = status }
    }

    private static func clamped(_ value: Int, _ range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
