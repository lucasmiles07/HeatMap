import Foundation
import CoreLocation
import Combine

/// CoreLocation wrapper (Section 11, 13). When-In-Use only; no background streaming.
/// Resolves the nearest known place and quantizes coordinates so precise GPS never
/// persists for others (Section 13).
@MainActor
final class LocationService: NSObject, ObservableObject {
    @Published private(set) var authorizationStatus: CLAuthorizationStatus
    @Published private(set) var lastLocation: CLLocation?

    private let manager = CLLocationManager()

    override init() {
        authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters // place-level is enough
    }

    func requestWhenInUse() {
        manager.requestWhenInUseAuthorization()
    }

    func requestOneShotLocation() {
        manager.requestLocation()
    }

    var isAuthorized: Bool {
        authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
    }

    /// Nearest place within its radius (or just nearest) for a given coordinate.
    func nearestPlace(to coordinate: CLLocationCoordinate2D, in places: [Place]) -> Place? {
        let here = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        return places.min { a, b in
            here.distance(from: CLLocation(latitude: a.latitude, longitude: a.longitude)) <
            here.distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
        }
    }

    /// Quantize to a coarse grid (~110m) so exact coordinates are never stored
    /// client-side (Section 13). Server also buckets to a place.
    func quantize(_ c: CLLocationCoordinate2D, gridDegrees: Double = 0.001) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(
            latitude: (c.latitude / gridDegrees).rounded() * gridDegrees,
            longitude: (c.longitude / gridDegrees).rounded() * gridDegrees
        )
    }
}

extension LocationService: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.authorizationStatus = manager.authorizationStatus }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in self.lastLocation = loc }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Non-fatal: map falls back to the seeded region center (Section 6 empty states).
        #if DEBUG
        print("LocationService error: \(error.localizedDescription)")
        #endif
    }
}
