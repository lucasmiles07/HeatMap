import SwiftUI
#if canImport(GoogleMaps)
import GoogleMaps
#endif

@main
struct HeatspotApp: App {
    @StateObject private var services = ServiceContainer()
    @StateObject private var router = AppRouter()

    init() {
        // Provide the Google Maps API key from Secrets (Section 14) before any map view
        // exists. Idempotent; also re-checked in GoogleMapView.makeUIView.
        MapsBootstrap.ensureKey()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(services)
                .environmentObject(router)
        }
    }
}
