import AppKit
import SwiftUI

/// 自检用：`TomatoClock --snapshot <目录>` 把面板（计时、设置、统计页）和菜单栏图标画成 PNG 后退出。
/// 配合环境变量 TOMATO_DATA_DIR 使用测试数据，不碰真实记录。
@MainActor
enum SnapshotRenderer {
    static func run(app: AppDelegate, outputDirectory: URL) {
        try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let light = NSAppearance(named: .aqua)!
        let dark = NSAppearance(named: .darkAqua)!

        func save(_ name: String, appearance: NSAppearance = light) {
            render(panel(app), width: PanelMetrics.width, appearance: appearance,
                   to: outputDirectory.appendingPathComponent(name))
        }

        app.panelState.page = .main
        save("panel-idle-light.png")
        save("panel-idle-dark.png", appearance: dark)

        app.model.start()
        app.model.debugAdvance(by: 9 * 60 + 23)
        save("panel-running-light.png")
        save("panel-running-dark.png", appearance: dark)
        renderStatusButton(app, to: outputDirectory.appendingPathComponent("status-running.png"))

        app.model.pause()
        renderStatusButton(app, to: outputDirectory.appendingPathComponent("status-paused.png"))
        app.model.reset()
        renderStatusButton(app, to: outputDirectory.appendingPathComponent("status-idle.png"))

        app.model.selectKind(.shortBreak)
        app.model.start()
        app.model.debugAdvance(by: 70)
        save("panel-break-light.png")
        renderStatusButton(app, to: outputDirectory.appendingPathComponent("status-break.png"))
        app.model.reset()
        app.model.selectKind(.focus)

        app.panelState.page = .settings
        save("panel-settings-light.png")
        save("panel-settings-dark.png", appearance: dark)
        app.panelState.page = .main

        app.panelState.page = .stats
        save("panel-stats-light.png")
        save("panel-stats-dark.png", appearance: dark)
        app.panelState.page = .main

        // 全屏提醒（系统毛玻璃截不到，拿虚化的假桌面垫底，只看排版）
        let screen = CGSize(width: 1512, height: 982)
        typealias Countdown = FullScreenAlertContent.Countdown
        let samples: [(String, FullScreenAlertContent)] = [
            ("fullscreen-focus-done.png", FullScreenAlertContent(
                finished: .focus, next: .shortBreak, nextMinutes: 5, taskTitle: "整理产品需求文档", todayCount: 3,
                cycleDone: 3, cycleLength: 4, nextAlreadyStarted: true, tip: "站起来，看看窗外",
                countdown: Countdown(endsAt: Date().addingTimeInterval(272.4), total: 300))),
            ("fullscreen-long-break.png", FullScreenAlertContent(
                finished: .focus, next: .longBreak, nextMinutes: 15, taskTitle: nil, todayCount: 4,
                cycleDone: 4, cycleLength: 4, nextAlreadyStarted: true, tip: "起来走走，别看屏幕",
                countdown: Countdown(endsAt: Date().addingTimeInterval(897.4), total: 900))),
            ("fullscreen-break-done.png", FullScreenAlertContent(
                finished: .shortBreak, next: .focus, nextMinutes: 25, taskTitle: "整理产品需求文档", todayCount: 3,
                cycleDone: 3, cycleLength: 4, nextAlreadyStarted: false, tip: "先想好第一步做什么"))
        ]
        for (name, content) in samples {
            let view = ZStack {
                FullScreenAlertSnapshotBackdrop()
                FullScreenAlertView(content: content, animatesIn: false)
            }
            .frame(width: screen.width, height: screen.height)
            render(view, width: screen.width, height: screen.height, appearance: dark,
                   to: outputDirectory.appendingPathComponent(name))
        }

        exit(0)
    }

    private static func panel(_ app: AppDelegate) -> some View {
        PanelView()
            .environmentObject(app.model)
            .environmentObject(app.taskStore)
            .environmentObject(app.statsStore)
            .environmentObject(app.settings)
            .environmentObject(app.panelState)
            .environmentObject(app.model.screenTracker)
    }

    private static func render<V: View>(_ view: V, width: CGFloat, height: CGFloat? = nil,
                                        appearance: NSAppearance, to url: URL) {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        host.appearance = appearance
        var size = host.fittingSize
        size.width = width
        if let height { size.height = height }
        if size.height < 50 { size.height = 600 }
        snapshot(host, size: size, appearance: appearance, to: url)
    }

    private static func renderStatusButton(_ app: AppDelegate, to url: URL) {
        let content = app.statusContent()
        let button = NSButton(frame: NSRect(x: 0, y: 0, width: 100, height: 24))
        button.isBordered = false
        button.image = content.image
        if content.title.isEmpty {
            button.imagePosition = .imageOnly
            button.title = ""
        } else {
            button.imagePosition = .imageLeading
            button.attributedTitle = NSAttributedString(string: " " + content.title,
                                                        attributes: [.font: AppDelegate.statusFont])
        }
        button.sizeToFit()
        let container = NSView(frame: NSRect(x: 0, y: 0, width: button.frame.width + 16, height: 24))
        button.setFrameOrigin(NSPoint(x: 8, y: (24 - button.frame.height) / 2))
        container.addSubview(button)
        snapshot(container, size: container.frame.size, appearance: NSAppearance(named: .aqua)!, to: url)
    }

    private static func snapshot(_ view: NSView, size: NSSize, appearance: NSAppearance, to url: URL) {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.appearance = appearance
        window.backgroundColor = .windowBackgroundColor
        window.contentView = view
        view.frame = NSRect(origin: .zero, size: size)
        window.setFrameOrigin(NSPoint(x: -30000, y: -30000))
        window.orderFrontRegardless()
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        view.layoutSubtreeIfNeeded()
        if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: rep)
            if let data = rep.representation(using: .png, properties: [:]) {
                try? data.write(to: url)
            }
        }
        window.orderOut(nil)
    }
}
