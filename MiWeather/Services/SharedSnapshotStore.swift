import Foundation

/// 供主 App 冷启动秒开 & WidgetKit 共享读取的轻量天气快照
struct WidgetHourlySnapshot: Codable, Hashable, Identifiable {
    let id: Int
    let hourLabel: String
    let temperature: Double
    let symbolName: String
}

struct WidgetWeatherSnapshot: Codable, Hashable {
    let cityName: String
    let affiliation: String
    let isStreetLevel: Bool
    let latitude: Double
    let longitude: Double
    let updatedAt: Date
    let temperature: Double
    let todayMax: Double?
    let todayMin: Double?
    let conditionCode: Int
    let conditionName: String
    let symbolName: String
    let isNight: Bool
    let aqi: Int?
    let rainCountdown: String?
    let sourceLabel: String
    let nextHours: [WidgetHourlySnapshot]
}

final class SharedSnapshotStore {
    static let shared = SharedSnapshotStore()
    static let appGroupID = "group.com.local.miweather"

    private let widgetSnapshotKey = "miweather_widget_snapshot_v2"
    private let dashboardCacheKeyPrefix = "miweather_dashboard_cache_v3_"

    private init() {}

    // MARK: - 主 App 全量 Dashboard 磁盘缓存（冷启动 0 秒呈现）

    func saveDashboard(_ board: WeatherDashboard, for cityID: String) {
        let key = cacheFileName(for: cityID)
        guard let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        let fileURL = dir.appendingPathComponent(key)
        if let data = try? JSONEncoder().encode(board) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    func loadDashboard(for cityID: String) -> WeatherDashboard? {
        let key = cacheFileName(for: cityID)
        guard let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let fileURL = dir.appendingPathComponent(key)
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(WeatherDashboard.self, from: data)
    }

    // MARK: - Widget 轻量快照（优先 App Group，同时写标准 UserDefaults 兜底）

    func saveWidgetSnapshot(from board: WeatherDashboard) {
        let nextHours: [WidgetHourlySnapshot] = board.hourly.prefix(5).enumerated().map { idx, pt in
            WidgetHourlySnapshot(
                id: idx,
                hourLabel: idx == 0 ? "现在" : WeatherDateParser.formatHour(pt.date),
                temperature: pt.temperature,
                symbolName: pt.condition.symbol(isNight: pt.isNight)
            )
        }

        let snap = WidgetWeatherSnapshot(
            cityName: board.city.name,
            affiliation: board.city.affiliation,
            isStreetLevel: board.city.isStreetLevel ?? false,
            latitude: board.city.latitude,
            longitude: board.city.longitude,
            updatedAt: board.fetchedAt,
            temperature: board.temperature,
            todayMax: board.todayMax,
            todayMin: board.todayMin,
            conditionCode: board.condition.code,
            conditionName: board.condition.name,
            symbolName: board.condition.symbol(isNight: board.isNight),
            isNight: board.isNight,
            aqi: board.aqi,
            rainCountdown: board.rainCountdownHeadline,
            sourceLabel: board.attribution.hero.provider.rawValue,
            nextHours: nextHours
        )

        guard let data = try? JSONEncoder().encode(snap) else { return }
        UserDefaults.standard.set(data, forKey: widgetSnapshotKey)
        if let groupDefaults = UserDefaults(suiteName: Self.appGroupID) {
            groupDefaults.set(data, forKey: widgetSnapshotKey)
        }
    }

    func loadWidgetSnapshot() -> WidgetWeatherSnapshot? {
        if let groupDefaults = UserDefaults(suiteName: Self.appGroupID),
           let data = groupDefaults.data(forKey: widgetSnapshotKey),
           let snap = try? JSONDecoder().decode(WidgetWeatherSnapshot.self, from: data) {
            return snap
        }
        if let data = UserDefaults.standard.data(forKey: widgetSnapshotKey),
           let snap = try? JSONDecoder().decode(WidgetWeatherSnapshot.self, from: data) {
            return snap
        }
        return nil
    }

    private func cacheFileName(for cityID: String) -> String {
        let safe = cityID.replacingOccurrences(of: "[^a-zA-Z0-9_-]", with: "_", options: .regularExpression)
        return "\(dashboardCacheKeyPrefix)\(safe).json"
    }
}
