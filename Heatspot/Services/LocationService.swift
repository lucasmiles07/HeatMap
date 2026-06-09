import Foundation
import CoreLocation
import Combine

/// CoreLocation wrapper (Section 11, 13). When-In-Use only. Real GPS is the source of
/// truth on device; the simulator falls back to the Seattle / Mercer Island region.
@MainActor
final class LocationService: NSObject, ObservableObject {
    @Published private(set) var authorizationStatus: CLAuthorizationStatus
    @Published private(set) var lastLocation: CLLocation?

    private let manager = CLLocationManager()

    override init() {
        authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.distanceFilter = 5
        manager.activityType = .other
    }

    func requestWhenInUse() { manager.requestWhenInUseAuthorization() }
    func start() { manager.startUpdatingLocation() }
    func stop() { manager.stopUpdatingLocation() }
    func requestOneShotLocation() { manager.requestLocation() }

    var isAuthorized: Bool {
        authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
    }

    /// Horizontal accuracy (meters) of the latest fix, if known.
    var accuracyMeters: Double? {
        guard let a = lastLocation?.horizontalAccuracy, a >= 0 else { return nil }
        return a
    }
    /// True when we have a fix but it's worse than 100 m (still refining).
    var isLowAccuracy: Bool {
        guard let a = accuracyMeters else { return false }
        return a > 100
    }

    /// Nearest place to a coordinate.
    func nearestPlace(to coordinate: CLLocationCoordinate2D, in places: [Place]) -> Place? {
        let here = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        return places.min { a, b in
            here.distance(from: CLLocation(latitude: a.latitude, longitude: a.longitude)) <
            here.distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
        }
    }

    /// Quantize to a coarse grid (~110m) so exact coordinates are never persisted
    /// client-side (Section 13). The server also buckets to a place.
    func quantize(_ c: CLLocationCoordinate2D, gridDegrees: Double = 0.001) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(
            latitude: (c.latitude / gridDegrees).rounded() * gridDegrees,
            longitude: (c.longitude / gridDegrees).rounded() * gridDegrees
        )
    }
}

extension LocationService: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            print("[Location] authorization = \(status.rawValue)")
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in
            self.lastLocation = loc
            print("[Location] coordinate = \(loc.coordinate.latitude), \(loc.coordinate.longitude)")
            print("[Location] accuracy = \(loc.horizontalAccuracy)")
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("[Location] error: \(error.localizedDescription)")
    }
}
