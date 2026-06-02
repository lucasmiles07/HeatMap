import CoreLocation

/// Camera defaults. There is **no hardcoded production location** — real users are always
/// centered on their actual GPS location (CoreLocation is the source of truth). Mercer
/// Island is used ONLY as a simulator fallback so the map isn't empty while testing.
enum MapDefaults {
    /// Zoom used once we have a real user location.
    static let userZoom: Float = 15
    /// Zoom shown before any location is known (neutral, zoomed out).
    static let neutralZoom: Float = 2.5

    #if targetEnvironment(simulator)
    /// Simulator-only fallback (Mercer Island). NEVER used on device.
    static let simulatorFallback = CLLocationCoordinate2D(latitude: 47.5707, longitude: -122.2221)
    static let hasSimulatorFallback = true
    #else
    static let simulatorFallback = CLLocationCoordinate2D(latitude: 0, longitude: 0)
    static let hasSimulatorFallback = false
    #endif

    /// Initial camera target before GPS arrives: simulator → fallback; device → neutral.
    static var initialCenter: CLLocationCoordinate2D {
        hasSimulatorFallback ? simulatorFallback : CLLocationCoordinate2D(latitude: 20, longitude: 0)
    }
    static var initialZoom: Float { hasSimulatorFallback ? userZoom : neutralZoom }
}
