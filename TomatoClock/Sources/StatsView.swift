import Charts
import SwiftUI

/// 统计页：跟设置一样在面板里切换，不另开窗口。
/// 只盯统计数据，不跟着倒计时每秒刷新。
struct StatsPage: View {
    @EnvironmentObject private var stats: StatsStore
    @EnvironmentObject private var screen: ScreenActivityTracker

    /// 「今天的番茄花在哪」最多列几项，面板高度有限。
    private let maxShareRows = 5

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "番茄统计")
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 8)
            // 屏幕亮着的时长每分钟重算一次即可。
            TimelineView(.periodic(from: .now, by: 60)) { _ in
                content
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
    }

    private var content: some View {
        let days = stats.lastSevenDays()
        let weekTotal = days.reduce(0) { $0 + $1.total }
        let shares = stats.todayTaskShares()
        let screenSeconds = stats.screenSecondsToday(activeSessionStart: screen.activeSessionStart)

        return VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    StatTile(title: "今天完成", value: "\(stats.todayPomodoroCount())", unit: "个番茄",
                             symbol: "checkmark.circle.fill", tint: Theme.tomato)
                    StatTile(title: "今天专注", value: PomodoroModel.formatDuration(minutes: stats.todayFocusMinutes()),
                             symbol: "timer", tint: Theme.tomato)
                }
                HStack(spacing: 8) {
                    StatTile(title: "近 7 天", value: "\(weekTotal)", unit: "个番茄",
                             symbol: "calendar", tint: Theme.leaf)
                    StatTile(title: "今天屏幕亮着", value: PomodoroModel.formatDuration(seconds: screenSeconds),
                             symbol: "display", tint: Theme.sky)
                }
            }

            StatsCard(title: "近 7 天", subtitle: "14 点以后算下午") {
                WeekChart(days: days)
                    .frame(height: 150)
            }

            StatsCard(title: "今天的番茄花在哪") {
                if shares.isEmpty {
                    Text("今天还没有完成的番茄")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                } else {
                    let maxCount = shares.map(\.count).max() ?? 1
                    VStack(spacing: 10) {
                        ForEach(shares.prefix(maxShareRows)) { share in
                            TaskShareRow(share: share, maxCount: maxCount)
                        }
                        if shares.count > maxShareRows {
                            Text("另外还有 \(shares.count - maxShareRows) 项")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }
}

private struct WeekChart: View {
    let days: [DailyStats]

    var body: some View {
        let maxTotal = max(days.map(\.total).max() ?? 0, 1)
        let step = max(1, Int(ceil(Double(maxTotal) / 4)))

        Chart {
            ForEach(days) { day in
                BarMark(
                    x: .value("日期", Self.label(for: day.date)),
                    y: .value("番茄", day.morningPomodoros)
                )
                .foregroundStyle(by: .value("时段", "上午"))

                BarMark(
                    x: .value("日期", Self.label(for: day.date)),
                    y: .value("番茄", day.afternoonPomodoros)
                )
                .foregroundStyle(by: .value("时段", "下午"))
            }
        }
        .chartForegroundStyleScale(["上午": Theme.tomatoLight, "下午": Theme.tomato])
        .chartLegend(position: .top, alignment: .trailing, spacing: 8)
        .chartYScale(domain: 0...(step * 4))
        .chartYAxis {
            AxisMarks(position: .leading, values: .stride(by: Double(step))) { _ in
                AxisGridLine()
                AxisValueLabel()
            }
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel()
            }
        }
    }

    private static func label(for date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "今天" }
        if calendar.isDateInYesterday(date) { return "昨天" }
        return weekdayFormatter.string(from: date)
    }

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "EEE"
        return formatter
    }()
}

private struct TaskShareRow: View {
    let share: TaskShare
    let maxCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(share.title)
                    .font(.system(size: 12))
                    .foregroundStyle(share.title == StatsStore.unassignedTaskTitle ? Color.secondary : Color.primary)
                    .lineLimit(1)
                Spacer()
                Text("\(share.count) 个 · \(PomodoroModel.formatDuration(minutes: share.minutes))")
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.tomato.opacity(0.12))
                    Capsule()
                        .fill(Theme.tomato)
                        .frame(width: proxy.size.width * CGFloat(share.count) / CGFloat(max(maxCount, 1)))
                }
            }
            .frame(height: 5)
        }
    }
}

private struct StatTile: View {
    let title: String
    let value: String
    var unit = ""
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(Circle().fill(tint.opacity(0.13)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(value)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if !unit.isEmpty {
                        Text(unit)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.subtleFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.hairline, lineWidth: 1)
        )
    }
}

private struct StatsCard<Content: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            content
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.subtleFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.hairline, lineWidth: 1)
        )
    }
}
