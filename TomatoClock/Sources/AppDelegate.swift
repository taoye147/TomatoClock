import AppKit
import Combine
import SwiftUI

/// 面板的界面状态：当前页、是否固定，以及需要 AppDelegate 处理的动作。
final class PanelState: ObservableObject {
    enum Page {
        case main
        case settings
        case stats
    }

    @Published var page: Page = .main
    @Published var isPinned = false

    var close: () -> Void = {}
    /// 设置页的「预览」：看一眼全屏提醒长什么样。
    var previewFullScreenAlert: () -> Void = {}
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let settings = AppSettings()
    let statsStore = StatsStore()
    let taskStore = TaskStore()
    let panelState = PanelState()
    private(set) lazy var model = PomodoroModel(settings: settings, statsStore: statsStore, taskStore: taskStore)
    let fullScreenAlert = FullScreenAlertController()

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var outsideClickMonitor: Any?
    private var cancellables = Set<AnyCancellable>()
    private lazy var tomatoImage: NSImage = Self.makeTomatoImage()

    static let statusFont = NSFont.monospacedDigitSystemFont(
        ofSize: NSFont.menuBarFont(ofSize: 0).pointSize,
        weight: .semibold
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "--snapshot"), arguments.indices.contains(index + 1) {
            SnapshotRenderer.run(app: self, outputDirectory: URL(fileURLWithPath: arguments[index + 1]))
            return
        }
        if arguments.contains("--selftest") {
            SelfTest.run(app: self)
            return
        }

        NSApp.setActivationPolicy(.accessory)
        handleTerminationSignal()

        panelState.close = { [weak self] in self?.closePopover(restoreFocus: true) }
        model.alarmService.onResponse = { [weak self] response, finished in
            self?.model.handleAlarmResponse(response, finishedRaw: finished)
        }
        configureFullScreenAlert()
        panelState.previewFullScreenAlert = { [weak self] in
            guard let self else { return }
            self.fullScreenAlert.show(self.model.previewFullScreenContent(), closingWhenStateLeaves: nil)
        }

        configurePopover()
        configureStatusItem()
        model.startServices()
    }

    /// 到点全屏提醒接上计时核心（自检也走这里）：一段到点就弹；点空白或按键 = 点通知本身（休息完则停下）；
    /// 点「回来继续」卡片里的「继续专注」按钮 = 通知上的「开始下一个番茄」；在通知、面板、右键菜单里操作过，它自己收起。
    func configureFullScreenAlert() {
        fullScreenAlert.onUserDismiss = { [weak self] startFocus in
            self?.model.handleAlarmResponse(startFocus ? .continueWork : .defaultTap, finishedRaw: nil)
        }
        model.onFinished = { [weak self] finished, next, finishedTaskTitle in
            guard let self, self.settings.fullScreenAlert else { return }
            let content = self.model.fullScreenContent(finished: finished, next: next,
                                                       finishedTaskTitle: finishedTaskTitle)
            self.fullScreenAlert.show(content, closingWhenStateLeaves: self.model.state)
        }
        model.$state
            .sink { [weak self] state in self?.fullScreenAlert.modelStateChanged(to: state) }
            .store(in: &cancellables)
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stopServices()
    }

    private var terminationSignal: DispatchSourceSignal?

    /// 重装脚本用 kill 关掉旧版时，也走正常退出：先把今天的屏幕时长存好再退。
    /// （原版收到 kill 直接死掉，正在记的那一段屏幕时长会丢。）
    private func handleTerminationSignal() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        terminationSignal = source
    }

    func applicationDidResignActive(_ notification: Notification) {
        if !panelState.isPinned { closePopover() }
    }

    /// 在访达里再双击一次 App：直接弹出面板。
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPopover()
        return false
    }

    // MARK: - 菜单栏图标

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item
        if let button = item.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "番茄钟：左键打开面板，右键快捷菜单"
        }
        updateStatusItem()

        model.objectWillChange
            .merge(with: settings.objectWillChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateStatusItem() }
            .store(in: &cancellables)
    }

    private func updateStatusItem() {
        guard let button = statusItem?.button else { return }
        let content = statusContent()
        button.image = content.image
        if content.title.isEmpty {
            button.title = ""
            button.imagePosition = .imageOnly
        } else {
            button.imagePosition = .imageLeading
            button.attributedTitle = NSAttributedString(
                string: " " + content.title,
                attributes: [.font: Self.statusFont]
            )
        }
    }

    /// 菜单栏显示内容：番茄（休息时是杯子）加倒计时，空闲时显示下一段时长（如 25:00），
    /// 响铃时显示「专注完成 / 休息结束」。
    func statusContent() -> (image: NSImage, title: String) {
        let time = settings.showTimeInMenuBar ? model.timeText : ""
        switch model.state {
        case .idle, .running:
            return (model.kind == .focus ? tomatoImage : Self.symbolImage("cup.and.saucer.fill"), time)
        case .paused:
            return (Self.symbolImage("pause.circle.fill"), time)
        case .ringing:
            return (Self.symbolImage("bell.fill"), model.lastFinishedKind == .focus ? "专注完成" : "休息结束")
        }
    }

    private static func symbolImage(_ name: String) -> NSImage {
        let configuration = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) ?? NSImage()
        image.isTemplate = true
        return image
    }

    private static func makeTomatoImage() -> NSImage {
        let size: CGFloat = 14
        let renderer = ImageRenderer(content: TomatoIconView(size: size))
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        guard let image = renderer.nsImage else { return symbolImage("timer") }
        image.size = NSSize(width: size, height: size * 1.16)
        image.isTemplate = false
        return image
    }

    // MARK: - 点击

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            togglePopover()
        }
    }

    private func showMenu() {
        guard let statusItem else { return }
        if !panelState.isPinned { closePopover() }
        statusItem.menu = makeMenu()
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        menu.addItem(menuItem(model.primaryTitle, #selector(menuPrimary)))
        let reset = menuItem(model.state == .ringing ? "停止提醒" : "重置这一段", #selector(menuReset))
        reset.isEnabled = model.canReset
        menu.addItem(reset)
        menu.addItem(menuItem(model.skipTitle, #selector(menuSkip)))

        if let task = taskStore.currentTask {
            let info = NSMenuItem(title: "当前任务：\(task.title)", action: nil, keyEquivalent: "")
            info.isEnabled = false
            menu.addItem(info)
        }

        menu.addItem(.separator())
        menu.addItem(menuItem("打开面板", #selector(menuOpenPanel)))
        menu.addItem(menuItem("番茄统计", #selector(menuStats)))
        menu.addItem(menuItem("设置", #selector(menuSettings)))
        menu.addItem(.separator())
        menu.addItem(menuItem("退出番茄钟", #selector(menuQuit), key: "q"))
        return menu
    }

    private func menuItem(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func menuPrimary() { model.primaryAction() }
    @objc private func menuReset() { model.reset() }
    @objc private func menuSkip() { model.skip() }
    @objc private func menuOpenPanel() { DispatchQueue.main.async { self.showPopover() } }
    @objc private func menuStats() { DispatchQueue.main.async { self.showPopover(page: .stats) } }
    @objc private func menuSettings() { DispatchQueue.main.async { self.showPopover(page: .settings) } }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    // MARK: - 面板

    private func configurePopover() {
        let popover = NSPopover()
        // 自己管什么时候收起：点外面收起，固定后不收起。
        popover.behavior = .applicationDefined
        popover.animates = true
        popover.delegate = self

        let root = PanelView()
            .environmentObject(model)
            .environmentObject(taskStore)
            .environmentObject(statsStore)
            .environmentObject(settings)
            .environmentObject(panelState)
            .environmentObject(model.screenTracker)
        let host = NSHostingController(rootView: root)
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        self.popover = popover
    }

    private func togglePopover() {
        guard let popover else { return }
        if popover.isShown {
            closePopover(restoreFocus: true)
        } else {
            showPopover()
        }
    }

    private func showPopover(page: PanelState.Page = .main) {
        guard let popover, let button = statusItem?.button else { return }
        panelState.page = page
        activateApp()
        if !popover.isShown {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
        popover.contentViewController?.view.window?.makeKey()
        startOutsideClickMonitor()
    }

    /// restoreFocus：用户自己收起面板（再点图标 / 按 Esc）时，把键盘焦点还给刚才在用的 App。
    private func closePopover(restoreFocus: Bool = false) {
        guard let popover, popover.isShown else { return }
        restoreFocusAfterClose = restoreFocus
        popover.performClose(nil)
    }

    private var restoreFocusAfterClose = false

    func popoverDidClose(_ notification: Notification) {
        stopOutsideClickMonitor()
        panelState.page = .main
        let shouldRestore = restoreFocusAfterClose
        restoreFocusAfterClose = false
        // 设置窗口（Cmd+,）开着时不动焦点。
        let hasOpenWindow = NSApp.windows.contains { $0.isVisible && $0.styleMask.contains(.titled) }
        if shouldRestore, !hasOpenWindow, NSApp.isActive {
            NSApp.hide(nil)
        }
    }

    private func startOutsideClickMonitor() {
        stopOutsideClickMonitor()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, !self.panelState.isPinned else { return }
            self.closePopover()
        }
    }

    private func stopOutsideClickMonitor() {
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
        }
        outsideClickMonitor = nil
    }

    private func activateApp() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
