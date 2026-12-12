import SwiftUI

/// 小番茄图标：面板标题、任务番茄数、菜单栏图标都用它。
struct TomatoIconView: View {
    var size: CGFloat = 18

    var body: some View {
        ZStack(alignment: .top) {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Theme.tomatoLight, Theme.tomato],
                        center: UnitPoint(x: 0.32, y: 0.30),
                        startRadius: 0,
                        endRadius: size * 0.78
                    )
                )
                .overlay(
                    Ellipse()
                        .fill(Color.white.opacity(0.38))
                        .frame(width: size * 0.26, height: size * 0.15)
                        .rotationEffect(.degrees(-32))
                        .offset(x: -size * 0.19, y: -size * 0.17)
                )
                .frame(width: size, height: size)
                .offset(y: size * 0.15)

            HStack(spacing: -size * 0.10) {
                Capsule()
                    .fill(Theme.leaf)
                    .frame(width: size * 0.17, height: size * 0.34)
                    .rotationEffect(.degrees(-50), anchor: .bottom)
                Capsule()
                    .fill(Theme.leaf)
                    .frame(width: size * 0.17, height: size * 0.40)
                Capsule()
                    .fill(Theme.leaf)
                    .frame(width: size * 0.17, height: size * 0.34)
                    .rotationEffect(.degrees(50), anchor: .bottom)
            }
            .offset(y: -size * 0.02)
        }
        .frame(width: size, height: size * 1.16)
        .accessibilityHidden(true)
    }
}
