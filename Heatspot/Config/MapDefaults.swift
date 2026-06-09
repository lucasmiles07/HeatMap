import CoreLocation

/// Camera defaults. Real users are recentered on their actual GPS as soon as it arrives;
/// before that the map opens on the Seattle / Mercer Island region (never San Francisco).
enum MapDefaults {
    /// Initial region before GPS loads: Mercer Island / Seattle area.
    static let initialCenter = CLLocationCoordinate2D(latitude: 47.5707, longitude: -122.2221)
    static let initialZoom: Float = 12.5
    /// Zoom used once we center on the real user location.
    static let userZoom: Float = 16

    #if targetEnvironment(simulator)
    /// Simulator fallback when no location is set (Seattle / Mercer Island).
    static let simulatorFallback = CLLocationCoordinate2D(latitude: 47.5707, longitude: -122.2221)
    static let hasSimulatorFallback = true
    #else
    static let simulatorFallback = CLLocationCoordinate2D(latitude: 47.5707, longitude: -122.2221)
    static let hasSimulatorFallback = false   // device: always use real GPS
    #endif
}
