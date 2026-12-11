import SwiftUI

struct DailyForecastCard: View {
    let daily: [DailyPoint]
    @State private var isExpanded: Bool = false

    private var visibleDays: [DailyPoint] {
        isExpanded ? daily : Array(daily.prefix(7))
    }

    private var globalMin: Double {
        daily.map(\.tempMin).min() ?? 0
    }

    private var globalMax: Double {
        daily.map(\.tempMax).max() ?? 30
    }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("\(daily.count) 天天气预报", systemImage: "calendar")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.92))
                    Spacer()
                    if daily.count > 7 {
                        Button {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                isExpanded.toggle()
                            }
                        } label: {
                            Text(isExpanded ? "收起" : "查看全部 \(daily.count) 天")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(spacing: 10) {
                    ForEach(visibleDays) { day in
                        let labels = WeatherDateParser.formatWeekdayAndDate(day.date, index: day.id)
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(labels.dayLabel)
                                    .font(.subheadline.weight(day.id == 0 ? .semibold : .regular))
                                Text(labels.dateLabel)
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.62))
                            }
                            .frame(width: 44, alignment: .leading)

                            VStack(spacing: 2) {
                                Image(systemName: day.dayCondition.symbol(isNight: false))
                                    .font(.body)
                                    .symbolRenderingMode(.multicolor)
                                if day.precipProbability >= 15 {
                                    Text("\(day.precipProbability)%")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(.cyan)
                                }
                            }
                            .frame(width: 34)

                            Text("\(Int(day.tempMin.rounded()))°")
                                .font(.subheadline)
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.75))
                                .frame(width: 32, alignment: .trailing)

                            TemperatureRangeBar(
                                minVal: day.tempMin,
                                maxVal: day.tempMax,
                                globalMin: globalMin,
                                globalMax: globalMax
                            )
                            .frame(height: 6)

                            Text("\(Int(day.tempMax.rounded()))°")
                                .font(.subheadline.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .frame(width: 32, alignment: .leading)

                            if let aqi = day.aqi {
                                let info = AQILevel.info(for: aqi)
                                Text(info.label.prefix(2))
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 28)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(info.color.opacity(0.82)))
                            }
                        }
                        .foregroundStyle(.white)

                        if day.id != visibleDays.last?.id {
                            Divider()
                                .overlay(Color.white.opacity(0.10))
                        }
                    }
                }
            }
        }
    }
}

private struct TemperatureRangeBar: View {
    let minVal: Double
    let maxVal: Double
    let globalMin: Double
    let globalMax: Double

    var body: some View {
        GeometryReader { geo in
            let span = max(globalMax - globalMin, 1.0)
            let startFrac = max(0, min(1, (minVal - globalMin) / span))
            let endFrac = max(startFrac + 0.08, min(1, (maxVal - globalMin) / span))
            let width = geo.size.width

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.18))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [.cyan, .yellow, .orange],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(8, (endFrac - startFrac) * width))
                    .offset(x: startFrac * width)
            }
        }
    }
}
