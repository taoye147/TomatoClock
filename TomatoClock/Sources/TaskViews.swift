import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// 面板下半部分：任务清单。
struct TaskSection: View {
    @EnvironmentObject private var tasks: TaskStore
    @AppStorage("showDoneTasks") private var showDone = false
    @State private var draft = ""
    @State private var dragging: UUID?

    private let rowHeight: CGFloat = 32
    private let rowSpacing: CGFloat = 2
    private let maxListHeight: CGFloat = 214

    var body: some View {
        let active = tasks.activeTasks
        let done = tasks.doneTasks

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("任务清单")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                if !active.isEmpty {
                    Text("\(active.count)")
                        .font(.system(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Theme.subtleFill))
                }
                Spacer()
                if !done.isEmpty {
                    Button("清除已完成") {
                        withAnimation(.easeOut(duration: 0.15)) { tasks.clearDone() }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .help("把已完成的任务从清单删掉，统计里的番茄记录不受影响")
                }
            }
            .padding(.horizontal, 6)

            AddTaskField(draft: $draft) {
                if tasks.add(draft) { draft = "" }
            }

            ScrollView {
                VStack(spacing: rowSpacing) {
                    if active.isEmpty {
                        EmptyTasksHint()
                    }
                    ForEach(active) { task in
                        TaskRow(task: task, dragProvider: {
                            dragging = task.id
                            return NSItemProvider(object: task.id.uuidString as NSString)
                        })
                            .onDrop(of: [UTType.text], delegate: TaskDropDelegate(target: task.id, dragging: $dragging, store: tasks))
                    }
                    if !done.isEmpty {
                        DoneHeader(count: done.count, expanded: $showDone)
                        if showDone {
                            ForEach(done) { task in
                                TaskRow(task: task)
                            }
                        }
                    }
                }
            }
            .frame(height: listHeight(active: active.count, done: done.count))

            if tasks.remainingEstimatedPomodoros > 0 {
                FinishEstimateLine(remaining: tasks.remainingEstimatedPomodoros)
            }
        }
    }

    private func listHeight(active: Int, done: Int) -> CGFloat {
        var height: CGFloat = active == 0 ? 52 : CGFloat(active) * (rowHeight + rowSpacing)
        if done > 0 {
            height += 28 + rowSpacing
            if showDone {
                height += CGFloat(done) * (rowHeight + rowSpacing)
            }
        }
        return min(height, maxListHeight)
    }
}

private struct AddTaskField: View {
    @Binding var draft: String
    let onSubmit: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 14))
                .foregroundStyle(Theme.tomato)
            TextField("添加任务，回车保存", text: $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($focused)
                .onSubmit(onSubmit)
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Theme.subtleFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(focused ? Theme.tomato.opacity(0.55) : Theme.hairline, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}

private struct TaskRow: View {
    let task: TaskItem
    var dragProvider: (() -> NSItemProvider)? = nil

    @EnvironmentObject private var tasks: TaskStore
    @EnvironmentObject private var model: PomodoroModel
    @State private var hovering = false
    @State private var editing = false
    @State private var editText = ""
    @FocusState private var editFocused: Bool

    private var isCurrent: Bool {
        !task.isDone && tasks.currentTaskID == task.id
    }

    var body: some View {
        HStack(spacing: 8) {
            Button {
                withAnimation(.easeOut(duration: 0.15)) { tasks.toggleDone(task.id) }
            } label: {
                Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15))
                    .foregroundStyle(task.isDone ? Theme.leaf : (hovering ? Color.primary.opacity(0.65) : Color.secondary.opacity(0.75)))
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(task.isDone ? "标记为未完成" : "标记完成")

            if editing {
                TextField("任务名称", text: $editText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($editFocused)
                    .onSubmit(commitEdit)
                    .onExitCommand { editing = false }
                    .onChange(of: editFocused) { focused in
                        if !focused { commitEdit() }
                    }
            } else if let dragProvider {
                titleArea.onDrag(dragProvider)
            } else {
                titleArea
            }

            if hovering && !task.isDone && !editing {
                MiniIconButton(symbol: "play.fill", help: "现在专注这个任务") {
                    model.startFocus(on: task.id)
                }
            }
            PomodoroBadge(task: task)
        }
        .padding(.leading, 8)
        .padding(.trailing, 10)
        .frame(height: 32)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isCurrent ? Theme.tomato.opacity(0.11) : (hovering ? Theme.subtleFill : Color.clear))
        )
        .overlay(alignment: .leading) {
            if isCurrent {
                Capsule()
                    .fill(Theme.tomato)
                    .frame(width: 3, height: 16)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .contextMenu { menuItems }
    }

    // 选中、双击改名和拖动只作用于名称区域，不能盖住完成和开始按钮。
    private var titleArea: some View {
        HStack(spacing: 0) {
            Text(task.title)
                .font(.system(size: 13))
                .strikethrough(task.isDone, color: .secondary)
                .foregroundStyle(task.isDone ? Color.secondary : Color.primary)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(task.title)
            Spacer(minLength: 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .gesture(
            TapGesture(count: 2).onEnded { beginEdit() }
                .exclusively(before: TapGesture(count: 1).onEnded { toggleCurrent() })
        )
    }

    @ViewBuilder
    private var menuItems: some View {
        if task.isDone {
            Button("标记为未完成") { tasks.toggleDone(task.id) }
        } else {
            Button("现在专注这个任务") { model.startFocus(on: task.id) }
            Button(isCurrent ? "取消当前任务" : "设为当前任务") { toggleCurrent() }
            Menu("预计番茄数") {
                ForEach(1...8, id: \.self) { count in
                    Button(task.estimatedPomodoros == count ? "✓ \(count) 个" : "\(count) 个") {
                        tasks.setEstimate(task.id, to: count)
                    }
                }
                Divider()
                Button("不设") { tasks.setEstimate(task.id, to: 0) }
            }
            Button("重命名") { beginEdit() }
            Button("移到最上面") { tasks.moveToTop(task.id) }
            Divider()
            Button("标记完成") { tasks.toggleDone(task.id) }
        }
        Button("删除", role: .destructive) { tasks.delete(task.id) }
    }

    private func toggleCurrent() {
        guard !task.isDone, !editing else { return }
        tasks.setCurrent(isCurrent ? nil : task.id)
    }

    private func beginEdit() {
        guard !task.isDone else { return }
        editText = task.title
        editing = true
        DispatchQueue.main.async { editFocused = true }
    }

    private func commitEdit() {
        guard editing else { return }
        tasks.rename(task.id, to: editText)
        editing = false
    }
}

/// 任务右侧的番茄数：已完成 / 预计。
private struct PomodoroBadge: View {
    let task: TaskItem

    var body: some View {
        if task.estimatedPomodoros > 0 || task.completedPomodoros > 0 {
            HStack(spacing: 3) {
                TomatoIconView(size: 9)
                Text(task.estimatedPomodoros > 0
                     ? "\(task.completedPomodoros)/\(task.estimatedPomodoros)"
                     : "\(task.completedPomodoros)")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .help(task.estimatedPomodoros > 0
                  ? "已完成 \(task.completedPomodoros) 个 / 预计 \(task.estimatedPomodoros) 个番茄"
                  : "已完成 \(task.completedPomodoros) 个番茄")
        }
    }
}

private struct DoneHeader: View {
    let count: Int
    @Binding var expanded: Bool

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.15)) { expanded.toggle() }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .rotationEffect(.degrees(expanded ? 90 : 0))
                Text("已完成 \(count)")
                Spacer()
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 清单底下一行：按预计番茄数还差几个、照现在的节奏大概几点做完（参考 Pomofocus 的 Finish At）。
private struct FinishEstimateLine: View {
    @EnvironmentObject private var model: PomodoroModel
    let remaining: Int

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    var body: some View {
        // 空闲时界面不会自己刷新，每 30 秒重算一次「几点做完」。
        TimelineView(.periodic(from: .now, by: 30)) { context in
            HStack(spacing: 5) {
                Image(systemName: "flag.checkered")
                    .font(.system(size: 10))
                Text("还要 \(remaining) 个番茄 · \(finishText(now: context.date))")
                    .monospacedDigit()
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .help("按每个任务的预计番茄数减去已完成的算，中间的休息也算进去；没设预计番茄数的任务不算")
        }
    }

    private func finishText(now: Date) -> String {
        guard let finish = model.estimatedFinish(afterPomodoros: remaining, now: now) else { return "" }
        let time = Self.timeFormatter.string(from: finish)
        let calendar = Calendar.current
        if calendar.isDate(finish, inSameDayAs: now) { return "约 \(time) 做完" }
        if calendar.isDateInTomorrow(finish) { return "约明天 \(time) 做完" }
        return "约 \(PomodoroModel.formatDuration(seconds: Int(finish.timeIntervalSince(now)))) 后做完"
    }
}

private struct EmptyTasksHint: View {
    var body: some View {
        VStack(spacing: 4) {
            Text("还没有任务")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            Text("写下这一轮要做的事，回车保存")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 52)
    }
}

private struct TaskDropDelegate: DropDelegate {
    let target: UUID
    @Binding var dragging: UUID?
    let store: TaskStore

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != target else { return }
        withAnimation(.easeInOut(duration: 0.15)) {
            store.move(dragging, onto: target)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}
