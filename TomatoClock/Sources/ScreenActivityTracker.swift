import AppKit
import Foundation

final class ScreenActivityTracker: ObservableObject {
    @Published private(set) var activeSessionStart: Date?

    private let statsStore: StatsStore
    private var observers: [NSObjectProtocol] = []

    init(statsStore: StatsStore) {
        self.statsStore = statsStore
    }

    func start() {
        guard activeSessionStart == nil else { return }
        activeSessionStart = Date()

        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.endActiveSession()
        })

        observers.append(center.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.beginActiveSession()
        })
    }

    func stop() {
        endActiveSession()
        let center = NSWorkspace.shared.notificationCenter
        observers.forEach { center.removeObserver($0) }
        observers.removeAll()
    }

    private func beginActiveSession() {
        guard activeSessionStart == nil else { return }
        activeSessionStart = Date()
    }

    private func endActiveSession() {
        guard let start = activeSessionStart else { return }
        let end = Date()
        activeSessionStart = nil
        statsStore.addScreenUsage(start: start, end: end)
    }
}
