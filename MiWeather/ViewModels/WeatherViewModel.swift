import Foundation
import SwiftUI
import MapKit
import WidgetKit

@MainActor
final class WeatherViewModel: ObservableObject {
    @Published var cities: [SavedCity] = []
    @Published var selectedCityID: String = ""
    @Published var sourceMode: DataSourceMode = .caiyunFirst
    @Published var customCaiyunToken: String = ""
    @Published var dashboards: [String: WeatherDashboard] = [:]
    @Published var loadingCityIDs: Set<String> = []
    @Published var errorMessages: [String: String] = [:]
    @Published var isLocating: Bool = false
    @Published var locationHint: String?

    let locationManager = LocationManager()
    private let aggregator = WeatherAggregatorService.shared
    private let xiaomi = XiaomiWeatherService.shared
    private let store = CityStore.shared
    private let cacheStore = SharedSnapshotStore.shared
    private var didInitialBootstrap = false

    init() {
        let saved = store.load()
        self.cities = saved
        self.selectedCityID = saved.first?.id ?? SavedCity.defaultBeijing.id
        self.sourceMode = store.loadSourceMode()
        self.customCaiyunToken = store.loadCustomCaiyunToken()

        // 冷启动 0 秒出画面：立即从磁盘加载缓存快照
        for city in saved {
            if let cached = cacheStore.loadDashboard(for: city.id) {
                self.dashboards[city.id] = cached
            }
        }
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

        await refreshCity(currentCity)
        await locateAndRefresh(switchToLocated: true)
    }

    func setSourceMode(_ mode: DataSourceMode) async {
        guard sourceMode != mode else { return }
        sourceMode = mode
        store.saveSourceMode(mode)
        await refreshCity(currentCity)
    }

    func updateCustomCaiyunToken(_ token: String) async {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        customCaiyunToken = trimmed
        store.saveCustomCaiyunToken(trimmed)
        await refreshCity(currentCity)
    }

    /// 百米级 GPS 定位 + 系统街道级逆地理编码 + 小米 locationKey 匹配
    func locateAndRefresh(switchToLocated: Bool) async {
        isLocating = true
        locationHint = nil
        defer { isLocating = false }

        do {
            let coord = try await locationManager.requestCurrentCoordinate()

            async let streetTask = locationManager.reverseGeocodeStreet(latitude: coord.latitude, longitude: coord.longitude)
            async let miGeoTask: SavedCity? = try? await xiaomi.resolveLocation(latitude: coord.latitude, longitude: coord.longitude)
            let (street, miCity) = await (streetTask, miGeoTask)

            let name = street?.streetName ?? miCity?.name ?? "当前位置"
            let affiliation = street?.affiliation ?? miCity?.affiliation ?? ""
            let locKey = miCity?.locationKey ?? ""
            let isStreet = street?.isStreetLevel ?? true

            let locatedCity = SavedCity(
                id: "current_location",
                name: name,
                affiliation: affiliation,
                locationKey: locKey,
                latitude: coord.latitude,
                longitude: coord.longitude,
                isCurrentLocation: true,
                isStreetLevel: isStreet
            )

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
            let board = try await aggregator.fetchDashboard(for: city, mode: sourceMode, customCaiyunToken: customCaiyunToken)
            dashboards[city.id] = board
            cacheStore.saveDashboard(board, for: city.id)
            if city.id == currentCity.id || city.isCurrentLocation {
                cacheStore.saveWidgetSnapshot(from: board)
                WidgetCenter.shared.reloadAllTimelines()
            }
        } catch {
            errorMessages[city.id] = error.localizedDescription
        }
    }

    func ensureLoaded(cityID: String) async {
        guard let city = cities.first(where: { $0.id == cityID }) else { return }
        if let existing = dashboards[cityID], abs(existing.fetchedAt.timeIntervalSinceNow) < 600 {
            cacheStore.saveWidgetSnapshot(from: existing)
            WidgetCenter.shared.reloadAllTimelines()
            return
        }
        await refreshCity(city)
    }

    func addCity(_ item: XiaomiCityItem) async {
        guard let newCity = item.toSavedCity(isCurrentLocation: false) else { return }
        await addSavedCity(newCity)
    }

    /// 添加通过苹果地图搜出的街道 / 乡镇 / 小区级精准坐标地点
    func addMapPlace(name: String, affiliation: String, coordinate: CLLocationCoordinate2D) async {
        let miCity = try? await xiaomi.resolveLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let id = String(format: "poi_%.4f_%.4f", coordinate.latitude, coordinate.longitude)
        let saved = SavedCity(
            id: id,
            name: name,
            affiliation: affiliation,
            locationKey: miCity?.locationKey ?? "",
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            isCurrentLocation: false,
            isStreetLevel: true
        )
        await addSavedCity(saved)
    }

    private func addSavedCity(_ newCity: SavedCity) async {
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
