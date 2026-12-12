import AppKit
import Combine

enum SessionKind: String, CaseIterable, Identifiable, Codable {
    case focus
    case shortBreak
    case longBreak

    var id: String { rawValue }

    var title: String {
        switch self {
        case .focus: return "专注"
        case .shortBreak: return "短休息"
        case .longBreak: return "长休息"
        }
    }

    var isBreak: Bool { self != .focus }
}

enum TimerState: Equatable {
    /// 准备好开始当前这一段（kind）
    case idle
    case running
    case paused
    /// 上一段刚结束、正在提醒；kind 已经切到下一段
    case ringing
}

/// 计时核心。
///
/// 修掉的原版问题：
/// - 原版每秒「剩余秒数 -1」，系统节能拖慢定时器时会少减，25 分钟实际更久；现在按结束时刻算。
/// - 原版北京时间每秒刷新整个界面，空闲时也一直耗电；现在只有计时中才每秒更新。
/// - 原版点旧通知 / 清理旧通知会把正在跑的番茄清零；现在只认「正在响」时的那一条。
final class PomodoroModel: ObservableObject {
    @Published private(set) var kind: SessionKind = .focus
    @Published private(set) var state: TimerState = .idle
    @Published private(set) var remainingSeconds: Int
    @Published private(set) var totalSeconds: Int
    /// 距离上次长休息完成了几个番茄（按天算，过了零点从头数）
    @Published private(set) var completedInCycle = 0
    /// 上面这个数最近一次 +1 的时刻；不是今天的就作废。
    private var cycleDay: Date?
    @Published private(set) var lastFinishedKind: SessionKind?
    @Published private(set) var notificationPermissionDenied = false
    /// 一段到点后通知外面（全屏提醒用）：刚结束的、下一段、刚做的任务。
    var onFinished: ((_ finished: SessionKind, _ next: SessionKind, _ finishedTaskTitle: String?) -> Void)?

    let settings: AppSettings
    let statsStore: StatsStore
    let taskStore: TaskStore
    let alarmService = AlarmService()
    let screenTracker: ScreenActivityTracker

    /// 这一段几点结束（全屏提醒中间的休息倒计时跟它走）
    private(set) var endDate: Date?
    private var pausedRemaining: TimeInterval = 0
    private var pausedBySleep = false
    private var ticker: Timer?
    private var activity: NSObjectProtocol?
    private var sessionTaskID: UUID?
    private var sessionMinutes = 25
    private var workspaceObservers: [NSObjectProtocol] = []
    private var dayObserver: NSObjectProtocol?
    private var cancellables = Set<AnyCancellable>()

    init(settings: AppSettings, statsStore: StatsStore, taskStore: TaskStore) {
        self.settings = settings
        self.statsStore = statsStore
        self.taskStore = taskStore
        screenTracker = ScreenActivityTracker(statsStore: statsStore)
        let total = settings.seconds(for: .focus)
        totalSeconds = total
        remainingSeconds = total

        // 改了时长：没在计时就立刻按新时长显示；计时中的这一段不受影响。
        settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.applySettingsIfIdle() }
            .store(in: &cancellables)
    }

    // MARK: - 生命周期

    func startServices() {
        alarmService.configureNotifications { [weak self] granted in
            DispatchQueue.main.async {
                self?.notificationPermissionDenied = !granted
            }
        }
        screenTracker.start()
        observeSystemEvents()
    }

    /// 合盖睡眠 / 醒来，以及过了零点。
    func observeSystemEvents() {
        guard workspaceObservers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(center.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.systemWillSleep()
        })
        workspaceObservers.append(center.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.systemDidWake()
        })
        dayObserver = NotificationCenter.default.addObserver(
            forName: .NSCalendarDayChanged, object: nil, queue: .main
        ) { [weak self] _ in
            self?.startNewDayIfNeeded()
        }
    }

    func stopServices() {
        stopTicker()
        endActivity()
        alarmService.stop()
        screenTracker.stop()
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.forEach { center.removeObserver($0) }
        workspaceObservers.removeAll()
        if let dayObserver { NotificationCenter.default.removeObserver(dayObserver) }
        dayObserver = nil
    }

    // MARK: - 给界面用

    var timeText: String { Self.formatClock(remainingSeconds) }

    /// 剩余比例，1 = 满圈。
    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return min(1, max(0, Double(remainingSeconds) / Double(totalSeconds)))
    }

    var canChangeKind: Bool { state == .idle || state == .ringing }
    var canReset: Bool { state != .idle }

    var primaryTitle: String {
        switch state {
        case .running: return "暂停"
        case .paused: return "继续"
        case .idle, .ringing: return kind == .focus ? "开始专注" : "开始休息"
        }
    }

    var primarySymbol: String {
        switch state {
        case .running: return "pause.fill"
        case .paused: return "play.fill"
        case .idle, .ringing: return kind == .focus ? "play.fill" : "cup.and.saucer.fill"
        }
    }

    var skipTitle: String {
        kind == .focus ? "跳过这个番茄，直接休息" : "跳过休息，直接下一个番茄"
    }

    // MARK: - 操作

    func primaryAction() {
        switch state {
        case .idle, .ringing: start()
        case .running: pause()
        case .paused: resume()
        }
    }

    func selectKind(_ newKind: SessionKind) {
        guard canChangeKind else { return }
        alarmService.stop()
        state = .idle
        setKind(newKind)
    }

    func start() {
        alarmService.stop()
        stopTicker()
        pausedBySleep = false
        if kind == .focus, completedInCycle >= settings.longBreakInterval {
            completedInCycle = 0
        }
        setKind(kind)
        sessionMinutes = settings.minutes(for: kind)
        sessionTaskID = kind == .focus ? taskStore.currentTaskID : nil
        run(for: TimeInterval(totalSeconds))
    }

    /// 任务旁边的 ▶：把它设为当前任务并开始专注。已经在专注就只换任务，不打断计时。
    func startFocus(on taskID: UUID) {
        taskStore.setCurrent(taskID)
        if kind == .focus, state == .running || state == .paused {
            return
        }
        alarmService.stop()
        haltClock()
        state = .idle
        setKind(.focus)
        start()
    }

    func pause() {
        guard state == .running, let endDate else { return }
        pausedRemaining = max(0, endDate.timeIntervalSinceNow)
        self.endDate = nil
        stopTicker()
        endActivity()
        remainingSeconds = Int(ceil(pausedRemaining))
        state = .paused
    }

    func resume() {
        guard state == .paused else { return }
        pausedBySleep = false
        run(for: pausedRemaining)
    }

    /// 重置这一段；正在响铃时等于「停止提醒」。
    func reset() {
        alarmService.stop()
        haltClock()
        state = .idle
        setKind(kind)
    }

    func skip() {
        alarmService.stop()
        haltClock()
        if kind == .longBreak { completedInCycle = 0 }
        state = .idle
        setKind(kind == .focus ? .shortBreak : .focus)
    }

    func handleAlarmResponse(_ response: AlarmResponse, finishedRaw: String?) {
        // 只处理「正在响」时的那条提醒：点旧通知、清理通知中心都不能动正在跑的计时。
        guard state == .ringing else { return }
        if let finishedRaw, let finished = SessionKind(rawValue: finishedRaw),
           let last = lastFinishedKind, finished.isBreak != last.isBreak {
            return
        }

        switch response {
        case .startBreak:
            if kind.isBreak { start() }
        case .continueWork:
            if kind == .focus { start() }
        case .stop:
            silenceAlarm()
        case .defaultTap:
            // 沿用原版：专注结束后点通知 = 开始休息；休息结束后点通知 = 只停止提醒。
            if kind.isBreak { start() } else { silenceAlarm() }
        }
    }

    func silenceAlarm() {
        guard state == .ringing else { return }
        alarmService.stop()
        state = .idle
    }

    /// 只给截图自检用：假装已经过去了一段时间。
    func debugAdvance(by seconds: TimeInterval) {
        guard state == .running, let endDate else { return }
        self.endDate = endDate.addingTimeInterval(-seconds)
        tick()
    }

    /// 只给自检用：把今天攒下的番茄挪到昨天，模拟「昨天做了几个，今天接着做」。
    func debugMoveCycleToYesterday() {
        cycleDay = cycleDay.flatMap { Calendar.current.date(byAdding: .day, value: -1, to: $0) }
    }

    // MARK: - 计时

    private func run(for seconds: TimeInterval) {
        endDate = Date().addingTimeInterval(seconds)
        remainingSeconds = Int(ceil(seconds))
        state = .running
        beginActivity()
        startTicker()
    }

    private func haltClock() {
        stopTicker()
        endActivity()
        endDate = nil
        pausedRemaining = 0
        pausedBySleep = false
    }

    private func setKind(_ newKind: SessionKind) {
        kind = newKind
        totalSeconds = settings.seconds(for: newKind)
        remainingSeconds = totalSeconds
    }

    private func applySettingsIfIdle() {
        guard state == .idle || state == .ringing else { return }
        let total = settings.seconds(for: kind)
        guard total != totalSeconds || remainingSeconds != total else { return }
        totalSeconds = total
        remainingSeconds = total
    }

    private func startTicker() {
        stopTicker()
        guard let endDate else { return }
        // 让每次触发都落在整秒刚过的位置，倒计时不会忽快忽慢。
        let left = endDate.timeIntervalSinceNow
        let offset = left - floor(left)
        let timer = Timer(fire: Date().addingTimeInterval(offset + 0.02), interval: 1, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer.tolerance = 0.05
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    private func tick() {
        guard state == .running, let endDate else { return }
        let left = endDate.timeIntervalSinceNow
        if left <= 0 {
            finish()
            return
        }
        let seconds = Int(ceil(left))
        if seconds != remainingSeconds {
            remainingSeconds = seconds
        }
    }

    private func finish() {
        haltClock()
        let finished = kind
        lastFinishedKind = finished

        var finishedTaskTitle: String?
        let next: SessionKind
        if finished == .focus {
            // 番茄记到「现在的当前任务」；开始后被勾掉了，就记到开始时的那个。
            let creditID = taskStore.currentTaskID ?? sessionTaskID
            let task = creditID.flatMap { taskStore.task(id: $0) }
            finishedTaskTitle = task?.title
            statsStore.addPomodoro(durationMinutes: sessionMinutes, taskID: task?.id, taskTitle: task?.title)
            if let id = task?.id { taskStore.recordPomodoro(for: id) }
            resetCycleIfNewDay()
            completedInCycle += 1
            cycleDay = Date()
            next = completedInCycle >= settings.longBreakInterval ? .longBreak : .shortBreak
        } else {
            if finished == .longBreak { completedInCycle = 0 }
            next = .focus
        }
        sessionTaskID = nil
        setKind(next)

        let nextMinutes = settings.minutes(for: next)
        // 开着全屏提醒时，专注到点直接开始休息：屏幕中间的休息倒计时一弹出来就在走
        let autoStart = finished == .focus
            ? settings.autoStartBreaks || settings.fullScreenAlert
            : settings.autoStartFocus
        if autoStart {
            start()
            alarmService.chime(finished: finished, next: next, nextMinutes: nextMinutes,
                               taskTitle: finishedTaskTitle, playSound: settings.alarmSoundEnabled)
        } else {
            state = .ringing
            alarmService.startAlarm(finished: finished, next: next, nextMinutes: nextMinutes,
                                    taskTitle: finishedTaskTitle, playSound: settings.alarmSoundEnabled)
        }
        onFinished?(finished, next, finishedTaskTitle)
    }

    // MARK: - 电脑睡眠 / 节能

    /// 合盖睡眠时先暂停，醒来接着走（原版效果也是睡眠期间不计时）。
    private func systemWillSleep() {
        guard state == .running else { return }
        pause()
        pausedBySleep = true
    }

    private func systemDidWake() {
        startNewDayIfNeeded()
        guard pausedBySleep, state == .paused else { return }
        pausedBySleep = false
        resume()
    }

    /// 计时中告诉系统别让本 App 打盹、别自动睡眠（屏幕照常熄灭），保证到点准时提醒。
    private func beginActivity() {
        guard activity == nil else { return }
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated], reason: "番茄钟正在计时")
    }

    private func endActivity() {
        if let activity {
            ProcessInfo.processInfo.endActivity(activity)
        }
        activity = nil
    }

    // MARK: - 长休息按天算

    /// 攒下的番茄是昨天（或更早）做的，就作废。面板上「今天第几个」也是零点分天，两边口径一致。
    private func cycleIsStale(_ now: Date) -> Bool {
        guard let cycleDay else { return false }
        return !Calendar.current.isDate(cycleDay, inSameDayAs: now)
    }

    /// 今天这一轮攒了几个（跨了天还没来得及清零时按 0 算）。
    var cycleCountToday: Int { cycleIsStale(Date()) ? 0 : completedInCycle }

    /// 跨了天就清零从头数；返回 true 表示刚清过。
    @discardableResult
    private func resetCycleIfNewDay(now: Date = Date()) -> Bool {
        guard cycleIsStale(now) else { return false }
        completedInCycle = 0
        cycleDay = nil
        return true
    }

    /// 过了零点、电脑醒来时查一次：跨了天就从头数，昨天剩下、还没开始的休息也换回专注。
    /// 正在跑的、正在响铃的不动。
    private func startNewDayIfNeeded() {
        guard resetCycleIfNewDay(), state == .idle, kind.isBreak else { return }
        setKind(.focus)
    }

    // MARK: - 预计几点做完

    /// 照现在的设置和进度，再做 count 个番茄大概几点做完：中间的短休息、长休息都算上，
    /// 正在跑的这一段按剩下的时间算。
    func estimatedFinish(afterPomodoros count: Int, now: Date = Date()) -> Date? {
        guard count > 0 else { return nil }
        let inSession = state == .running || state == .paused
        let interval = settings.longBreakInterval
        var cycle = cycleIsStale(now) ? 0 : completedInCycle
        var seconds = 0
        if kind.isBreak {
            seconds += inSession ? remainingSeconds : totalSeconds
            if kind == .longBreak { cycle = 0 }
        }
        for index in 0..<count {
            if cycle >= interval { cycle = 0 }
            let focusInProgress = index == 0 && kind == .focus && inSession
            seconds += focusInProgress ? remainingSeconds : settings.seconds(for: .focus)
            cycle += 1
            if index < count - 1 {
                seconds += settings.seconds(for: cycle >= interval ? .longBreak : .shortBreak)
            }
        }
        return now.addingTimeInterval(Double(seconds) * AppSettings.timeScale)
    }

    // MARK: - 格式化

    static func formatClock(_ totalSeconds: Int) -> String {
        let safe = max(0, totalSeconds)
        return String(format: "%02d:%02d", safe / 60, safe % 60)
    }

    static func formatDuration(minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        if hours > 0 {
            return rest > 0 ? "\(hours) 小时 \(rest) 分" : "\(hours) 小时"
        }
        return "\(rest) 分钟"
    }

    static func formatDuration(seconds: Int) -> String {
        formatDuration(minutes: max(0, seconds) / 60)
    }
}
