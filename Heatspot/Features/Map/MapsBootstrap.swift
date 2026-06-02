import Foundation
#if canImport(GoogleMaps)
import GoogleMaps
#endif

/// Guarantees `GMSServices.provideAPIKey` runs exactly once, before any `GMSMapView`
/// is created. Called from both `HeatspotApp.init` (early) and `GoogleMapView.makeUIView`
/// (defensive) so ordering can never be wrong (Section 12/14).
enum MapsBootstrap {
    private static var didProvideKey = false

    @discardableResult
    static func ensureKey() -> Bool {
        #if canImport(GoogleMaps)
        guard !didProvideKey else { return true }
        guard let key = AppEnvironment.googleMapsAPIKey else {
            print("⚠️ GOOGLE_MAPS_API_KEY missing — map will show a setup placeholder. See README.")
            return false
        }
        GMSServices.provideAPIKey(key)
        didProvideKey = true
        #if DEBUG
        print("🗺️ GMSServices key provided (SDK \(GMSServices.sdkVersion())).")
        #endif
        return true
        #else
        return false
        #endif
    }
}
