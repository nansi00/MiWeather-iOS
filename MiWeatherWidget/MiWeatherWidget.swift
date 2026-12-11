import WidgetKit
import SwiftUI

struct MiWeatherEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetWeatherSnapshot
}

struct MiWeatherProvider: TimelineProvider {
    func placeholder(in context: Context) -> MiWeatherEntry {
        MiWeatherEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (MiWeatherEntry) -> Void) {
        let snap = SharedSnapshotStore.shared.loadWidgetSnapshot() ?? .placeholder
        completion(MiWeatherEntry(date: Date(), snapshot: snap))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MiWeatherEntry>) -> Void) {
        Task {
            let now = Date()
            let existing = SharedSnapshotStore.shared.loadWidgetSnapshot()
            var finalSnap = existing ?? .placeholder

            // 若无缓存或缓存超过 25 分钟，小组件直接向彩云刷新最新格点天气（兼容无 App Group 自签环境）
            let shouldRefresh = existing == nil || abs((existing?.updatedAt ?? .distantPast).timeIntervalSinceNow) > 1500
            if shouldRefresh {
                let lat = existing?.latitude ?? SavedCity.defaultBeijing.latitude
                let lon = existing?.longitude ?? SavedCity.defaultBeijing.longitude
                let cityName = existing?.cityName ?? SavedCity.defaultBeijing.name
                let affiliation = existing?.affiliation ?? SavedCity.defaultBeijing.affiliation
                let isStreet = existing?.isStreetLevel ?? false
                let customToken = CityStore.shared.loadCustomCaiyunToken()

                if let refreshed = await fetchFreshSnapshot(
                    cityName: cityName,
                    affiliation: affiliation,
                    isStreetLevel: isStreet,
                    latitude: lat,
                    longitude: lon,
                    customToken: customToken
                ) {
                    finalSnap = refreshed
                }
            }

            let entry = MiWeatherEntry(date: now, snapshot: finalSnap)
            let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }

    private func fetchFreshSnapshot(
        cityName: String,
        affiliation: String,
        isStreetLevel: Bool,
        latitude: Double,
        longitude: Double,
        customToken: String
    ) async -> WidgetWeatherSnapshot? {
        guard let cy = try? await CaiyunWeatherService.shared.fetchWeather(latitude: latitude, longitude: longitude, customToken: customToken),
              let result = cy.response.result,
              let rt = result.realtime,
              let temp = rt.temperature?.value else {
            return nil
        }

        let cond = WeatherConditionInfo.from(caiyunSkycon: rt.skycon)
        let skyUpper = (rt.skycon ?? "").uppercased()
        let isNight = skyUpper.hasSuffix("_NIGHT") || (!skyUpper.hasSuffix("_DAY") && (Calendar.current.component(.hour, from: Date()) < 6 || Calendar.current.component(.hour, from: Date()) >= 19))

        let todayMax = result.daily?.temperature?.first?.max?.value
        let todayMin = result.daily?.temperature?.first?.min?.value
        let aqi = rt.airQuality?.aqi?.chn?.value

        // 简易未来 2 小时降水提醒
        let mins = (result.minutely?.precipitation2h ?? []).prefix(120).compactMap(\.value)
        let rainNote: String? = {
            if let firstWetIdx = mins.firstIndex(where: { $0 > 0.031 }) {
                if firstWetIdx <= 2 {
                    return "正在降雨 · 注意带伞"
                }
                return "约 \(firstWetIdx) 分钟后有雨"
            }
            return nil
        }()

        let temps = result.hourly?.temperature ?? []
        let skycons = result.hourly?.skycon ?? []
        var nextHours: [WidgetHourlySnapshot] = []
        let count = min(5, temps.count)
        for i in 0..<count {
            guard let t = temps[i].value?.value else { continue }
            let hDate = WeatherDateParser.parse(temps[i].datetime) ?? Date().addingTimeInterval(Double(i) * 3600)
            let hSky = i < skycons.count ? skycons[i].value : rt.skycon
            let hCond = WeatherConditionInfo.from(caiyunSkycon: hSky)
            let hNight = (hSky ?? "").uppercased().hasSuffix("_NIGHT")
            nextHours.append(WidgetHourlySnapshot(
                id: i,
                hourLabel: i == 0 ? "现在" : WeatherDateParser.formatHour(hDate),
                temperature: t,
                symbolName: hCond.symbol(isNight: hNight)
            ))
        }

        return WidgetWeatherSnapshot(
            cityName: cityName,
            affiliation: affiliation,
            isStreetLevel: isStreetLevel,
            latitude: latitude,
            longitude: longitude,
            updatedAt: Date(),
            temperature: temp,
            todayMax: todayMax,
            todayMin: todayMin,
            conditionCode: cond.code,
            conditionName: cond.name,
            symbolName: cond.symbol(isNight: isNight),
            isNight: isNight,
            aqi: aqi,
            rainCountdown: rainNote,
            sourceLabel: cy.channel.rawValue,
            nextHours: nextHours
        )
    }
}

private extension WidgetWeatherSnapshot {
    static let placeholder = WidgetWeatherSnapshot(
        cityName: "北京市",
        affiliation: "东城区",
        isStreetLevel: true,
        latitude: 39.9042,
        longitude: 116.4074,
        updatedAt: Date(),
        temperature: 12,
        todayMax: 16,
        todayMin: 5,
        conditionCode: 0,
        conditionName: "晴",
        symbolName: "sun.max.fill",
        isNight: false,
        aqi: 42,
        rainCountdown: nil,
        sourceLabel: "彩云天气",
        nextHours: [
            WidgetHourlySnapshot(id: 0, hourLabel: "现在", temperature: 12, symbolName: "sun.max.fill"),
            WidgetHourlySnapshot(id: 1, hourLabel: "15:00", temperature: 14, symbolName: "sun.max.fill"),
            WidgetHourlySnapshot(id: 2, hourLabel: "16:00", temperature: 15, symbolName: "cloud.sun.fill"),
            WidgetHourlySnapshot(id: 3, hourLabel: "17:00", temperature: 13, symbolName: "cloud.sun.fill"),
            WidgetHourlySnapshot(id: 4, hourLabel: "18:00", temperature: 10, symbolName: "moon.stars.fill")
        ]
    )
}

// MARK: - 小组件 UI（桌面小号 / 桌面中号 / 锁屏圆形 / 锁屏矩形）

struct MiWeatherWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MiWeatherEntry

    private var snap: WidgetWeatherSnapshot { entry.snapshot }
    private var condition: WeatherConditionInfo { WeatherConditionInfo.from(code: snap.conditionCode) }

    var body: some View {
        switch family {
        case .systemSmall:
            smallHomeView
                .containerBackground(for: .widget) { widgetGradient }
        case .systemMedium:
            mediumHomeView
                .containerBackground(for: .widget) { widgetGradient }
        case .accessoryCircular:
            circularLockView
                .containerBackground(for: .widget) { Color.clear }
        case .accessoryRectangular:
            rectangularLockView
                .containerBackground(for: .widget) { Color.clear }
        default:
            smallHomeView
                .containerBackground(for: .widget) { widgetGradient }
        }
    }

    private var widgetGradient: some View {
        LinearGradient(
            colors: condition.backgroundColors(isNight: snap.isNight),
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var smallHomeView: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                if snap.isStreetLevel {
                    Image(systemName: "location.fill")
                        .font(.system(size: 10))
                }
                Text(snap.cityName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }

            HStack(alignment: .center) {
                Text("\(Int(snap.temperature.rounded()))°")
                    .font(.system(size: 42, weight: .light, design: .rounded))
                    .monospacedDigit()
                Spacer()
                Image(systemName: snap.symbolName)
                    .font(.title2)
                    .symbolRenderingMode(.multicolor)
            }

            Spacer(minLength: 2)

            if let rain = snap.rainCountdown {
                Text(rain)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.cyan)
                    .lineLimit(1)
            } else {
                Text(snap.conditionName)
                    .font(.caption.weight(.medium))
            }

            HStack(spacing: 6) {
                if let maxT = snap.todayMax, let minT = snap.todayMin {
                    Text("\(Int(maxT.rounded()))°/\(Int(minT.rounded()))°")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.85))
                }
                Spacer()
                if let aqi = snap.aqi {
                    let info = AQILevel.info(for: aqi)
                    Text("\(info.label.prefix(1)) \(aqi)")
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(info.color.opacity(0.85)))
                }
            }
        }
        .foregroundStyle(.white)
    }

    private var mediumHomeView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        if snap.isStreetLevel {
                            Image(systemName: "location.fill")
                                .font(.caption2)
                        }
                        Text(snap.cityName)
                            .font(.headline)
                            .lineLimit(1)
                    }
                    HStack(spacing: 6) {
                        Text("\(Int(snap.temperature.rounded()))°")
                            .font(.system(size: 36, weight: .light, design: .rounded))
                            .monospacedDigit()
                        VStack(alignment: .leading, spacing: 1) {
                            Text(snap.conditionName)
                                .font(.caption.weight(.semibold))
                            if let maxT = snap.todayMax, let minT = snap.todayMin {
                                Text("\(Int(maxT.rounded()))° / \(Int(minT.rounded()))°")
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.8))
                            }
                        }
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Image(systemName: snap.symbolName)
                        .font(.title2)
                        .symbolRenderingMode(.multicolor)
                    if let aqi = snap.aqi {
                        let info = AQILevel.info(for: aqi)
                        Text("AQI \(aqi) · \(info.label)")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(info.color.opacity(0.85)))
                    }
                    Text(snap.sourceLabel)
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.68))
                }
            }

            if let rain = snap.rainCountdown {
                HStack(spacing: 5) {
                    Image(systemName: "cloud.rain.fill")
                        .font(.caption2)
                        .foregroundStyle(.cyan)
                    Text(rain)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.black.opacity(0.22)))
            } else if !snap.nextHours.isEmpty {
                HStack {
                    ForEach(snap.nextHours.prefix(5)) { pt in
                        VStack(spacing: 3) {
                            Text(pt.hourLabel)
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.76))
                            Image(systemName: pt.symbolName)
                                .font(.caption)
                                .symbolRenderingMode(.multicolor)
                            Text("\(Int(pt.temperature.rounded()))°")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .foregroundStyle(.white)
    }

    private var circularLockView: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: snap.symbolName)
                    .font(.caption)
                Text("\(Int(snap.temperature.rounded()))°")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
        }
    }

    private var rectangularLockView: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: snap.symbolName)
                    .font(.caption)
                Text(snap.cityName)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text("\(Int(snap.temperature.rounded()))°")
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
            }
            if let rain = snap.rainCountdown {
                Text(rain)
                    .font(.caption2)
                    .lineLimit(1)
            } else if let maxT = snap.todayMax, let minT = snap.todayMin {
                Text("\(snap.conditionName) · \(Int(maxT.rounded()))°/\(Int(minT.rounded()))°")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text(snap.conditionName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

@main
struct MiWeatherWidgetBundle: WidgetBundle {
    var body: some Widget {
        MiWeatherWidget()
    }
}

struct MiWeatherWidget: Widget {
    let kind: String = "MiWeatherWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MiWeatherProvider()) { entry in
            MiWeatherWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("米天气 · 街道级")
        .description("实时查看当前街道彩云天气、未来 2 小时降水倒计时与逐时预报。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}
