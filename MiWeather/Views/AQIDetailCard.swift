import SwiftUI

struct AQIDetailCard: View {
    let board: WeatherDashboard
    let onTapSource: () -> Void

    var body: some View {
        if let aqi = board.aqi {
            let level = AQILevel.info(for: aqi)
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label("空气质量", systemImage: "aqi.medium")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.92))
                        Spacer()
                        SourceBadgePill(badge: board.attribution.aqi, onTap: onTapSource)
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(aqi)")
                            .font(.system(size: 36, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                        Text(level.label)
                            .font(.headline)
                            .foregroundStyle(level.color)
                        if let us = board.aqiUS {
                            Spacer()
                            Text("美标 AQI \(us)")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.72))
                        }
                    }

                    // 国标 AQI 彩色标尺
                    GeometryReader { geo in
                        let progress = min(max(Double(aqi) / 300.0, 0), 1)
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [.green, .yellow, .orange, .red, .purple],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(height: 6)

                            Circle()
                                .fill(.white)
                                .frame(width: 12, height: 12)
                                .shadow(radius: 2)
                                .offset(x: max(0, min(geo.size.width - 12, progress * geo.size.width - 6)))
                        }
                    }
                    .frame(height: 12)

                    if let suggest = board.aqiSuggest, !suggest.isEmpty {
                        Text(suggest)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.82))
                    }

                    // 6 项分项污染物
                    let items: [(String, Double?, String)] = [
                        ("PM2.5", board.pm25, "μg/m³"),
                        ("PM10", board.pm10, "μg/m³"),
                        ("O₃", board.o3, "μg/m³"),
                        ("NO₂", board.no2, "μg/m³"),
                        ("SO₂", board.so2, "μg/m³"),
                        ("CO", board.co, "mg/m³")
                    ]
                    let validItems = items.filter { $0.1 != nil }
                    if !validItems.isEmpty {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            ForEach(validItems, id: \.0) { item in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.0)
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.68))
                                    Text(formatPollutant(item.1 ?? 0, isCO: item.0 == "CO"))
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(.white)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(8)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Color.white.opacity(0.08))
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    private func formatPollutant(_ value: Double, isCO: Bool) -> String {
        isCO ? String(format: "%.1f", value) : "\(Int(value.rounded()))"
    }
}
