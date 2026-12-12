import SwiftUI

/// 配色：专注是番茄红，短休息是叶子绿，长休息是天蓝。其余跟随系统浅色 / 深色。
enum Theme {
    static let tomato = Color(red: 0.91, green: 0.30, blue: 0.24)
    static let tomatoLight = Color(red: 1.0, green: 0.50, blue: 0.40)
    static let leaf = Color(red: 0.20, green: 0.64, blue: 0.42)
    static let sky = Color(red: 0.27, green: 0.52, blue: 0.90)

    static let subtleFill = Color.primary.opacity(0.05)
    static let hoverFill = Color.primary.opacity(0.09)
    static let hairline = Color.primary.opacity(0.07)

    static func color(for kind: SessionKind) -> Color {
        switch kind {
        case .focus: return tomato
        case .shortBreak: return leaf
        case .longBreak: return sky
        }
    }
}

enum PanelMetrics {
    static let width: CGFloat = 340
}

/// 主按钮：实心胶囊。
struct PrimaryButtonStyle: ButtonStyle {
    var color: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(
                Capsule(style: .continuous)
                    .fill(color.opacity(configuration.isPressed ? 0.80 : 1))
            )
            .shadow(color: color.opacity(0.28), radius: 6, x: 0, y: 3)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// 标题栏里的小图标按钮（悬停有底色）。
struct IconButton: View {
    let symbol: String
    var help: String = ""
    var isActive = false
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isActive ? Theme.tomato : (hovering ? Color.primary : Color.secondary))
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isActive ? Theme.tomato.opacity(0.14) : (hovering ? Theme.hoverFill : Color.clear))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
    }
}

/// 计时区两侧的圆形按钮（重置、跳过）。
struct CircleControlButton: View {
    let symbol: String
    var help: String = ""
    let action: () -> Void

    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(hovering && isEnabled ? Color.primary : Color.secondary)
                .frame(width: 38, height: 38)
                .background(Circle().fill(hovering && isEnabled ? Theme.hoverFill : Theme.subtleFill))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .opacity(isEnabled ? 1 : 0.4)
        .help(help)
    }
}

/// 任务行里悬停才出现的小圆按钮。
struct MiniIconButton: View {
    let symbol: String
    var help: String = ""
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(hovering ? Color.white : Theme.tomato)
                .frame(width: 20, height: 20)
                .background(Circle().fill(hovering ? Theme.tomato : Theme.tomato.opacity(0.14)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
    }
}

/// 进度环：剩余越少，弧越短。
struct ProgressRing: View {
    var progress: Double
    var color: Color
    var lineWidth: CGFloat = 9

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.13), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(progress, 0), 1)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth / 2)
    }
}

/// 面板里二级页（设置、统计）的顶部：左边「‹ 返回」回到计时页，中间是标题。
struct PageHeader: View {
    @EnvironmentObject private var panel: PanelState
    let title: String

    var body: some View {
        HStack {
            Button {
                panel.page = .main
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .semibold))
                    Text("返回")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.tomato)
                .frame(height: 26)
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer()
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            Spacer()
            Color.clear.frame(width: 48, height: 1)
        }
    }
}
