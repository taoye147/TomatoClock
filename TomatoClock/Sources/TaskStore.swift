import Foundation

struct TaskItem: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var isDone: Bool
    var createdAt: Date
    var completedAt: Date?
    /// 预计要几个番茄，0 表示没设。
    var estimatedPomodoros: Int
    var completedPomodoros: Int

    init(title: String) {
        id = UUID()
        self.title = title
        isDone = false
        createdAt = Date()
        completedAt = nil
        estimatedPomodoros = 0
        completedPomodoros = 0
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, isDone, createdAt, completedAt, estimatedPomodoros, completedPomodoros
    }

    // 缺字段时用默认值，以后加字段也不会把旧清单读坏。
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        isDone = try container.decodeIfPresent(Bool.self, forKey: .isDone) ?? false
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        completedAt = try container.decodeIfPresent(Date.self, forKey: .completedAt)
        estimatedPomodoros = try container.decodeIfPresent(Int.self, forKey: .estimatedPomodoros) ?? 0
        completedPomodoros = try container.decodeIfPresent(Int.self, forKey: .completedPomodoros) ?? 0
    }
}

private struct PersistedTasks: Codable {
    var tasks: [TaskItem]
    var currentTaskID: UUID?
}

/// 任务清单，存在 tasks.json。
final class TaskStore: ObservableObject {
    @Published private(set) var tasks: [TaskItem] = []
    @Published private(set) var currentTaskID: UUID?

    private let fileURL = Storage.fileURL("tasks.json")

    init() {
        load()
    }

    var activeTasks: [TaskItem] {
        tasks.filter { !$0.isDone }
    }

    /// 没做完的任务按预计番茄数还差几个（没设预计的不算）。
    var remainingEstimatedPomodoros: Int {
        activeTasks.reduce(0) { $0 + max(0, $1.estimatedPomodoros - $1.completedPomodoros) }
    }

    var doneTasks: [TaskItem] {
        tasks.filter(\.isDone).sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }

    var currentTask: TaskItem? {
        guard let currentTaskID else { return nil }
        return tasks.first { $0.id == currentTaskID && !$0.isDone }
    }

    func task(id: UUID) -> TaskItem? {
        tasks.first { $0.id == id }
    }

    @discardableResult
    func add(_ rawTitle: String) -> Bool {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return false }
        let item = TaskItem(title: String(title.prefix(200)))
        tasks.append(item)
        // 还没选当前任务时，新加的就是当前任务，开始专注就记到它上面。
        if currentTask == nil { currentTaskID = item.id }
        save()
        return true
    }

    func toggleDone(_ id: UUID) {
        guard let index = index(of: id) else { return }
        tasks[index].isDone.toggle()
        tasks[index].completedAt = tasks[index].isDone ? Date() : nil
        if tasks[index].isDone, currentTaskID == id { currentTaskID = nil }
        save()
    }

    func rename(_ id: UUID, to rawTitle: String) {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, let index = index(of: id), tasks[index].title != title else { return }
        tasks[index].title = String(title.prefix(200))
        save()
    }

    func setEstimate(_ id: UUID, to count: Int) {
        guard let index = index(of: id) else { return }
        tasks[index].estimatedPomodoros = min(max(count, 0), 99)
        save()
    }

    func setCurrent(_ id: UUID?) {
        if let id, task(id: id)?.isDone ?? true { return }
        guard currentTaskID != id else { return }
        currentTaskID = id
        save()
    }

    func recordPomodoro(for id: UUID) {
        guard let index = index(of: id) else { return }
        tasks[index].completedPomodoros += 1
        save()
    }

    func delete(_ id: UUID) {
        tasks.removeAll { $0.id == id }
        if currentTaskID == id { currentTaskID = nil }
        save()
    }

    func clearDone() {
        tasks.removeAll(where: \.isDone)
        save()
    }

    /// 拖拽排序：把 id 挪到 targetID 的位置。
    func move(_ id: UUID, onto targetID: UUID) {
        guard id != targetID, let from = index(of: id), let to = index(of: targetID) else { return }
        let item = tasks.remove(at: from)
        tasks.insert(item, at: to)
        save()
    }

    func moveToTop(_ id: UUID) {
        guard let from = index(of: id), from > 0 else { return }
        let item = tasks.remove(at: from)
        tasks.insert(item, at: 0)
        save()
    }

    private func index(of id: UUID) -> Int? {
        tasks.firstIndex { $0.id == id }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            let persisted = try Storage.decoder.decode(PersistedTasks.self, from: data)
            tasks = persisted.tasks
            currentTaskID = persisted.currentTaskID
        } catch {
            Storage.setAsideUnreadable(fileURL)
        }
    }

    private func save() {
        let persisted = PersistedTasks(tasks: tasks, currentTaskID: currentTaskID)
        guard let data = try? Storage.encoder.encode(persisted) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }
}
