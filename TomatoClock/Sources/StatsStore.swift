import Foundation

enum DayPeriod: String, Codable {
    case morning
    case afternoon
}

struct PomodoroRecord: Codable, Identifiable {
    var id: UUID
    var completedAt: Date
    var durationMinutes: Int
    var period: DayPeriod
    /// 2.0 起新增：这个番茄记在哪个任务上（旧记录没有这两项）。
    var taskID: UUID?
    var taskTitle: String?
}

struct ScreenUsageRecord: Codable, Identifiable {
    var id: UUID
    var start: Date
    var end: Date

    var seconds: Int {
        max(0, Int(end.timeIntervalSince(start)))
    }
}

struct DailyStats: Identifiable {
    var id: Date { date }
    let date: Date
    let morningPomodoros: Int
    let afternoonPomodoros: Int

    var total: Int { morningPomodoros + afternoonPomodoros }
}

struct TaskShare: Identifiable {
    let title: String
    let count: Int
    let minutes: Int
    var id: String { title }
}

private struct PersistedStats: Codable {
    var pomodoros: [PomodoroRecord] = []
    var screenUsages: [ScreenUsageRecord] = []
}

final class StatsStore: ObservableObject {
    /// 原版就按 14 点划分上午 / 下午，沿用。
    static let afternoonStartHour = 14
    static let unassignedTaskTitle = "未指定任务"

    @Published private(set) var pomodoros: [PomodoroRecord] = []
    @Published private(set) var screenUsages: [ScreenUsageRecord] = []

    private let calendar = Calendar.current
    private let fileURL = Storage.fileURL("stats.json")

    init() {
        load()
    }

    func addPomodoro(durationMinutes: Int, taskID: UUID?, taskTitle: String?, at date: Date = Date()) {
        let record = PomodoroRecord(
            id: UUID(),
            completedAt: date,
            durationMinutes: durationMinutes,
            period: Self.period(for: date),
            taskID: taskID,
            taskTitle: taskTitle
        )
        pomodoros.append(record)
        save()
    }

    func addScreenUsage(start: Date, end: Date) {
        guard end.timeIntervalSince(start) >= 1 else { return }

        let splitRecords = splitByDay(start: start, end: end).map {
            ScreenUsageRecord(id: UUID(), start: $0.start, end: $0.end)
        }
        screenUsages.append(contentsOf: splitRecords)
        save()
    }

    func todayPomodoroCount() -> Int {
        todayRecords().count
    }

    func todayFocusMinutes() -> Int {
        todayRecords().reduce(0) { $0 + $1.durationMinutes }
    }

    func todayTaskShares() -> [TaskShare] {
        let groups = Dictionary(grouping: todayRecords()) { $0.taskTitle ?? Self.unassignedTaskTitle }
        return groups
            .map { title, records in
                TaskShare(title: title, count: records.count, minutes: records.reduce(0) { $0 + $1.durationMinutes })
            }
            .sorted { $0.count == $1.count ? $0.title < $1.title : $0.count > $1.count }
    }

    func screenSecondsToday(activeSessionStart: Date?) -> Int {
        let stored = screenUsages
            .filter { calendar.isDateInToday($0.start) || calendar.isDateInToday($0.end) }
            .reduce(0) { $0 + secondsWithinToday($1.start, $1.end) }

        guard let activeSessionStart else { return stored }
        return stored + secondsWithinToday(activeSessionStart, Date())
    }

    func lastSevenDays() -> [DailyStats] {
        let todayStart = calendar.startOfDay(for: Date())
        return (0..<7).reversed().map { offset in
            let date = calendar.date(byAdding: .day, value: -offset, to: todayStart) ?? todayStart
            let records = pomodoros.filter { calendar.isDate($0.completedAt, inSameDayAs: date) }
            return DailyStats(
                date: date,
                morningPomodoros: records.filter { $0.period == .morning }.count,
                afternoonPomodoros: records.filter { $0.period == .afternoon }.count
            )
        }
    }

    private func todayRecords() -> [PomodoroRecord] {
        pomodoros.filter { calendar.isDateInToday($0.completedAt) }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            let persisted = try Storage.decoder.decode(PersistedStats.self, from: data)
            pomodoros = persisted.pomodoros
            screenUsages = persisted.screenUsages
        } catch {
            // 原版读失败会当成空数据，下次保存直接把旧记录覆盖掉；现在先留底。
            Storage.setAsideUnreadable(fileURL)
        }
    }

    private func save() {
        let persisted = PersistedStats(pomodoros: pomodoros, screenUsages: screenUsages)
        guard let data = try? Storage.encoder.encode(persisted) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }

    private func secondsWithinToday(_ start: Date, _ end: Date) -> Int {
        let todayStart = calendar.startOfDay(for: Date())
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: todayStart) else { return 0 }
        let clippedStart = max(start, todayStart)
        let clippedEnd = min(end, tomorrow)
        return max(0, Int(clippedEnd.timeIntervalSince(clippedStart)))
    }

    private func splitByDay(start: Date, end: Date) -> [(start: Date, end: Date)] {
        var result: [(start: Date, end: Date)] = []
        var cursor = start

        while cursor < end {
            let dayStart = calendar.startOfDay(for: cursor)
            let nextDay = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? end
            let segmentEnd = min(nextDay, end)
            result.append((cursor, segmentEnd))
            cursor = segmentEnd
        }

        return result
    }

    static func period(for date: Date) -> DayPeriod {
        Calendar.current.component(.hour, from: date) < afternoonStartHour ? .morning : .afternoon
    }
}
