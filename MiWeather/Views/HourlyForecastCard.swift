import SwiftUI

private enum HourlyTimelineSlot: Identifiable {
    case hour(HourlyPoint)
    case sunEvent(id: String, date: Date, isSunrise: Bool, interpolatedTemp: Double)

    var id: String {
        switch self {
        case .hour(let p): return "h_\(p.id)"
        case .sunEvent(let id, _, _, _): return id
        }
    }

    var date: Date {
        switch self {
        case .hour(let p): return p.date
        case .sunEvent(_, let d, _, _): return d
        }
    }

    var temperature: Double {
        switch self {
        case .hour(let p): return p.temperature
        case .sunEvent(_, _, _, let t): return t
        }
    }
}

/// 仿小米天气 24 小时预报：平滑温度折线曲线 + 嵌入日出/日落时间节点
struct HourlyForecastCard: View {
    let hourly: [HourlyPoint]
    let sunrise: Date?
    let sunset: Date?
    let sourceBadge: SourceBadgeInfo
    let onTapSource: () -> Void

    private let colWidth: CGFloat = 58
    private let curveHeight: CGFloat = 62

    private var slots: [HourlyTimelineSlot] {
        var list: [HourlyTimelineSlot] = hourly.map { .hour($0) }
        guard let firstDate = hourly.first?.date, let lastDate = hourly.last?.date else {
            return list
        }

        let cal = Calendar.current
        var sunCandidates: [(date: Date, isSunrise: Bool)] = []
        if let sr = sunrise {
            sunCandidates.append((sr, true))
            if let nextSr = cal.date(byAdding: .day, value: 1, to: sr) {
                sunCandidates.append((nextSr, true))
            }
        }
        if let ss = sunset {
            sunCandidates.append((ss, false))
            if let nextSs = cal.date(byAdding: .day, value: 1, to: ss) {
                sunCandidates.append((nextSs, false))
            }
        }

        for cand in sunCandidates {
            guard cand.date > firstDate && cand.date < lastDate else { continue }
            let interpTemp = interpolateTemperature(at: cand.date)
            let labelId = "\(cand.isSunrise ? "sr" : "ss")_\(Int(cand.date.timeIntervalSince1970))"
            list.append(.sunEvent(id: labelId, date: cand.date, isSunrise: cand.isSunrise, interpolatedTemp: interpTemp))
        }

        return list.sorted { $0.date < $1.date }
    }

    private func interpolateTemperature(at target: Date) -> Double {
        var prev = hourly.first
        for item in hourly {
            if item.date >= target {
                if let p = prev, item.date > p.date {
                    let frac = target.timeIntervalSince(p.date) / item.date.timeIntervalSince(p.date)
                    return p.temperature + (item.temperature - p.temperature) * max(0, min(1, frac))
                }
                return item.temperature
            }
            prev = item
        }
        return hourly.last?.temperature ?? 0
    }

    var body: some View {
        let timeline = slots
        let temps = timeline.map(\.temperature)
        let minTemp = temps.min() ?? 0
        let maxTemp = temps.max() ?? 10
        let tempSpan = max(maxTemp - minTemp, 2.0)

        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("24 小时温度趋势", systemImage: "clock")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.92))
                    Spacer()
                    SourceBadgePill(badge: sourceBadge, onTap: onTapSource)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 8) {
                        // 1. 温度标签 + 平滑曲线折线
                        ZStack(alignment: .topLeading) {
                            let totalWidth = CGFloat(timeline.count) * colWidth

                            Canvas { context, size in
                                guard timeline.count >= 2 else { return }
                                let points: [CGPoint] = timeline.enumerated().map { idx, slot in
                                    let x = (CGFloat(idx) + 0.5) * colWidth
                                    let norm = CGFloat((slot.temperature - minTemp) / tempSpan)
                                    let y = size.height - 10 - norm * (size.height - 32)
                                    return CGPoint(x: x, y: y)
                                }

                                // 平滑三次贝塞尔路径
                                var linePath = Path()
                                linePath.move(to: points[0])
                                for i in 1..<points.count {
                                    let p0 = points[i - 1]
                                    let p1 = points[i]
                                    let midX = (p0.x + p1.x) / 2.0
                                    linePath.addCurve(
                                        to: p1,
                                        control1: CGPoint(x: midX, y: p0.y),
                                        control2: CGPoint(x: midX, y: p1.y)
                                    )
                                }

                                // 曲线下方柔和填充
                                var fillPath = linePath
                                if let last = points.last, let first = points.first {
                                    fillPath.addLine(to: CGPoint(x: last.x, y: size.height))
                                    fillPath.addLine(to: CGPoint(x: first.x, y: size.height))
                                    fillPath.closeSubpath()
                                    context.fill(
                                        fillPath,
                                        with: .linearGradient(
                                            Gradient(colors: [Color.yellow.opacity(0.22), Color.cyan.opacity(0.03)]),
                                            startPoint: CGPoint(x: 0, y: 0),
                                            endPoint: CGPoint(x: 0, y: size.height)
                                        )
                                    )
                                }

                                context.stroke(
                                    linePath,
                                    with: .linearGradient(
                                        Gradient(colors: [.cyan, .yellow, .orange]),
                                        startPoint: CGPoint(x: 0, y: size.height),
                                        endPoint: CGPoint(x: 0, y: 0)
                                    ),
                                    style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
                                )

                                // 节点圆点
                                for (idx, pt) in points.enumerated() {
                                    let isSun: Bool
                                    if case .sunEvent = timeline[idx] { isSun = true } else { isSun = false }
                                    let r: CGFloat = isSun ? 4.0 : 3.2
                                    let dotColor: Color = isSun ? .yellow : .white
                                    context.fill(
                                        Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)),
                                        with: .color(dotColor)
                                    )
                                }
                            }
                            .frame(width: totalWidth, height: curveHeight)

                            // 每列温度数字紧贴节点上方
                            ForEach(Array(timeline.enumerated()), id: \.element.id) { idx, slot in
                                let norm = CGFloat((slot.temperature - minTemp) / tempSpan)
                                let nodeY = curveHeight - 10 - norm * (curveHeight - 32)
                                let labelText: String = {
                                    if case .sunEvent(_, _, let isSunrise, _) = slot {
                                        return isSunrise ? "日出" : "日落"
                                    }
                                    return "\(Int(slot.temperature.rounded()))°"
                                }()

                                Text(labelText)
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(isSunSlot(slot) ? Color.yellow : Color.white)
                                    .frame(width: colWidth)
                                    .position(x: (CGFloat(idx) + 0.5) * colWidth, y: max(9, nodeY - 13))
                            }
                        }
                        .frame(height: curveHeight)

                        // 2. 图标 / 降水概率 / 风级 / AQI / 时间
                        HStack(spacing: 0) {
                            ForEach(timeline) { slot in
                                slotFooterColumn(slot)
                                    .frame(width: colWidth)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func isSunSlot(_ slot: HourlyTimelineSlot) -> Bool {
        if case .sunEvent = slot { return true }
        return false
    }

    @ViewBuilder
    private func slotFooterColumn(_ slot: HourlyTimelineSlot) -> some View {
        switch slot {
        case .hour(let point):
            VStack(spacing: 6) {
                VStack(spacing: 2) {
                    Image(systemName: point.condition.symbol(isNight: point.isNight))
                        .font(.body)
                        .symbolRenderingMode(.multicolor)
                    if let prob = point.precipProbability, prob >= 15 {
                        Text("\(prob)%")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.cyan)
                    }
                }
                .frame(height: 30)

                if let speed = point.windSpeed {
                    Text(WindFormatter.scaleText(kmh: speed))
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.68))
                } else {
                    Text(" ")
                        .font(.system(size: 10))
                }

                if let aqi = point.aqi {
                    let level = AQILevel.info(for: aqi)
                    Text("\(aqi)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(level.color.opacity(0.85)))
                } else {
                    Text(" ")
                        .font(.system(size: 10))
                }

                Text(point.id == 0 ? "现在" : WeatherDateParser.formatHour(point.date))
                    .font(.caption2.weight(point.id == 0 ? .semibold : .regular))
                    .foregroundStyle(.white.opacity(point.id == 0 ? 1.0 : 0.76))
            }

        case .sunEvent(_, let date, let isSunrise, _):
            VStack(spacing: 6) {
                Image(systemName: isSunrise ? "sunrise.fill" : "sunset.fill")
                    .font(.body)
                    .symbolRenderingMode(.multicolor)
                    .frame(height: 30)

                Text(isSunrise ? "天亮" : "天黑")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.yellow.opacity(0.88))

                Text(" ")
                    .font(.system(size: 10))

                Text(WeatherDateParser.formatHour(date))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.yellow)
            }
        }
    }
}
