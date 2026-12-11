import Foundation

final class CityStore {
    static let shared = CityStore()
    private let citiesKey = "miweather_saved_cities_v1"
    private let sourceModeKey = "miweather_source_mode_v1"
    private let customCaiyunTokenKey = "miweather_custom_caiyun_token_v1"

    private init() {}

    func load() -> [SavedCity] {
        guard let data = UserDefaults.standard.data(forKey: citiesKey),
              let decoded = try? JSONDecoder().decode([SavedCity].self, from: data),
              !decoded.isEmpty else {
            return [SavedCity.defaultBeijing]
        }
        return decoded
    }

    func save(_ cities: [SavedCity]) {
        if let data = try? JSONEncoder().encode(cities) {
            UserDefaults.standard.set(data, forKey: citiesKey)
        }
    }

    func loadSourceMode() -> DataSourceMode {
        guard let raw = UserDefaults.standard.string(forKey: sourceModeKey),
              let mode = DataSourceMode(rawValue: raw) else {
            return .caiyunFirst
        }
        return mode
    }

    func saveSourceMode(_ mode: DataSourceMode) {
        UserDefaults.standard.set(mode.rawValue, forKey: sourceModeKey)
    }

    func loadCustomCaiyunToken() -> String {
        if let group = UserDefaults(suiteName: SharedSnapshotStore.appGroupID),
           let val = group.string(forKey: customCaiyunTokenKey), !val.isEmpty {
            return val
        }
        return UserDefaults.standard.string(forKey: customCaiyunTokenKey) ?? ""
    }

    func saveCustomCaiyunToken(_ token: String) {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(trimmed, forKey: customCaiyunTokenKey)
        if let group = UserDefaults(suiteName: SharedSnapshotStore.appGroupID) {
            group.set(trimmed, forKey: customCaiyunTokenKey)
        }
    }
}
