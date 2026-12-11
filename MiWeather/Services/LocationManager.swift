import Foundation
import CoreLocation

@MainActor
final class LocationManager: NSObject, ObservableObject {
    @Published var authorizationStatus: CLAuthorizationStatus
    @Published var lastCoordinate: CLLocationCoordinate2D?
    @Published var locationError: String?

    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocationCoordinate2D, Error>?

    override init() {
        self.authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func requestCurrentCoordinate() async throws -> CLLocationCoordinate2D {
        locationError = nil
        let status = manager.authorizationStatus
        authorizationStatus = status

        if status == .denied || status == .restricted {
            throw NSError(domain: "LocationManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "未开启定位权限，可在系统设置中开启或手动添加城市"])
        }

        if let existing = manager.location, abs(existing.timestamp.timeIntervalSinceNow) < 300 {
            lastCoordinate = existing.coordinate
            return existing.coordinate
        }

        return try await withCheckedThrowingContinuation { cont in
            self.continuation = cont
            if status == .notDetermined {
                self.manager.requestWhenInUseAuthorization()
            } else {
                self.manager.requestLocation()
            }
        }
    }
}

extension LocationManager: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                if self.continuation != nil {
                    self.manager.requestLocation()
                }
            } else if status == .denied || status == .restricted {
                if let cont = self.continuation {
                    self.continuation = nil
                    cont.resume(throwing: NSError(domain: "LocationManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "定位权限被拒绝，可手动搜索添加城市"]))
                }
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coord = locations.last?.coordinate else { return }
        Task { @MainActor in
            self.lastCoordinate = coord
            if let cont = self.continuation {
                self.continuation = nil
                cont.resume(returning: coord)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.locationError = error.localizedDescription
            if let cont = self.continuation {
                self.continuation = nil
                cont.resume(throwing: error)
            }
        }
    }
}
