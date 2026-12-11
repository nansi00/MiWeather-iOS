import SwiftUI
import Charts

/// 未来 2 小时 120 分钟降水预测卡片（带清晰来源标签）
struct MinutelyRainCard: View {
    let board: WeatherDashboard
    let onTapRadar: () -> Void
    let onTapSource: () -> Void

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Label("未来 2 小时降水", systemImage: "cloud.rain.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.92))
                    Spacer()
                    SourceBadgePill(badge: board.attribution.minutely, onTap: onTapSource)
                    Button(action: onTapRadar) {
                        HStack(spacing: 2) {
                            Text("雷达")
                                .font(.caption2.weight(.semibold))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .foregroundStyle(.cyan)
                    }
                    .buttonStyle(.plain)
                }

                Text(board.minutelyDescription ?? (board.hasRainInNext2Hours ? "未来两小时预计有降水，出门请携带雨具" : "未来两小时无明显降水"))
                    .font(.callout)
                    .foregroundStyle(.white)

                if let dist = board.minutelyDistanceKm, dist > 0, !board.hasRainInNext2Hours {
                    HStack(spacing: 6) {
                        Image(systemName: "location.north.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.cyan)
                        Text("最近降水带距离约 \(Int(dist.rounded())) 公里")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }

                if !board.minutelyPoints.isEmpty {
                    let peak = max(board.minutelyPoints.map(\.intensity).max() ?? 0, 0.35)
                    Chart(board.minutelyPoints) { point in
                        AreaMark(
                            x: .value("分钟", point.id),
                            y: .value("强度", point.intensity)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color.cyan.opacity(0.65), Color.blue.opacity(0.08)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        LineMark(
                            x: .value("分钟", point.id),
                            y: .value("强度", point.intensity)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(Color.cyan)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                    }
                    .chartYScale(domain: 0...(peak * 1.2))
                    .chartXScale(domain: 0...119)
                    .chartYAxis {
                        AxisMarks(values: [0.08, 0.25, 0.35]) { val in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                                .foregroundStyle(.white.opacity(0.2))
                            AxisValueLabel {
                                if let d = val.as(Double.self) {
                                    Text(rainLevelText(d))
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.65))
                                }
                            }
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: [0, 30, 60, 90, 119]) { val in
                            AxisValueLabel {
                                if let m = val.as(Int.self) {
                                    Text(m == 0 ? "现在" : (m == 119 ? "2小时" : "\(m)分"))
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.7))
                                }
                            }
                        }
                    }
                    .frame(height: 112)
                }
            }
        }
    }

    private func rainLevelText(_ intensity: Double) -> String {
        if intensity < 0.15 { return "小雨" }
        if intensity < 0.30 { return "中雨" }
        return "大雨"
    }
}
