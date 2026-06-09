import Foundation
#if canImport(GoogleMaps)
import GoogleMaps
#endif
#if canImport(GooglePlaces)
import GooglePlaces
#endif

/// Guarantees the Google API key is provided to BOTH the Maps and Places SDKs exactly once,
/// before any map/autocomplete is used. Called from `HeatspotApp.init` and
/// `GoogleMapView.makeUIView` so ordering can never be wrong (Section 12/14).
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
        #if canImport(GooglePlaces)
        GMSPlacesClient.provideAPIKey(key)   // same key powers Places Autocomplete
        #endif
        didProvideKey = true
        #if DEBUG
        print("🗺️ Google Maps + Places key provided (Maps SDK \(GMSServices.sdkVersion())).")
        #endif
        return true
        #else
        return false
        #endif
    }
}
