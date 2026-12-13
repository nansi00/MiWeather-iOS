import Foundation
import CoreLocation

struct StreetGeocodeResult {
    let streetName: String
    let affiliation: String
    let isStreetLevel: Bool
}

@MainActor
final class LocationManager: NSObject, ObservableObject {
    @Published var authorizationStatus: CLAuthorizationStatus
    @Published var lastCoordinate: CLLocationCoordinate2D?
    @Published var locationError: String?

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var continuations: [CheckedContinuation<CLLocationCoordinate2D, Error>] = []
    private var timeoutTask: Task<Void, Never>?

    override init() {
        self.authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        // 百米级精度，支持街道级定位与彩云公里级格点预报
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func requestCurrentCoordinate(forceFresh: Bool = false) async throws -> CLLocationCoordinate2D {
        locationError = nil
        let status = manager.authorizationStatus
        authorizationStatus = status

        if status == .denied || status == .restricted {
            throw NSError(domain: "LocationManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "未开启定位权限，可在系统设置中开启或手动搜索街道/城市"])
        }

        if !forceFresh, let existing = manager.location, abs(existing.timestamp.timeIntervalSinceNow) < 60 {
            lastCoordinate = existing.coordinate
            return existing.coordinate
        }

        return try await withCheckedThrowingContinuation { cont in
            let shouldStartRequest = self.continuations.isEmpty
            self.continuations.append(cont)

            if shouldStartRequest {
                if status == .notDetermined {
                    self.manager.requestWhenInUseAuthorization()
                } else {
                    self.manager.requestLocation()
                }

                // 8 秒超时保护：防止室内 GPS 信号弱时无限挂起阻断天气刷新
                self.timeoutTask?.cancel()
                self.timeoutTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 8_000_000_000)
                    guard let self, !self.continuations.isEmpty else { return }
                    if let fallback = self.manager.location?.coordinate ?? self.lastCoordinate {
                        self.finishContinuations(with: .success(fallback))
                    } else {
                        self.finishContinuations(with: .failure(NSError(domain: "LocationManager", code: 2, userInfo: [NSLocalizedDescriptionKey: "定位超时，请稍后重试或手动选择街道"])))
                    }
                }
            }
        }
    }

    private func finishContinuations(with result: Result<CLLocationCoordinate2D, Error>) {
        timeoutTask?.cancel()
        timeoutTask = nil
        let pending = continuations
        continuations.removeAll()
        for cont in pending {
            cont.resume(with: result)
        }
    }

    /// 使用系统原生 CLGeocoder 逆地理编码到街道 / 路名 / 乡镇级
    func reverseGeocodeStreet(latitude: Double, longitude: Double) async -> StreetGeocodeResult? {
        let loc = CLLocation(latitude: latitude, longitude: longitude)
        do {
            let placemarks = try await geocoder.reverseGeocodeLocation(loc, preferredLocale: Locale(identifier: "zh_CN"))
            guard let p = placemarks.first else { return nil }

            let city = p.locality ?? p.administrativeArea ?? ""
            let district = p.subLocality ?? ""
            let thoroughfare = p.thoroughfare ?? ""
            let area = p.areasOfInterest?.first ?? ""
            let rawName = p.name ?? ""

            let primary: String
            let streetLevel: Bool
            if !thoroughfare.isEmpty {
                primary = thoroughfare
                streetLevel = true
            } else if !area.isEmpty {
                primary = area
                streetLevel = true
            } else if !rawName.isEmpty && rawName != city && rawName != district && rawName.count <= 14 {
                primary = rawName
                streetLevel = true
            } else if !district.isEmpty {
                primary = district
                streetLevel = false
            } else if !city.isEmpty {
                primary = city
                streetLevel = false
            } else {
                return nil
            }

            let affParts = [city, district].filter { !$0.isEmpty && $0 != primary }
            let affiliation = affParts.isEmpty ? (p.administrativeArea ?? "") : affParts.joined(separator: " · ")

            return StreetGeocodeResult(
                streetName: primary,
                affiliation: affiliation,
                isStreetLevel: streetLevel
            )
        } catch {
            return nil
        }
    }
}

extension LocationManager: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                if !self.continuations.isEmpty {
                    self.manager.requestLocation()
                }
            } else if status == .denied || status == .restricted {
                self.finishContinuations(with: .failure(NSError(domain: "LocationManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "定位权限被拒绝，可手动搜索街道或城市"])))
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coord = locations.last?.coordinate else { return }
        Task { @MainActor in
            self.lastCoordinate = coord
            self.finishContinuations(with: .success(coord))
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.locationError = error.localizedDescription
            if let fallback = self.lastCoordinate {
                self.finishContinuations(with: .success(fallback))
            } else {
                self.finishContinuations(with: .failure(error))
            }
        }
    }
}
