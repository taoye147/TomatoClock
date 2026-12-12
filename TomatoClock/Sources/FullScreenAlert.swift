import AppKit
import Combine
import SwiftUI

// 到点全屏提醒（毛玻璃卡片样式）。
// 一段结束时盖住所有屏幕：背后是系统毛玻璃虚化的当前屏幕，中间一张玻璃卡片。
// 专注到点直接开始休息，卡片中间是休息倒计时；没人点就一直盖着，休息走完直接换成「回来继续」。
// 不锁屏：点一下或按任意键就收起。休息中 = 回到桌面、休息照常计时。
// 休息走完那屏（回来继续）：卡片里有「继续专注」按钮，点它直接开始下一个番茄；
// 点空白处、卡片其他区域或按任意键，只停铃、收起，停下来不开始倒计时。
// 刚弹出（或刚换成回来继续）的 0.8 秒内点击和按键不算，正在打字时不会一下就关掉，按的键也不会打进别的 App。

/// 卡片上显示什么。
struct FullScreenAlertContent: Equatable {
    /// 刚结束的这一段
    var finished: SessionKind
    /// 下一段
    var next: SessionKind
    var nextMinutes: Int
    /// 专注结束：刚做的任务；休息结束：接下来的任务
    var taskTitle: String?
    /// 今天完成了几个番茄
    var todayCount: Int
    /// 这一轮（离长休息）做了几个，按天算
    var cycleDone: Int
    var cycleLength: Int
    /// 开了「自动开始」：下一段已经在走了
    var nextAlreadyStarted: Bool
    var tip: String
    var isPreview = false
    /// 休息已经开始：卡片中间的倒计时
    var countdown: Countdown?

    struct Countdown: Equatable {
        /// 跟菜单栏同一个结束时刻
        var endsAt: Date
        /// 这段休息一共多长（秒），算底下那条线还剩多少
        var total: TimeInterval
    }

    var eyebrow: String { finished == .focus ? "专注完成" : "休息结束" }

    var headline: String {
        switch next {
        case .focus: return "回来继续"
        case .shortBreak: return "休息一下"
        case .longBreak: return "长休息"
        }
    }

    var meta: String {
        if finished == .focus {
            return [taskTitle, "今天第 \(todayCount) 个番茄"].compactMap { $0 }.joined(separator: " · ")
        }
        if let taskTitle { return "下一个：\(taskTitle)" }
        return "今天已经 \(todayCount) 个番茄"
    }

    var nextLabel: String {
        if countdown != nil { return "休息到" }
        return nextAlreadyStarted ? "已经开始" : "接下来"
    }

    var nextValue: String {
        if let countdown { return Self.timeOfDay.string(from: countdown.endsAt) }
        return "\(next.title) \(nextMinutes) 分钟"
    }

    private static let timeOfDay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    var cycleCaption: String {
        let left = cycleLength - cycleDone
        return left <= 0 ? "这一轮做满了" : "再 \(left) 个就是长休息"
    }

    /// 休息走完、下一个番茄还没开始（回来继续那屏）：显示「继续专注」按钮；点它开始专注，点别处或按键停下。
    var hasContinueButton: Bool { !isPreview && next == .focus && !nextAlreadyStarted }

    /// 底下那行提示。回来继续那屏分两截，前半句亮一点。
    var hint: String {
        if isPreview { return "这是预览 · 点一下或按任意键退出" }
        if hasContinueButton { return Self.continueHintLead + " · 点空白处或按任意键停下" }
        if countdown != nil { return "点一下或按任意键回到桌面，休息照常计时" }
        return !nextAlreadyStarted && next.isBreak ? "点一下或按任意键，开始休息" : "点一下或按任意键，回到桌面"
    }

    static let continueHintLead = "点「继续专注」开始下一个番茄"

    /// 深色毛玻璃上用的亮色：要专注是番茄红，短休息是薄荷绿，长休息是天蓝。
    var accent: Color {
        switch next {
        case .focus: return Color(red: 1.0, green: 0.52, blue: 0.40)
        case .shortBreak: return Color(red: 0.36, green: 0.84, blue: 0.68)
        case .longBreak: return Color(red: 0.47, green: 0.71, blue: 1.0)
        }
    }

    /// 压在毛玻璃上的那层颜色，跟面板里三段的颜色一致。
    var tint: Color { Theme.color(for: next) }

    static func randomTip(for next: SessionKind, minutes: Int) -> String {
        switch next {
        case .shortBreak:
            return ["站起来，看看窗外", "喝口水", "伸个懒腰，转转脖子", "闭上眼睛，深呼吸三次", "看看 6 米外的东西，20 秒"]
                .randomElement()!
        case .longBreak:
            return ["起来走走，别看屏幕", "去倒杯水，顺便走两步", "离开座位，活动一下肩膀"].randomElement()!
        case .focus:
            return ["先想好第一步做什么", "把手机放远一点", "接下来这 \(minutes) 分钟，只做这一件事"].randomElement()!
        }
    }
}

extension PomodoroModel {
    /// 一段刚结束时卡片上的内容。
    func fullScreenContent(finished: SessionKind, next: SessionKind, finishedTaskTitle: String?) -> FullScreenAlertContent {
        let interval = settings.longBreakInterval
        let currentTitle = taskStore.currentTaskID.flatMap { taskStore.task(id: $0)?.title }
        let minutes = settings.minutes(for: next)
        return FullScreenAlertContent(
            finished: finished,
            next: next,
            nextMinutes: minutes,
            taskTitle: finished == .focus ? finishedTaskTitle : currentTitle,
            todayCount: statsStore.todayPomodoroCount(),
            cycleDone: min(cycleCountToday, interval),
            cycleLength: interval,
            nextAlreadyStarted: state == .running,
            tip: FullScreenAlertContent.randomTip(for: next, minutes: minutes),
            countdown: next.isBreak && state == .running
                ? endDate.map { FullScreenAlertContent.Countdown(endsAt: $0, total: TimeInterval(totalSeconds)) }
                : nil
        )
    }

    /// 设置里的「预览」：拿现在的任务和今天的进度，假装刚做完一个番茄。
    func previewFullScreenContent() -> FullScreenAlertContent {
        let interval = settings.longBreakInterval
        let done = min(cycleCountToday + 1, interval)
        let next: SessionKind = done >= interval ? .longBreak : .shortBreak
        let minutes = settings.minutes(for: next)
        return FullScreenAlertContent(
            finished: .focus,
            next: next,
            nextMinutes: minutes,
            taskTitle: taskStore.currentTaskID.flatMap { taskStore.task(id: $0)?.title },
            todayCount: statsStore.todayPomodoroCount() + 1,
            cycleDone: done,
            cycleLength: interval,
            nextAlreadyStarted: true,
            tip: FullScreenAlertContent.randomTip(for: next, minutes: minutes),
            isPreview: true,
            countdown: FullScreenAlertContent.Countdown(
                endsAt: Date().addingTimeInterval(TimeInterval(settings.seconds(for: next))),
                total: TimeInterval(settings.seconds(for: next)))
        )
    }
}

// MARK: - 窗口

/// 用户在全屏提醒上的操作：点中「继续专注」按钮开始专注，点别处或按键则停下收起。
enum AlertInput: Equatable {
    case continueButton
    case dismiss
}

/// 盖住一块屏幕的面板。不激活番茄钟本身（别的 App 的菜单栏、焦点都不动），但能收到点击和按键。
final class AlertPanel: NSPanel {
    var onInput: ((AlertInput) -> Void)?
    /// 卡片画在这里；接着弹下一屏时直接换它的内容，毛玻璃不动
    var host: NSHostingView<FullScreenAlertView>?
    /// 「继续专注」按钮在内容视图坐标系（左上角原点，单位 pt）中的区域；没有按钮时为 nil。
    var continueButtonFrame: CGRect?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            onInput?(isPointInContinueButton(event.locationInWindow) ? .continueButton : .dismiss)
        case .rightMouseDown, .otherMouseDown:
            onInput?(.dismiss)
        case .keyDown:
            onInput?(.dismiss)
        case .flagsChanged:
            // 单按 ⌘ ⇧ ⌥ ⌃ 也算按了键；松开不算。
            if !event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty { onInput?(.dismiss) }
        case .leftMouseUp, .rightMouseUp, .otherMouseUp, .keyUp:
            break
        default:
            super.sendEvent(event)
        }
    }

    /// 把窗口事件坐标（左下角原点）换算成 SwiftUI 内容坐标（左上角原点），判断是否落在按钮内。
    func isPointInContinueButton(_ windowPoint: NSPoint) -> Bool {
        guard let rect = continueButtonFrame, !rect.isEmpty else { return false }
        let point: CGPoint
        if let host {
            let local = host.convert(windowPoint, from: nil)
            point = host.isFlipped ? local : CGPoint(x: local.x, y: host.bounds.height - local.y)
        } else {
            point = CGPoint(x: windowPoint.x, y: frame.height - windowPoint.y)
        }
        return rect.contains(point)
    }
}

@MainActor
final class FullScreenAlertController {
    /// 自检时不真的弹窗，只记下弹了什么。
    static var isHeadless = false
    /// 刚弹出这段时间里的点击和按键不算。
    static let inputGrace: TimeInterval = 0.8

    private(set) var content: FullScreenAlertContent?
    var isShowing: Bool { content != nil }
    /// 用户点掉的（预览不算）：交给计时核心，效果同点通知。
    /// startFocus：回来继续那屏被点了一下，效果同通知上的「开始下一个番茄」。
    var onUserDismiss: ((_ startFocus: Bool) -> Void)?

    private var panels: [AlertPanel] = []
    private var shownAt = Date.distantPast
    /// 弹出时计时器的状态；在通知、面板、右键菜单里操作过（状态变了）就自己收起。
    private var watchedState: TimerState?
    /// 计时器最新的状态，和每弹一次加一的编号：状态变了晚一拍再收，紧跟着弹的下一屏能直接接上
    private var latestState: TimerState?
    private var generation = 0

    func show(_ content: FullScreenAlertContent, closingWhenStateLeaves state: TimerState?) {
        generation += 1
        let alreadyCovering = isShowing && !panels.isEmpty && panels.count == NSScreen.screens.count
        self.content = content
        watchedState = state
        shownAt = Date()
        guard !Self.isHeadless else { return }

        if alreadyCovering {
            // 休息倒计时那屏没人点、休息走完了：毛玻璃不动，卡片直接换成「回来继续」
            for panel in panels {
                panel.continueButtonFrame = nil
                panel.host?.rootView = FullScreenAlertView(
                    content: content,
                    animatesIn: false,
                    onContinueButtonFrameChange: { [weak panel] rect in panel?.continueButtonFrame = rect }
                )
            }
            return
        }
        removePanels()

        let screens = NSScreen.screens
        guard !screens.isEmpty else { return }
        let mouse = NSEvent.mouseLocation
        let keyScreen = screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main ?? screens[0]
        for screen in screens {
            let panel = makePanel(for: screen, content: content)
            panels.append(panel)
            if screen == keyScreen {
                panel.makeKeyAndOrderFront(nil)
            } else {
                panel.orderFrontRegardless()
            }
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.45
            panels.forEach { $0.animator().alphaValue = 1 }
        }
    }

    func modelStateChanged(to state: TimerState) {
        latestState = state
        guard isShowing, let watchedState, state != watchedState else { return }
        // 晚一拍再收：一段到点时状态先变、紧接着就弹下一屏，那样直接换卡片，不先收起再弹
        let pending = generation
        DispatchQueue.main.async { [weak self] in
            guard let self, self.generation == pending, let watched = self.watchedState,
                  self.latestState != watched else { return }
            self.close()
        }
    }

    /// 点击 / 按键。返回 true 表示当成「退出」处理了。`date` 只给自检用。
    @discardableResult
    func userInput(_ input: AlertInput, at date: Date = Date()) -> Bool {
        guard let content, date.timeIntervalSince(shownAt) >= Self.inputGrace else { return false }
        close()
        if !content.isPreview { onUserDismiss?(input == .continueButton && content.hasContinueButton) }
        return true
    }

    func close() {
        content = nil
        watchedState = nil
        let closing = panels
        panels = []
        guard !closing.isEmpty else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.28
            closing.forEach { $0.animator().alphaValue = 0 }
        }, completionHandler: {
            closing.forEach { $0.orderOut(nil) }
        })
    }

    private func removePanels() {
        panels.forEach { $0.orderOut(nil) }
        panels = []
    }

    private func makePanel(for screen: NSScreen, content: FullScreenAlertContent) -> AlertPanel {
        let panel = AlertPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: false)
        panel.setFrame(screen.frame, display: false)
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        panel.acceptsMouseMovedEvents = true
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.alphaValue = 0
        panel.onInput = { [weak self] input in self?.userInput(input) }

        // 背后：系统毛玻璃，虚化的是当时屏幕上的东西。
        let glass = NSVisualEffectView(frame: NSRect(origin: .zero, size: screen.frame.size))
        glass.material = .fullScreenUI
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.autoresizingMask = [.width, .height]

        let rootView = FullScreenAlertView(
            content: content,
            onContinueButtonFrameChange: { [weak panel] rect in panel?.continueButtonFrame = rect }
        )
        let host = NSHostingView(rootView: rootView)
        host.frame = glass.bounds
        host.autoresizingMask = [.width, .height]
        glass.addSubview(host)
        panel.contentView = glass
        panel.host = host
        return panel
    }
}

// MARK: - 画面

private struct ContinueButtonFrameKey: PreferenceKey {
    static var defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        if let next = nextValue() { value = next }
    }
}

struct FullScreenAlertView: View {
    let content: FullScreenAlertContent
    var onContinueButtonFrameChange: ((CGRect?) -> Void)?
    @State private var appeared: Bool
    @State private var isHoveringContinue = false

    init(content: FullScreenAlertContent, animatesIn: Bool = true,
         onContinueButtonFrameChange: ((CGRect?) -> Void)? = nil) {
        self.content = content
        self.onContinueButtonFrameChange = onContinueButtonFrameChange
        _appeared = State(initialValue: !animatesIn)
    }

    /// 换了一段（倒计时那屏走完、换成「回来继续」）就当成一张新卡片，淡出淡入
    private var cardID: String { content.eyebrow + content.headline }

    var body: some View {
        ZStack {
            // 毛玻璃上再压一层暗纱，带一点这一段的颜色
            Rectangle().fill(Color.black.opacity(0.30))
            Rectangle().fill(content.tint.opacity(0.14))

            card
                .transition(.opacity.combined(with: .scale(scale: 0.985)))
                .id(cardID)
                .padding(.bottom, 40)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 16)
                .scaleEffect(appeared ? 1 : 0.985)

            VStack {
                Spacer()
                hintLine
                    .padding(.bottom, 46)
            }
            .opacity(appeared ? 1 : 0)
        }
        .coordinateSpace(name: "alertRoot")
        .onPreferenceChange(ContinueButtonFrameKey.self) { rect in
            onContinueButtonFrameChange?(rect)
        }
        .animation(.easeInOut(duration: 0.6), value: cardID)
        .ignoresSafeArea()
        .onAppear {
            guard !appeared else { return }
            withAnimation(.spring(response: 0.9, dampingFraction: 0.86).delay(0.05)) { appeared = true }
        }
        .onDisappear {
            if isHoveringContinue {
                isHoveringContinue = false
                NSCursor.arrow.set()
            }
        }
    }

    /// 底下那行提示。回来继续那屏前半句亮一点，后半句照旧暗。
    private var hintLine: some View {
        let lead = FullScreenAlertContent.continueHintLead
        let splitsLead = content.hasContinueButton && content.hint.hasPrefix(lead)
        return HStack(spacing: 0) {
            if splitsLead {
                Text(lead).foregroundStyle(Color.white.opacity(0.8))
                Text(content.hint.dropFirst(lead.count)).foregroundStyle(Color.white.opacity(0.42))
            } else {
                Text(content.hint).foregroundStyle(Color.white.opacity(0.42))
            }
        }
        .font(.system(size: 13))
        .tracking(3)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 20) {
                DoneRing(color: content.accent)
                    .frame(width: 60, height: 60)
                VStack(alignment: .leading, spacing: 6) {
                    Text(content.eyebrow)
                        .font(.system(size: 13))
                        .tracking(5.2)
                        .foregroundStyle(Color.white.opacity(0.64))
                    Text(content.headline)
                        .font(.system(size: 54, weight: .thin))
                        .tracking(5.4)
                        .foregroundStyle(Color.white)
                }
            }

            Text(content.meta)
                .font(.system(size: 17, weight: .light))
                .tracking(0.7)
                .foregroundStyle(Color.white.opacity(0.82))
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.top, 22)

            if let countdown = content.countdown {
                BreakCountdown(countdown: countdown, caption: "\(content.next.title)还剩", color: content.accent)
                    .padding(.top, 30)
            }

            CardDivider()

            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    CardCaption(text: content.nextLabel)
                    Text(content.nextValue)
                        .font(.system(size: 19))
                        .tracking(1)
                        .foregroundStyle(Color.white)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 10) {
                    CardCaption(text: "今天")
                    CycleDots(done: content.cycleDone, total: content.cycleLength)
                        .frame(height: 23)
                    Text(content.cycleCaption)
                        .font(.system(size: 12))
                        .tracking(0.6)
                        .foregroundStyle(Color.white.opacity(0.55))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            CardDivider()

            HStack(spacing: 10) {
                Circle()
                    .fill(content.accent)
                    .frame(width: 6, height: 6)
                Text(content.tip)
                    .font(.system(size: 15))
                    .tracking(0.75)
                    .foregroundStyle(Color.white.opacity(0.74))
            }

            if content.hasContinueButton {
                continueButton
                    .padding(.top, 28)
            }
        }
        .padding(.horizontal, 50)
        .padding(.top, 44)
        .padding(.bottom, 40)
        .frame(width: 580)
        .background(
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .fill(Color.white.opacity(0.11))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(0.38), Color.white.opacity(0.14)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
        )
        .shadow(color: Color.black.opacity(0.38), radius: 60, x: 0, y: 40)
    }

    /// 「回来继续」卡片底部的「继续专注」主按钮；点击命中由 AlertPanel 通过 ContinueButtonFrameKey 判定。
    private var continueButton: some View {
        HStack(spacing: 10) {
            Image(systemName: "play.fill")
                .font(.system(size: 13, weight: .semibold))
            Text("继续专注")
                .font(.system(size: 16, weight: .semibold))
                .tracking(2)
        }
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity)
        .frame(height: 48)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            content.accent.opacity(isHoveringContinue ? 1.0 : 0.94),
                            content.tint.opacity(isHoveringContinue ? 1.0 : 0.94)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(isHoveringContinue ? 0.48 : 0.34), Color.white.opacity(0.08)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: content.tint.opacity(isHoveringContinue ? 0.50 : 0.32),
                radius: isHoveringContinue ? 20 : 14, x: 0, y: 6)
        .scaleEffect(isHoveringContinue ? 1.012 : 1.0)
        .animation(.easeOut(duration: 0.16), value: isHoveringContinue)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: ContinueButtonFrameKey.self, value: proxy.frame(in: .named("alertRoot")))
            }
        )
        .onHover { hovering in
            isHoveringContinue = hovering
            if hovering {
                NSCursor.pointingHand.set()
            } else {
                NSCursor.arrow.set()
            }
        }
    }
}

/// 打勾的圆环：这一段完成了。
private struct DoneRing: View {
    let color: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.18), lineWidth: 3)
                .padding(4)
            Circle()
                .stroke(color, lineWidth: 3)
                .padding(4)
            Path { path in
                path.move(to: CGPoint(x: 20, y: 31))
                path.addLine(to: CGPoint(x: 27, y: 38))
                path.addLine(to: CGPoint(x: 40, y: 23))
            }
            .stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
    }
}

/// 休息倒计时：跟菜单栏同一个结束时刻，每秒跳一下，底下一条细线跟着缩短。
private struct BreakCountdown: View {
    let countdown: FullScreenAlertContent.Countdown
    let caption: String
    let color: Color

    var body: some View {
        // 刷新点对齐到「结束时刻往前整秒 + 0.05 秒」，数字跟菜单栏在同一刻跳
        let lead = max(0, countdown.endsAt.timeIntervalSinceNow)
        let start = countdown.endsAt.addingTimeInterval(-ceil(lead) - 1 + 0.05)
        return TimelineView(.periodic(from: start, by: 1)) { context in
            let left = max(0, countdown.endsAt.timeIntervalSince(context.date))
            VStack(alignment: .leading, spacing: 0) {
                CardCaption(text: caption)
                Text(PomodoroModel.formatClock(Int(left.rounded(.up))))
                    .font(.system(size: 96, weight: .ultraLight))
                    .monospacedDigit()
                    .tracking(2)
                    .foregroundStyle(Color.white)
                    .padding(.top, 2)
                ProgressLine(fraction: countdown.total > 0 ? min(1, left / countdown.total) : 0, color: color)
                    .padding(.top, 6)
            }
        }
    }
}

/// 还剩多少：整条是这段休息的全长，亮的那截随时间缩短。
private struct ProgressLine: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.14))
                Capsule().fill(color)
                    .frame(width: max(3, proxy.size.width * fraction))
            }
        }
        .frame(height: 3)
        .animation(.linear(duration: 1), value: fraction)
    }
}

/// 一轮里做了几个：实心是做完的。
private struct CycleDots: View {
    let done: Int
    let total: Int

    var body: some View {
        HStack(spacing: 10) {
            ForEach(0..<max(total, 1), id: \.self) { index in
                Circle()
                    .fill(index < done ? Color.white : Color.clear)
                    .overlay(
                        Circle().strokeBorder(Color.white.opacity(index < done ? 1 : 0.55), lineWidth: 1.5)
                    )
                    .frame(width: 9, height: 9)
            }
        }
    }
}

private struct CardCaption: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .tracking(3.6)
            .foregroundStyle(Color.white.opacity(0.55))
    }
}

private struct CardDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.16))
            .frame(height: 1)
            .padding(.vertical, 26)
    }
}

/// 截图自检用：代替系统毛玻璃（截图截不到窗口背后的东西），画一个虚化过的「桌面」垫底。
struct FullScreenAlertSnapshotBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.14, green: 0.19, blue: 0.35),
                                    Color(red: 0.42, green: 0.31, blue: 0.53),
                                    Color(red: 0.78, green: 0.48, blue: 0.48)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RoundedRectangle(cornerRadius: 14).fill(Color(white: 0.96))
                .frame(width: 780, height: 580).offset(x: -170, y: -40)
            RoundedRectangle(cornerRadius: 14).fill(Color(white: 0.13))
                .frame(width: 620, height: 470).offset(x: 330, y: 80)
        }
        .blur(radius: 34)
        .overlay(Color.black.opacity(0.22))
    }
}
