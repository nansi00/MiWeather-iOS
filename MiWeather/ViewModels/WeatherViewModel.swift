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
    @Published var refreshBannerText: String?
    @Published var refreshBannerIsError: Bool = false

    let locationManager = LocationManager()
    private let aggregator = WeatherAggregatorService.shared
    private let xiaomi = XiaomiWeatherService.shared
    private let store = CityStore.shared
    private let cacheStore = SharedSnapshotStore.shared
    private var didInitialBootstrap = false
    private var lastLocatedAt: Date = .distantPast
    private var bannerDismissTask: Task<Void, Never>?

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

        await refreshCity(currentCity, showFeedback: false)
        await locateAndRefresh(switchToLocated: true, forceFreshLocation: false)
    }

    /// 每次从后台切回前台或定时触发：数据超过 5 分钟自动刷新，定位城市超过 10 分钟同步更新定位
    func refreshOnForegroundIfNeeded(force: Bool = false) async {
        let city = currentCity
        let existing = dashboards[city.id]
        let age = existing.map { abs($0.fetchedAt.timeIntervalSinceNow) } ?? .infinity
        guard force || age >= 300 else { return }

        if city.isCurrentLocation && (force || abs(lastLocatedAt.timeIntervalSinceNow) >= 600) {
            await locateAndRefresh(switchToLocated: false, forceFreshLocation: force)
        } else {
            await refreshCity(city, showFeedback: false)
        }
    }

    /// 下拉刷新或手动点刷新：独立非取消 Task 免疫 TabView(.page)+.refreshable 手势取消 Bug
    func pullToRefresh(city: SavedCity) async {
        let targetCity = city
        await Task { @MainActor in
            if targetCity.isCurrentLocation {
                await self.locateAndRefresh(switchToLocated: false, forceFreshLocation: true, showFeedback: true)
            } else {
                await self.refreshCity(targetCity, showFeedback: true)
            }
        }.value
    }

    func setSourceMode(_ mode: DataSourceMode) async {
        guard sourceMode != mode else { return }
        sourceMode = mode
        store.saveSourceMode(mode)
        await refreshCity(currentCity, showFeedback: true)
    }

    func updateCustomCaiyunToken(_ token: String) async {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        customCaiyunToken = trimmed
        store.saveCustomCaiyunToken(trimmed)
        await refreshCity(currentCity, showFeedback: true)
    }

    /// 百米级 GPS 定位 + 系统街道级逆地理编码 + 小米 locationKey 匹配
    func locateAndRefresh(switchToLocated: Bool, forceFreshLocation: Bool = true, showFeedback: Bool = false) async {
        isLocating = true
        locationHint = nil
        defer { isLocating = false }

        do {
            let coord = try await locationManager.requestCurrentCoordinate(forceFresh: forceFreshLocation)
            lastLocatedAt = Date()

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
            await refreshCity(locatedCity, showFeedback: showFeedback)
        } catch {
            locationHint = error.localizedDescription
            // 定位失败时依然刷新当前已有坐标的天气，不让下拉刷新白跑
            await refreshCity(currentCity, showFeedback: showFeedback)
        }
    }

    func refreshCity(_ city: SavedCity, showFeedback: Bool = false) async {
        loadingCityIDs.insert(city.id)
        errorMessages[city.id] = nil
        let mode = sourceMode
        let token = customCaiyunToken

        // 使用独立非结构化 Task 执行网络请求，防止 SwiftUI .refreshable 取消父 Task 导致请求被中断
        let fetchResult: Result<WeatherDashboard, Error> = await Task.detached(priority: .userInitiated) {
            do {
                let board = try await WeatherAggregatorService.shared.fetchDashboard(for: city, mode: mode, customCaiyunToken: token)
                return .success(board)
            } catch {
                return .failure(error)
            }
        }.value

        loadingCityIDs.remove(city.id)

        switch fetchResult {
        case .success(let board):
            dashboards[city.id] = board
            cacheStore.saveDashboard(board, for: city.id)
            if city.id == currentCity.id || city.isCurrentLocation {
                cacheStore.saveWidgetSnapshot(from: board)
                WidgetCenter.shared.reloadAllTimelines()
            }
            if showFeedback {
                showBanner("已更新 · \(WeatherDateParser.formatHour(board.fetchedAt))", isError: false)
            }
        case .failure(let error):
            errorMessages[city.id] = error.localizedDescription
            if showFeedback {
                showBanner("刷新失败：\(error.localizedDescription)", isError: true)
            }
        }
    }

    func ensureLoaded(cityID: String) async {
        guard let city = cities.first(where: { $0.id == cityID }) else { return }
        if let existing = dashboards[cityID], abs(existing.fetchedAt.timeIntervalSinceNow) < 300 {
            cacheStore.saveWidgetSnapshot(from: existing)
            WidgetCenter.shared.reloadAllTimelines()
            return
        }
        await refreshCity(city, showFeedback: false)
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
        await refreshCity(newCity, showFeedback: false)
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

    private func showBanner(_ text: String, isError: Bool) {
        bannerDismissTask?.cancel()
        withAnimation(.easeInOut(duration: 0.25)) {
            refreshBannerText = text
            refreshBannerIsError = isError
        }
        bannerDismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: isError ? 4_500_000_000 : 2_200_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
                refreshBannerText = nil
            }
        }
    }
}
