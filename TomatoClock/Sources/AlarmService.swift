import AppKit
import UserNotifications

enum AlarmResponse {
    case defaultTap
    case startBreak
    case continueWork
    case stop
}

/// 到点提醒：铃声 + 系统通知。
///
/// 修掉的原版问题：
/// - 原版响铃时每 6 秒新发一条通知、从不清理（只清了「待发送」的），通知中心越堆越多；
///   现在每次先撤掉上一条再发，通知中心始终只有一条，停止时全部清掉。
/// - 原版没人理会时铃声会一直循环；现在最多响 5 分钟，之后安静，菜单栏仍显示「完成」。
final class AlarmService: NSObject, UNUserNotificationCenterDelegate {
    /// 第二个参数：这条通知对应哪一段结束（用来过滤旧通知）。总在主线程回调。
    var onResponse: ((AlarmResponse, String?) -> Void)?

    private enum Category {
        static let workComplete = "TOMATO_WORK_COMPLETE"
        static let breakComplete = "TOMATO_BREAK_COMPLETE"
        static let info = "TOMATO_INFO"
    }

    private enum Action {
        static let startBreak = "TOMATO_START_BREAK"
        static let continueWork = "TOMATO_CONTINUE_WORK"
        static let stop = "TOMATO_STOP_ALARM"
    }

    private static let repeatInterval: TimeInterval = 6
    private static let ringLimit: TimeInterval = 5 * 60
    private static let finishedKey = "finished"

    /// 自检时静音：不响铃、不发通知、不碰通知中心。
    static var isMuted = false

    /// 自检用：最近一次是否进入了「持续提醒」。
    private(set) var isRinging = false

    private let center = UNUserNotificationCenter.current()
    private var repeatTimer: Timer?
    private var limitTimer: Timer?
    private var pendingContent: UNNotificationContent?
    private var lastIdentifier: String?
    private var sound: NSSound?

    func configureNotifications(completion: @escaping (Bool) -> Void) {
        center.delegate = self

        let startBreak = UNNotificationAction(identifier: Action.startBreak, title: "开始休息", options: [])
        let continueWork = UNNotificationAction(identifier: Action.continueWork, title: "开始下一个番茄", options: [])
        let stop = UNNotificationAction(identifier: Action.stop, title: "停止提醒", options: [.destructive])

        center.setNotificationCategories([
            UNNotificationCategory(identifier: Category.workComplete, actions: [startBreak, stop],
                                   intentIdentifiers: [], options: [.customDismissAction]),
            UNNotificationCategory(identifier: Category.breakComplete, actions: [continueWork, stop],
                                   intentIdentifiers: [], options: [.customDismissAction]),
            UNNotificationCategory(identifier: Category.info, actions: [], intentIdentifiers: [], options: [])
        ])

        // 旧版本堆在通知中心的提醒，启动时清掉。
        center.removeAllDeliveredNotifications()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            completion(granted)
        }
    }

    /// 一段结束、需要人来点：铃声循环 + 每隔几秒重新弹一次（通知中心只留一条），最多 5 分钟。
    func startAlarm(finished: SessionKind, next: SessionKind, nextMinutes: Int, taskTitle: String?, playSound: Bool) {
        stop()
        isRinging = true
        pendingContent = makeContent(finished: finished, next: next, nextMinutes: nextMinutes,
                                     taskTitle: taskTitle, interactive: true)
        if playSound, !Self.isMuted { playRingtone() }
        deliver()

        let repeatTimer = Timer(timeInterval: Self.repeatInterval, repeats: true) { [weak self] _ in
            self?.deliver()
        }
        RunLoop.main.add(repeatTimer, forMode: .common)
        self.repeatTimer = repeatTimer

        let limitTimer = Timer(timeInterval: Self.ringLimit, repeats: false) { [weak self] _ in
            self?.quietDown()
        }
        RunLoop.main.add(limitTimer, forMode: .common)
        self.limitTimer = limitTimer
    }

    /// 设置了「自动开始下一段」：轻响一声 + 一条告知通知。
    func chime(finished: SessionKind, next: SessionKind, nextMinutes: Int, taskTitle: String?, playSound: Bool) {
        stop()
        pendingContent = makeContent(finished: finished, next: next, nextMinutes: nextMinutes,
                                     taskTitle: taskTitle, interactive: false)
        deliver()
        pendingContent = nil
        if playSound, !Self.isMuted {
            let chime = NSSound(named: NSSound.Name("Glass"))
            chime?.play()
            sound = chime
        }
    }

    func stop() {
        repeatTimer?.invalidate()
        repeatTimer = nil
        limitTimer?.invalidate()
        limitTimer = nil
        pendingContent = nil
        lastIdentifier = nil
        isRinging = false
        sound?.stop()
        sound = nil
        guard !Self.isMuted else { return }
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }

    /// 响够了还没人理：停掉铃声和重复弹窗，最后一条通知留在通知中心。
    private func quietDown() {
        repeatTimer?.invalidate()
        repeatTimer = nil
        limitTimer?.invalidate()
        limitTimer = nil
        sound?.stop()
        sound = nil
    }

    private func deliver() {
        guard !Self.isMuted, let content = pendingContent else { return }
        if let lastIdentifier {
            center.removeDeliveredNotifications(withIdentifiers: [lastIdentifier])
        }
        let identifier = "tomato-clock-\(UUID().uuidString)"
        lastIdentifier = identifier
        center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
    }

    private func makeContent(finished: SessionKind, next: SessionKind, nextMinutes: Int,
                             taskTitle: String?, interactive: Bool) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.userInfo = [Self.finishedKey: finished.rawValue]

        if finished == .focus {
            let restName = next == .longBreak ? "长休息" : "休息"
            let taskLine = taskTitle.map { "「\($0)」又完成一个番茄。" } ?? ""
            content.title = "番茄完成了 🍅"
            content.body = interactive
                ? "\(taskLine)点通知开始 \(nextMinutes) 分钟\(restName)，或点「停止提醒」。"
                : "\(taskLine)已自动开始 \(nextMinutes) 分钟\(restName)。"
            content.categoryIdentifier = interactive ? Category.workComplete : Category.info
        } else {
            content.title = "休息结束"
            content.body = interactive
                ? "准备好就点「开始下一个番茄」；直接点通知只会停止提醒。"
                : "已自动开始下一个 \(nextMinutes) 分钟番茄。"
            content.categoryIdentifier = interactive ? Category.breakComplete : Category.info
        }
        return content
    }

    private func playRingtone() {
        sound?.stop()

        let ringtonePaths = [
            "/System/Library/PrivateFrameworks/ToneLibrary.framework/Versions/A/Resources/Ringtones/Radial-EncoreInfinitum.m4r",
            "/System/Library/PrivateFrameworks/ToneLibrary.framework/Versions/A/Resources/Ringtones/Radiate.m4r",
            "/System/Library/PrivateFrameworks/ToneLibrary.framework/Versions/A/Resources/Ringtones/Radar.m4r"
        ]

        let fromFile = ringtonePaths
            .map(URL.init(fileURLWithPath:))
            .first { FileManager.default.fileExists(atPath: $0.path) }
            .flatMap { NSSound(contentsOf: $0, byReference: true) }

        let selected = fromFile ?? NSSound(named: NSSound.Name("Ping"))
        sound = selected
        sound?.volume = 1.0
        sound?.loops = true
        sound?.play()
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let content = response.notification.request.content
        guard content.categoryIdentifier != Category.info else {
            completionHandler()
            return
        }
        let finished = content.userInfo[Self.finishedKey] as? String

        let mapped: AlarmResponse
        switch response.actionIdentifier {
        case UNNotificationDefaultActionIdentifier:
            mapped = .defaultTap
        case Action.startBreak:
            mapped = .startBreak
        case Action.continueWork:
            mapped = .continueWork
        default:
            mapped = .stop
        }

        DispatchQueue.main.async { [weak self] in
            self?.onResponse?(mapped, finished)
        }
        completionHandler()
    }
}
