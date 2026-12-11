import Foundation

final class CityStore {
    static let shared = CityStore()
    private let key = "miweather_saved_cities_v1"

    private init() {}

    func load() -> [SavedCity] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([SavedCity].self, from: data),
              !decoded.isEmpty else {
            return [SavedCity.defaultBeijing]
        }
        return decoded
    }

    func save(_ cities: [SavedCity]) {
        if let data = try? JSONEncoder().encode(cities) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
