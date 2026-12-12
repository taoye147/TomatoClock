import AppKit
import SwiftUI

/// 自检：`TOMATO_DATA_DIR=<临时目录> TOMATO_TIME_SCALE=300 TomatoClock --selftest`
/// 用加速时间把计时流程完整走一遍（全程静音、单独一份设置），逐项打印结果后退出。
@MainActor
enum SelfTest {
    private static var failures = 0

    static func run(app: AppDelegate) {
        AlarmService.isMuted = true
        let settings = app.settings
        settings.focusMinutes = 25
        settings.shortBreakMinutes = 5
        settings.longBreakMinutes = 15
        settings.longBreakInterval = 4
        settings.autoStartBreaks = false
        settings.autoStartFocus = false
        settings.alarmSoundEnabled = false
        settings.fullScreenAlert = false  // 开着它专注到点会直接开始休息；前面先测响铃那套，后面单独测它
        FullScreenAlertController.isHeadless = true  // 只记下弹了什么，不真的盖住屏幕

        let model = app.model
        let tasks = app.taskStore
        let stats = app.statsStore
        model.observeSystemEvents()
        app.configureFullScreenAlert()

        let baseCount = stats.pomodoros.count
        say("数据目录 \(Storage.directory.path)")
        say("时间倍速 \(AppSettings.timeScale)：专注一段 \(settings.seconds(for: .focus)) 秒；已有番茄记录 \(baseCount) 条")

        // 任务清单
        tasks.add("任务 A")
        tasks.add("   ")
        tasks.add("任务 B")
        guard let taskA = tasks.activeTasks.first(where: { $0.title == "任务 A" }),
              let taskB = tasks.activeTasks.first(where: { $0.title == "任务 B" }) else {
            check("添加任务", false)
            finish()
            return
        }
        check("空白任务不会被加进去", !tasks.tasks.contains { $0.title.trimmingCharacters(in: .whitespaces).isEmpty })
        check("第一个任务自动成为当前任务", tasks.currentTaskID == taskA.id)

        // 计时按结束时刻走
        model.start()
        check("开始后进入专注计时", model.state == .running && model.kind == .focus)
        let total = model.totalSeconds
        wait(2.2)
        check("倒计时按真实时间减少", (total - 3)...(total - 2) ~= model.remainingSeconds, "剩 \(model.remainingSeconds) 秒")
        model.pause()
        let pausedAt = model.remainingSeconds
        wait(1.5)
        check("暂停时不走", model.state == .paused && model.remainingSeconds == pausedAt)

        // 合盖睡眠：暂停，醒来接着走
        model.resume()
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        wait(0.1)
        check("电脑睡眠时自动暂停", model.state == .paused)
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
        wait(0.1)
        check("醒来后自动接着走", model.state == .running)

        // 到点
        let rang = waitUntil(timeout: Double(total) + 3) { model.state == .ringing }
        check("到点进入提醒状态", rang && model.alarmService.isRinging)
        check("专注结束后下一段是短休息", model.kind == .shortBreak && model.lastFinishedKind == .focus)
        check("统计里多了一个番茄", stats.pomodoros.count == baseCount + 1)
        check("番茄记到了当前任务", stats.pomodoros.last?.taskTitle == "任务 A"
              && tasks.task(id: taskA.id)?.completedPomodoros == 1)

        // 旧通知不能动正在跑的计时（原版的 bug）
        model.handleAlarmResponse(.stop, finishedRaw: SessionKind.shortBreak.rawValue)
        check("上一轮的旧通知被忽略", model.state == .ringing)
        model.handleAlarmResponse(.startBreak, finishedRaw: SessionKind.focus.rawValue)
        check("点「开始休息」进入休息、铃声停", model.state == .running && model.kind == .shortBreak
              && !model.alarmService.isRinging)
        model.handleAlarmResponse(.stop, finishedRaw: SessionKind.focus.rawValue)
        model.handleAlarmResponse(.defaultTap, finishedRaw: SessionKind.focus.rawValue)
        check("休息中关掉 / 点旧通知不会把计时清零", model.state == .running && model.kind == .shortBreak)

        let breakRang = waitUntil(timeout: Double(model.totalSeconds) + 3) { model.state == .ringing }
        check("休息到点提醒，下一段是专注", breakRang && model.kind == .focus && model.lastFinishedKind == .shortBreak)
        model.handleAlarmResponse(.defaultTap, finishedRaw: SessionKind.shortBreak.rawValue)
        check("休息结束后点通知只停止提醒", model.state == .idle && model.kind == .focus && !model.alarmService.isRinging)

        // 第 4 个番茄后长休息
        for _ in 0..<3 {
            if model.kind != .focus { model.skip() }
            model.start()
            model.debugAdvance(by: 10_000)
            if model.state == .ringing, model.kind == .shortBreak {
                model.silenceAlarm()
                model.skip()
            }
        }
        check("连续 4 个番茄后是长休息", model.kind == .longBreak && model.state == .ringing, "现在是 \(model.kind)")
        model.skip()
        check("跳过长休息后重新计数", model.completedInCycle == 0 && model.kind == .focus && model.state == .idle)

        // 长休息按天算：昨天做了 3 个，今天再做 1 个是短休息
        for _ in 0..<3 {
            model.start()
            model.debugAdvance(by: 10_000)
            model.silenceAlarm()
            model.skip()
        }
        model.debugMoveCycleToYesterday()
        model.start()
        model.debugAdvance(by: 10_000)
        check("昨天做了 3 个、今天再做 1 个：是短休息，不是长休息",
              model.kind == .shortBreak && model.completedInCycle == 1,
              "现在是 \(model.kind)，攒了 \(model.completedInCycle) 个")

        // 过了零点：昨天剩下、没开始的休息换回专注，从头数
        model.silenceAlarm()
        model.debugMoveCycleToYesterday()
        NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil)
        wait(0.1)
        check("过了零点，昨天剩下的休息换回专注、从头数",
              model.kind == .focus && model.state == .idle && model.completedInCycle == 0, "现在是 \(model.kind)")

        // 电脑隔夜醒来也一样
        model.start()
        model.debugAdvance(by: 10_000)
        model.silenceAlarm()
        model.debugMoveCycleToYesterday()
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
        wait(0.1)
        check("隔夜醒来，同样换回专注、从头数",
              model.kind == .focus && model.state == .idle && model.completedInCycle == 0, "现在是 \(model.kind)")

        // 任务旁边的 ▶
        model.startFocus(on: taskB.id)
        check("点任务 ▶ 直接开始专注它", model.state == .running && tasks.currentTaskID == taskB.id)
        let before = model.remainingSeconds
        model.startFocus(on: taskA.id)
        check("专注中换任务不打断计时", model.state == .running && tasks.currentTaskID == taskA.id
              && abs(model.remainingSeconds - before) <= 1)
        model.reset()
        check("重置回到这一段的开头", model.state == .idle && model.remainingSeconds == model.totalSeconds)

        // 清单底下的「几点做完」：5 个番茄中间是 3 次短休息、1 次长休息
        let expectedSeconds = 5 * settings.seconds(for: .focus) + 3 * settings.seconds(for: .shortBreak)
            + settings.seconds(for: .longBreak)
        let estimate = model.estimatedFinish(afterPomodoros: 5, now: Date(timeIntervalSince1970: 0))
        check("预计几点做完：番茄和中间的休息都算上", estimate.map {
            Int(($0.timeIntervalSince1970 / AppSettings.timeScale).rounded())
        } == expectedSeconds, "算出 \(String(describing: estimate))")

        // 自动开始休息
        settings.autoStartBreaks = true
        model.start()
        model.debugAdvance(by: 10_000)
        check("开了自动休息：专注结束直接开始休息、不持续响铃", model.state == .running && model.kind.isBreak
              && !model.alarmService.isRinging)
        model.reset()
        settings.autoStartBreaks = false
        if model.kind != .focus { model.skip() }

        // 到点全屏提醒：开着它，专注到点直接开始休息，卡片中间是休息倒计时
        settings.fullScreenAlert = true
        let alert = app.fullScreenAlert
        let afterGrace = { Date().addingTimeInterval(FullScreenAlertController.inputGrace + 0.1) }
        model.start()
        model.debugAdvance(by: 10_000)
        check("开了全屏提醒：专注到点直接开始休息，不持续响铃",
              model.state == .running && model.kind.isBreak && !model.alarmService.isRinging)
        check("卡片写着今天第几个，中间的倒计时跟菜单栏同一个结束时刻",
              alert.content?.meta.contains("今天第 \(stats.todayPomodoroCount()) 个番茄") == true
              && alert.content?.countdown?.endsAt == model.endDate && model.endDate != nil,
              "弹的是 \(String(describing: alert.content))")
        check("刚弹出 1 秒内的点击和按键不算", !alert.userInput(.dismiss) && !alert.userInput(.continueButton) && alert.isShowing)
        alert.userInput(.dismiss, at: afterGrace())
        check("休息倒计时那屏点一下：回到桌面，休息照常走，不会开始专注",
              !alert.isShowing && model.state == .running && model.kind.isBreak)
        model.debugAdvance(by: 10_000)
        check("休息到点又弹出，写着回来继续", alert.content?.headline == "回来继续"
              && alert.content?.countdown == nil && model.state == .ringing)
        check("回来继续那屏带继续专注按钮，底下提示对应", alert.content?.hasContinueButton == true
              && alert.content?.hint.hasPrefix(FullScreenAlertContent.continueHintLead) == true,
              "写的是 \(alert.content?.hint ?? "")")
        alert.userInput(.dismiss, at: afterGrace())
        check("回来继续那屏点空白处或按键：停下来，不开始下一个番茄", !alert.isShowing && model.state == .idle
              && model.kind == .focus && !model.alarmService.isRinging)

        // 倒计时那屏一直没人点：休息走完直接换成「回来继续」，不先收起；点「继续专注」按钮才开始下一个番茄
        model.start()
        model.debugAdvance(by: 10_000)
        model.debugAdvance(by: 10_000)
        wait(0.1)
        check("倒计时那屏没人点：休息走完直接换成回来继续", alert.isShowing
              && alert.content?.headline == "回来继续" && model.state == .ringing)
        check("刚换成回来继续那一下点按钮不算，不会误开始",
              !alert.userInput(.continueButton) && alert.isShowing && model.state == .ringing)
        alert.userInput(.continueButton, at: afterGrace())
        check("回来继续那屏点「继续专注」按钮：直接开始下一个番茄，铃停，提醒收起", !alert.isShowing
              && model.state == .running && model.kind == .focus && !model.alarmService.isRinging)
        model.reset()

        // 在通知里点了开始专注，盖着的那屏自己收起
        model.start()
        model.debugAdvance(by: 10_000)
        model.debugAdvance(by: 10_000)
        wait(0.1)
        model.handleAlarmResponse(.continueWork, finishedRaw: SessionKind.shortBreak.rawValue)
        wait(0.1)
        check("在通知里点了开始专注，全屏提醒自己收起", !alert.isShowing && model.state == .running
              && model.kind == .focus)
        model.reset()

        // 休息中合盖（计时暂停），盖着的那屏自己收起
        model.start()
        model.debugAdvance(by: 10_000)
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        wait(0.1)
        check("休息中合盖暂停，全屏提醒自己收起", !alert.isShowing && model.state == .paused)
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
        wait(0.1)
        model.reset()
        if model.kind != .focus { model.skip() }

        alert.show(model.previewFullScreenContent(), closingWhenStateLeaves: nil)
        let previewHasCountdown = alert.content?.countdown != nil
        alert.userInput(.dismiss, at: afterGrace())
        check("预览也有倒计时，点掉不动计时", previewHasCountdown && !alert.isShowing
              && model.state == .idle && model.kind == .focus)
        settings.fullScreenAlert = false
        model.start()
        model.debugAdvance(by: 10_000)
        check("关了全屏提醒：不弹，照旧响铃等你点开始休息", !alert.isShowing && model.state == .ringing)
        model.reset()
        if model.kind != .focus { model.skip() }

        // 盖屏面板命中分流：点按钮区域算继续，点空白处、右键、键盘和单按 ⌘ 算停下，松开都不算
        let panel = AlertPanel(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
                               styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        let testContent = FullScreenAlertContent(
            finished: .shortBreak, next: .focus, nextMinutes: 25, taskTitle: "整理产品需求文档",
            todayCount: 2, cycleDone: 2, cycleLength: 4, nextAlreadyStarted: false, tip: "先想好第一步做什么"
        )
        let testHost = NSHostingView(rootView: FullScreenAlertView(
            content: testContent, animatesIn: false,
            onContinueButtonFrameChange: { [weak panel] rect in panel?.continueButtonFrame = rect }
        ))
        testHost.frame = NSRect(x: 0, y: 0, width: 1200, height: 800)
        panel.contentView = testHost
        panel.host = testHost
        testHost.layoutSubtreeIfNeeded()
        wait(0.1)
        let btnRect = panel.continueButtonFrame ?? .zero
        check("回来继续卡片真实布局后有有效的「继续专注」按钮区域",
              btnRect.width >= 300 && btnRect.height >= 40 && btnRect.minX > 0 && btnRect.minY > 0,
              "拿到 \(btnRect)")

        var inputs: [AlertInput] = []
        panel.onInput = { inputs.append($0) }
        // 把 SwiftUI 左上原点按钮中心换算回窗口左下原点坐标来模拟真实点击
        let btnCenterInWindow = NSPoint(x: btnRect.midX, y: 800 - btnRect.midY)
        let blankPointInWindow = NSPoint(x: 40, y: 40)
        let mouse = { (type: NSEvent.EventType, loc: NSPoint) in
            NSEvent.mouseEvent(with: type, location: loc, modifierFlags: [], timestamp: 0, windowNumber: 0,
                               context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
        }
        let key = { (type: NSEvent.EventType, flags: NSEvent.ModifierFlags) in
            NSEvent.keyEvent(with: type, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                             context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: false,
                             keyCode: 0)
        }
        let events = [
            mouse(.leftMouseDown, btnCenterInWindow),
            mouse(.leftMouseUp, btnCenterInWindow),
            mouse(.leftMouseDown, blankPointInWindow),
            mouse(.leftMouseUp, blankPointInWindow),
            mouse(.rightMouseDown, btnCenterInWindow),
            mouse(.rightMouseUp, btnCenterInWindow),
            key(.keyDown, []),
            key(.keyUp, []),
            key(.flagsChanged, .command),
            key(.flagsChanged, [])
        ]
        events.compactMap { $0 }.forEach { panel.sendEvent($0) }
        check("盖屏面板命中分流：左键点按钮继续，点空白/右键/按键停下，松开不算",
              events.allSatisfy { $0 != nil } && inputs == [.continueButton, .dismiss, .dismiss, .dismiss, .dismiss],
              "收到 \(inputs)")

        // 改时长
        settings.focusMinutes = 50
        wait(0.1)
        check("空闲时改专注时长立即生效", model.totalSeconds == settings.seconds(for: .focus))
        settings.focusMinutes = 25
        wait(0.1)

        // 勾掉 / 清除 / 存盘读回
        tasks.setCurrent(taskA.id)
        model.start()
        let remainingBeforeDone = model.remainingSeconds
        let creditedBeforeDone = tasks.task(id: taskA.id)?.completedPomodoros
        tasks.toggleDone(taskA.id)
        check("勾掉当前任务后它不再是当前任务", tasks.currentTaskID == nil)
        check("完成任务后立即移出未完成清单、保留番茄数",
              !tasks.activeTasks.contains { $0.id == taskA.id }
              && tasks.doneTasks.contains { $0.id == taskA.id && $0.completedAt != nil }
              && tasks.task(id: taskA.id)?.completedPomodoros == creditedBeforeDone)
        check("完成任务不打断正在运行的番茄钟",
              model.state == .running && abs(model.remainingSeconds - remainingBeforeDone) <= 1)
        let reloaded = TaskStore()
        check("重启读取后任务仍是已完成，不回到未完成清单",
              reloaded.task(id: taskA.id)?.isDone == true
              && !reloaded.activeTasks.contains { $0.id == taskA.id } && reloaded.currentTaskID == nil)
        tasks.toggleDone(taskA.id)
        check("误点完成后可以恢复任务",
              tasks.activeTasks.contains { $0.id == taskA.id } && tasks.task(id: taskA.id)?.completedAt == nil)
        tasks.toggleDone(taskA.id)
        model.reset()
        tasks.clearDone()
        check("清除已完成只删掉勾过的", tasks.task(id: taskA.id) == nil && tasks.task(id: taskB.id) != nil)
        check("任务清单存盘后能原样读回", TaskStore().tasks.map(\.id) == tasks.tasks.map(\.id))
        check("统计存盘后能读回（旧记录都在）", StatsStore().pomodoros.count == stats.pomodoros.count)

        finish()
    }

    private static func finish() {
        say(failures == 0 ? "全部通过" : "有 \(failures) 项没通过")
        fflush(stdout)
        exit(failures == 0 ? 0 : 1)
    }

    private static func check(_ name: String, _ passed: Bool, _ detail: @autoclosure () -> String = "") {
        if passed {
            say("通过  \(name)")
        } else {
            failures += 1
            say("失败  \(name) \(detail())")
        }
    }

    private static func say(_ text: String) {
        print(text)
        fflush(stdout)
    }

    private static func wait(_ seconds: TimeInterval) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    private static func waitUntil(timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        return condition()
    }
}
