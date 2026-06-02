import Foundation
import CoreLocation
#if canImport(GoogleMaps)
import GoogleMaps
#endif

/// Drives the `GMSMapView` camera from SwiftUI controls (zoom buttons, recenter).
/// `GoogleMapView` hands it the live map reference; the overlay buttons call these.
@MainActor
final class MapController: ObservableObject {
    /// The user's real GPS location (set by MapView when CoreLocation provides it). The
    /// recenter button returns here — never to a hardcoded place.
    var userLocation: CLLocationCoordinate2D?
    /// Called when recenter is tapped but we have no location yet (so MapView can request it).
    var onRecenterWithoutLocation: (() -> Void)?

    #if canImport(GoogleMaps)
    weak var mapView: GMSMapView?

    func zoomIn()  { animateZoom(by: 1) }
    func zoomOut() { animateZoom(by: -1) }

    func recenter() {
        if let loc = userLocation {
            mapView?.animate(to: GMSCameraPosition(target: loc, zoom: MapDefaults.userZoom))
        } else {
            onRecenterWithoutLocation?()
        }
    }

    /// Animate to a specific place (used after Create → "View it").
    func focus(_ req: MapFocus) {
        mapView?.animate(to: GMSCameraPosition(target: req.coordinate, zoom: req.zoom))
    }

    private func animateZoom(by delta: Float) {
        guard let map = mapView else { return }
        let target = min(20, max(3, map.camera.zoom + delta))
        map.animate(toZoom: target)
    }
    #else
    func zoomIn() {}
    func zoomOut() {}
    func recenter() {}
    func focus(_ req: MapFocus) {}
    #endif
}
