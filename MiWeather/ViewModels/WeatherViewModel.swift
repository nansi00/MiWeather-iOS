import Foundation
import SwiftUI

@MainActor
final class WeatherViewModel: ObservableObject {
    @Published var cities: [SavedCity] = []
    @Published var selectedCityID: String = ""
    @Published var dashboards: [String: WeatherDashboard] = [:]
    @Published var loadingCityIDs: Set<String> = []
    @Published var errorMessages: [String: String] = [:]
    @Published var isLocating: Bool = false
    @Published var locationHint: String?

    let locationManager = LocationManager()
    private let service = XiaomiWeatherService.shared
    private let store = CityStore.shared
    private var didInitialBootstrap = false

    init() {
        let saved = store.load()
        self.cities = saved
        self.selectedCityID = saved.first?.id ?? SavedCity.defaultBeijing.id
    }

    var currentCity: SavedCity {
        cities.first(where: { $0.id == selectedCityID }) ?? cities.first ?? SavedCity.defaultBeijing
    }

    var currentDashboard: WeatherDashboard? {
        dashboards[currentCity.id]
    }

    func bootstrapIfNeeded() async {
        guard !didInitialBootstrap else { return }
        didInitialBootstrap = true

        // 先加载当前城市，保证秒开有内容
        await refreshCity(currentCity)

        // 同时尝试 GPS 定位自动更新当前位置
        await locateAndRefresh(switchToLocated: true)
    }

    func locateAndRefresh(switchToLocated: Bool) async {
        isLocating = true
        locationHint = nil
        defer { isLocating = false }

        do {
            let coord = try await locationManager.requestCurrentCoordinate()
            let locatedCity = try await service.resolveLocation(latitude: coord.latitude, longitude: coord.longitude)

            if let existingIndex = cities.firstIndex(where: { $0.isCurrentLocation }) {
                cities[existingIndex] = locatedCity
            } else {
                cities.insert(locatedCity, at: 0)
            }
            store.save(cities)

            if switchToLocated {
                selectedCityID = locatedCity.id
            }
            await refreshCity(locatedCity)
        } catch {
            locationHint = error.localizedDescription
        }
    }

    func refreshCity(_ city: SavedCity) async {
        loadingCityIDs.insert(city.id)
        errorMessages[city.id] = nil
        defer { loadingCityIDs.remove(city.id) }

        do {
            let board = try await service.fetchWeather(for: city)
            dashboards[city.id] = board
        } catch {
            errorMessages[city.id] = error.localizedDescription
        }
    }

    func ensureLoaded(cityID: String) async {
        guard let city = cities.first(where: { $0.id == cityID }) else { return }
        if let existing = dashboards[cityID], abs(existing.fetchedAt.timeIntervalSinceNow) < 600 {
            return
        }
        await refreshCity(city)
    }

    func addCity(_ item: XiaomiCityItem) async {
        guard let newCity = item.toSavedCity(isCurrentLocation: false) else { return }
        if !cities.contains(where: { $0.id == newCity.id }) {
            cities.append(newCity)
            store.save(cities)
        }
        selectedCityID = newCity.id
        await refreshCity(newCity)
    }

    func removeCities(at offsets: IndexSet) {
        let removable = offsets.filter { idx in
            idx < cities.count && !cities[idx].isCurrentLocation
        }
        guard !removable.isEmpty else { return }
        for idx in removable.sorted(by: >) {
            let removed = cities.remove(at: idx)
            dashboards.removeValue(forKey: removed.id)
            errorMessages.removeValue(forKey: removed.id)
        }
        if cities.isEmpty {
            cities = [SavedCity.defaultBeijing]
        }
        if !cities.contains(where: { $0.id == selectedCityID }) {
            selectedCityID = cities.first?.id ?? SavedCity.defaultBeijing.id
        }
        store.save(cities)
    }

    func moveCities(from source: IndexSet, to destination: Int) {
        cities.move(fromOffsets: source, toOffset: destination)
        store.save(cities)
    }
}
