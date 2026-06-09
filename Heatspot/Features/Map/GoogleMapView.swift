import SwiftUI
import CoreLocation
#if canImport(GoogleMaps)
import GoogleMaps

/// SwiftUI wrapper around `GMSMapView` (Section 11, 12). Owns the two heatmap layers,
/// pill markers, create-radius rings, and applies the custom light/dark style JSON.
struct GoogleMapView: UIViewRepresentable {
    let center: CLLocationCoordinate2D
    var liveHeat: [HeatAggregate] = []
    var planned: [PlannedEvent] = []
    var showLive: Bool = true
    var showPlanned: Bool = true
    /// Show the system blue "you are here" dot when location is authorized + allowed.
    var showUserLocation: Bool = false
    /// When set, draws concentric reach rings (Create flow, Section 5/12).
    var createLocation: CLLocationCoordinate2D? = nil
    var createRadiusM: Double = 200
    var colorScheme: ColorScheme = .light
    /// Camera controller for the zoom / recenter buttons (optional).
    var controller: MapController? = nil
    var onTapPlace: (UUID) -> Void = { _ in }
    var onTapPlanned: (UUID) -> Void = { _ in }
    /// Any tap on the map surface (incl. a heat blob) → resolve nearest place.
    var onTapCoordinate: (CLLocationCoordinate2D) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> GMSMapView {
        // The API key MUST be provided before the first GMSMapView is created, or the
        // SDK renders blank tiles. Idempotent — safe even though App.init also calls it.
        MapsBootstrap.ensureKey()

        let options = GMSMapViewOptions()
        // Initial camera only; real users are recentered on GPS as soon as it arrives.
        options.camera = GMSCameraPosition(target: center, zoom: MapDefaults.initialZoom)
        // Give it a non-zero starting frame; SwiftUI then sizes it via Auto Layout.
        options.frame = UIScreen.main.bounds
        let map = GMSMapView(options: options)
        // Fill the representable container and never let a white layer hide tiles.
        map.translatesAutoresizingMaskIntoConstraints = true
        map.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        map.backgroundColor = .clear
        map.isOpaque = false

        map.delegate = context.coordinator

        // Interaction: pinch-zoom, pan, and double-tap zoom on; tilt/rotate off to keep
        // the map simple and beginner-proof (no accidental 3D spin).
        map.settings.scrollGestures = true
        map.settings.zoomGestures = true      // includes double-tap & two-finger zoom
        map.settings.tiltGestures = false
        map.settings.rotateGestures = false
        map.settings.compassButton = false
        map.settings.myLocationButton = false
        map.isMyLocationEnabled = false // never show a precise self-dot publicly (Section 4)

        context.coordinator.bind(map)
        controller?.mapView = map          // let the zoom/recenter buttons drive the camera
        context.coordinator.heat.attach(to: map)
        applyStyle(to: map)
        return map
    }

    func updateUIView(_ map: GMSMapView, context: Context) {
        let c = context.coordinator
        // Only do work when something actually changed — frequent no-op updates (location
        // ticks, toasts) must never interrupt pinch/drag/zoom gestures.
        if c.styledScheme != colorScheme {
            c.styledScheme = colorScheme
            applyStyle(to: map)
        }
        if c.lastShowUser != showUserLocation {
            c.lastShowUser = showUserLocation
            map.isMyLocationEnabled = showUserLocation
        }
        c.heat.setVisible(live: showLive, planned: showPlanned)

        let liveChanged = c.lastLive != liveHeat
        let plannedChanged = c.lastPlanned != planned
        if liveChanged { c.lastLive = liveHeat; c.heat.setLive(liveHeat) }
        if plannedChanged { c.lastPlanned = planned; c.heat.setPlanned(planned) }
        if liveChanged || plannedChanged { c.refreshPills(live: liveHeat, planned: planned) }

        c.refreshCreateRings(at: createLocation, radiusM: createRadiusM)
    }

    private func applyStyle(to map: GMSMapView) {
        let name = colorScheme == .dark ? "MapStyle+dark" : "MapStyle+light"
        if let url = Bundle.main.url(forResource: name, withExtension: "json") {
            map.mapStyle = try? GMSMapStyle(contentsOfFileURL: url)
        }
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, GMSMapViewDelegate {
        let parent: GoogleMapView
        let heat = HeatLayerManager()
        private var pillMarkers: [GMSMarker] = []
        private var ringOverlays: [GMSCircle] = []
        // Change-tracking so updateUIView is a no-op when nothing changed.
        var styledScheme: ColorScheme?
        var lastShowUser: Bool?
        var lastLive: [HeatAggregate] = []
        var lastPlanned: [PlannedEvent] = []
        // Tag/label pills are hidden below this zoom (heat circles always stay visible).
        // The pills are GMSMarkers, so they're already a fixed screen size at any zoom.
        private let pillMinZoom: Float = 13
        private var pillsVisible = true

        init(_ parent: GoogleMapView) { self.parent = parent }

        /// Cap visible pills to avoid clutter; prioritize busiest live + most-interested planned.
        func refreshPills(live: [HeatAggregate], planned: [PlannedEvent]) {
            pillMarkers.forEach { $0.map = nil }
            pillMarkers.removeAll()

            let maxPills = 8
            let liveMarkers = live
                .filter { $0.meetsKAnonymity }
                .sorted { $0.liveCount > $1.liveCount }
                .prefix(maxPills)
                .compactMap { PillMarker.live(for: $0) }

            let plannedMarkers = planned
                .sorted { $0.interestedCount > $1.interestedCount }
                .prefix(maxPills)
                .map { PillMarker.planned(for: $0) }

            pillMarkers = liveMarkers + plannedMarkers
            // Respect the current zoom: only show labels when zoomed in enough.
            if let z = mapView?.camera.zoom { pillsVisible = z >= pillMinZoom }
            applyPillVisibility()
        }

        /// Show/hide all label pills (live + planned) without touching the heat circles.
        private func applyPillVisibility() {
            pillMarkers.forEach { $0.map = pillsVisible ? mapView : nil }
        }

        func refreshCreateRings(at coordinate: CLLocationCoordinate2D?, radiusM: Double) {
            ringOverlays.forEach { $0.map = nil }
            ringOverlays.removeAll()
            guard let coordinate else { return }
            // Three concentric rings like the mockup.
            for (i, factor) in [0.5, 0.8, 1.0].enumerated() {
                let circle = GMSCircle(position: coordinate, radius: radiusM * factor)
                circle.fillColor = UIColor(red: 1, green: 0.42, blue: 0.29,
                                           alpha: i == 2 ? 0.06 : 0.10)
                circle.strokeColor = UIColor(red: 1, green: 0.42, blue: 0.29, alpha: 0.35)
                circle.strokeWidth = 1
                circle.map = mapView
                ringOverlays.append(circle)
            }
        }

        // Map reference, bound in makeUIView so markers/rings attach on first render.
        private weak var mapRef: GMSMapView?
        private var mapView: GMSMapView? { mapRef }
        func bind(_ map: GMSMapView) { mapRef = map }

        // Toggle label pills as the user zooms — hidden when zoomed out, back when zoomed in.
        // Fires continuously during pinch so it feels immediate; heat circles are untouched.
        func mapView(_ mapView: GMSMapView, didChange position: GMSCameraPosition) {
            let shouldShow = position.zoom >= pillMinZoom
            if shouldShow != pillsVisible {
                pillsVisible = shouldShow
                applyPillVisibility()
            }
        }

        func mapView(_ mapView: GMSMapView, didTap marker: GMSMarker) -> Bool {
            switch marker.userData as? PillMarker.MarkerPayload {
            case .place(let id): parent.onTapPlace(id)
            case .planned(let id): parent.onTapPlanned(id)
            case .none: break
            }
            return true
        }

        // A tap anywhere on the map (including over a heat blob, which isn't a marker)
        // resolves to the nearest place — so no tap ever goes unanswered.
        func mapView(_ mapView: GMSMapView, didTapAt coordinate: CLLocationCoordinate2D) {
            parent.onTapCoordinate(coordinate)
        }
    }
}
#endif
