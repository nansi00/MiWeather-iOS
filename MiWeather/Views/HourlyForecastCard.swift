import SwiftUI

struct HourlyForecastCard: View {
    let hourly: [HourlyPoint]

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Label("24 小时预报", systemImage: "clock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.92))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 18) {
                        ForEach(hourly) { point in
                            VStack(spacing: 10) {
                                Text(point.id == 0 ? "现在" : WeatherDateParser.formatHour(point.date))
                                    .font(.caption.weight(point.id == 0 ? .semibold : .regular))
                                    .foregroundStyle(.white.opacity(point.id == 0 ? 1.0 : 0.78))

                                Image(systemName: point.condition.symbol(isNight: point.isNight))
                                    .font(.title3)
                                    .symbolRenderingMode(.multicolor)
                                    .frame(height: 24)

                                Text("\(Int(point.temperature.rounded()))°")
                                    .font(.callout.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)

                                if let speed = point.windSpeed {
                                    Text(WindFormatter.scaleText(kmh: speed))
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.68))
                                }

                                if let aqi = point.aqi {
                                    let level = AQILevel.info(for: aqi)
                                    Text("\(aqi)")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(level.color.opacity(0.85)))
                                }
                            }
                            .frame(minWidth: 46)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }
}
