import SwiftUI

struct MetricsGridCard: View {
    let board: WeatherDashboard

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            // 1. 风向与风速
            metricTile(
                title: "风力风向",
                icon: "wind",
                value: WindFormatter.directionText(degrees: board.windDirection),
                subtitle: windDetailText
            )

            // 2. 相对湿度
            metricTile(
                title: "相对湿度",
                icon: "humidity.fill",
                value: board.humidity.map { "\($0)%" } ?? "--",
                subtitle: humidityAdvice(board.humidity)
            )

            // 3. 紫外线
            metricTile(
                title: "紫外线",
                icon: "sun.max.fill",
                value: board.uvIndex.map { "\($0) · \(uvLabel($0))" } ?? "--",
                subtitle: uvAdvice(board.uvIndex)
            )

            // 4. 大气压
            metricTile(
                title: "大气压",
                icon: "gauge.with.dots.needle.33percent",
                value: board.pressure.map { "\($0) hPa" } ?? "--",
                subtitle: pressureLabel(board.pressure)
            )

            // 5. 日出日落
            if let sr = board.todaySunrise, let ss = board.todaySunset {
                metricTile(
                    title: "日出日落",
                    icon: "sunrise.fill",
                    value: "\(WeatherDateParser.formatTimeShort(sr)) / \(WeatherDateParser.formatTimeShort(ss))",
                    subtitle: daylightDuration(sunrise: sr, sunset: ss)
                )
            }

            // 6. 生活建议（洗车 / 运动）
            if board.carWashLevel != nil || board.sportsLevel != nil {
                metricTile(
                    title: "生活指数",
                    icon: "figure.walk",
                    value: board.sportsLevel ?? board.carWashLevel ?? "--",
                    subtitle: [board.carWashLevel].compactMap { $0 }.joined(separator: " · ")
                )
            }
        }
    }

    private func metricTile(title: String, icon: String, value: String, subtitle: String) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Label(title, systemImage: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
                Text(value)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, minHeight: 82, alignment: .topLeading)
        }
    }

    private var windDetailText: String {
        let scale = WindFormatter.scaleText(kmh: board.windSpeed)
        if let spd = board.windSpeed {
            return "\(scale) · \(String(format: "%.1f", spd)) km/h"
        }
        return scale
    }

    private func humidityAdvice(_ h: Int?) -> String {
        guard let h else { return "暂无湿度数据" }
        switch h {
        case ..<30: return "空气较干燥，注意补水"
        case 30...65: return "湿度体感舒适"
        default: return "空气较潮湿"
        }
    }

    private func uvLabel(_ uv: Int) -> String {
        switch uv {
        case ..<3: return "最弱"
        case 3...5: return "中等"
        case 6...7: return "较强"
        case 8...10: return "很强"
        default: return "极强"
        }
    }

    private func uvAdvice(_ uv: Int?) -> String {
        guard let uv else { return "暂无紫外线数据" }
        switch uv {
        case ..<3: return "无需特殊防护"
        case 3...5: return "外出建议涂抹防晒"
        default: return "注意遮阳与防晒措施"
        }
    }

    private func pressureLabel(_ p: Int?) -> String {
        guard let p else { return "暂无气压数据" }
        if p >= 1020 { return "气压偏高，天气多晴稳" }
        if p <= 1005 { return "气压偏低，易有阴雨变化" }
        return "气压平稳"
    }

    private func daylightDuration(sunrise: Date, sunset: Date) -> String {
        let mins = max(0, Int(sunset.timeIntervalSince(sunrise) / 60))
        return "白昼约 \(mins / 60) 小时 \(mins % 60) 分钟"
    }
}
