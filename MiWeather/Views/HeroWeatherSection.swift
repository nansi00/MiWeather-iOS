import SwiftUI

struct HeroWeatherSection: View {
    let board: WeatherDashboard
    let onTapAlert: (XiaomiAlert) -> Void
    let onTapRadar: () -> Void
    let onTapSource: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            // 实况来源与街道级精度徽标
            SourceBadgePill(badge: board.attribution.hero, onTap: onTapSource)

            // 超大温度数字
            HStack(alignment: .top, spacing: 2) {
                Text("\(Int(board.temperature.rounded()))")
                    .font(.system(size: 92, weight: .thin, design: .rounded))
                    .monospacedDigit()
                Text("°")
                    .font(.system(size: 46, weight: .ultraLight, design: .rounded))
                    .padding(.top, 10)
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.12), radius: 8, y: 4)

            // 天气状况 + 最高/最低温
            HStack(spacing: 10) {
                Label(board.condition.name, systemImage: board.condition.symbol(isNight: board.isNight))
                    .font(.title3.weight(.medium))
                    .symbolRenderingMode(.multicolor)

                if let maxT = board.todayMax, let minT = board.todayMin {
                    Text("\(Int(maxT.rounded()))° / \(Int(minT.rounded()))°")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.88))
                }
            }

            // 体感 + 精确小数温 / 昨日对比
            HStack(spacing: 8) {
                Text(String(format: "实测 %.1f°", board.temperature))
                if let feels = board.feelsLike {
                    Text("·")
                    Text("体感 \(Int(feels.rounded()))°")
                }
                if let yMax = board.yesterdayMax {
                    let diff = Int((board.todayMax ?? board.temperature).rounded()) - Int(yMax.rounded())
                    if diff != 0 {
                        Text("·")
                        Text(diff > 0 ? "较昨高 \(diff)°" : "较昨低 \(-diff)°")
                    }
                }
            }
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.8))

            // 彩云一句播报（与彩云 H5 顶部一致）
            if let keypoint = board.forecastKeypoint, !keypoint.isEmpty {
                Text(keypoint)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.88))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.16)))
            }

            // AQI 胶囊 + 快速雷达图胶囊
            HStack(spacing: 10) {
                if let aqi = board.aqi {
                    let info = AQILevel.info(for: aqi)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(info.color)
                            .frame(width: 8, height: 8)
                        Text("空气\(info.label) \(aqi)")
                            .font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.22)))
                }

                Button(action: onTapRadar) {
                    HStack(spacing: 5) {
                        Image(systemName: "map.fill")
                            .font(.caption2)
                        Text("降水雷达")
                            .font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.22)))
                }
                .buttonStyle(.plain)
            }
            .foregroundStyle(.white)
            .padding(.top, 2)

            // 气象预警条
            if let firstAlert = board.alerts.first {
                Button {
                    onTapAlert(firstAlert)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(alertColor(level: firstAlert.level))
                        Text(firstAlert.title ?? "\(firstAlert.type ?? "气象")\(firstAlert.level ?? "")预警")
                            .font(.footnote.weight(.semibold))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if board.alerts.count > 1 {
                            Text("共\(board.alerts.count)条")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(alertColor(level: firstAlert.level).opacity(0.24))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(alertColor(level: firstAlert.level).opacity(0.6), lineWidth: 0.8)
                            )
                    )
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
        .padding(.vertical, 6)
    }

    private func alertColor(level: String?) -> Color {
        switch level ?? "" {
        case "红色": return .red
        case "橙色": return .orange
        case "黄色": return .yellow
        case "蓝色": return .cyan
        default: return .orange
        }
    }
}
