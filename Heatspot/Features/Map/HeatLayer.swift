import Foundation
import CoreLocation
#if canImport(GoogleMaps)
import GoogleMaps
import GoogleMapsUtils

/// Manages the two distinct heatmap tile layers (Section 5, 12):
///   • live    → warm orange → hot red gradient
///   • planned → cyan → blue gradient
/// Live and planned are separate `GMUHeatmapTileLayer`s so they read as distinct colors.
/// Each place is rendered as a small *cloud* of jittered points (not a single dot) so the
/// blobs read large and organic, matching the blurred dot-cloud look in the mockup.
final class HeatLayerManager {
    private let liveLayer = GMUHeatmapTileLayer()
    private let plannedLayer = GMUHeatmapTileLayer()
    private weak var map: GMSMapView?

    init() {
        configureGradients()
    }

    func attach(to map: GMSMapView) {
        self.map = map
        liveLayer.map = map
        plannedLayer.map = map
    }

    private func configureGradients() {
        // Live = light red (happening now). Transparent → light red → deep red. No orange.
        let liveColors = [
            UIColor(red: 1.00, green: 0.30, blue: 0.33, alpha: 0.00), // transparent light red
            UIColor(red: 1.00, green: 0.40, blue: 0.44, alpha: 0.55), // light red
            UIColor(red: 1.00, green: 0.30, blue: 0.33, alpha: 0.88), // #FF4D55
            UIColor(red: 0.85, green: 0.13, blue: 0.20, alpha: 1.00)  // deep red core
        ]
        liveLayer.gradient = GMUGradient(
            colors: liveColors,
            // Red arrives earlier (0.6) so busy spots show an obvious hot core, not just orange.
            startPoints: [0.0, 0.15, 0.40, 0.70].map { NSNumber(value: $0) },
            colorMapSize: 256
        )
        // NOTE: GoogleMapsUtils clamps radius to ≤ 50px — blob size is driven by the
        // point cloud's geographic spread (below), not this value.
        liveLayer.radius = 50
        liveLayer.opacity = 0.92
        liveLayer.minimumZoomIntensity = 1
        liveLayer.maximumZoomIntensity = 20

        // Planned = blue (#3E8EF7). Transparent → soft blue → blue.
        let plannedColors = [
            UIColor(red: 0.24, green: 0.56, blue: 0.97, alpha: 0.00),
            UIColor(red: 0.55, green: 0.74, blue: 0.99, alpha: 0.55),
            UIColor(red: 0.24, green: 0.56, blue: 0.97, alpha: 0.95)
        ]
        plannedLayer.gradient = GMUGradient(
            colors: plannedColors,
            startPoints: [0.0, 0.4, 1.0].map { NSNumber(value: $0) },
            colorMapSize: 256
        )
        plannedLayer.radius = 50
        plannedLayer.opacity = 0.80
        plannedLayer.minimumZoomIntensity = 1
        plannedLayer.maximumZoomIntensity = 20
    }

    /// Update live heat. Only K-anonymous aggregates should reach here (Section 4/12).
    func setLive(_ aggregates: [HeatAggregate]) {
        var points: [GMUWeightedLatLng] = []
        for agg in aggregates where agg.meetsKAnonymity {
            // Blob starts SMALL for 1 person and expands/intensifies as the crowd grows
            // (Section 5/12): ~120m radius for a solo spot up to ~350m for 10+.
            let n = max(1, agg.liveCount)
            let spread = 110.0 + Double(min(n, 10)) * 24.0
            let cloudCount = max(16, n * 12)
            let baseWeight = Float(max(0.16, agg.intensity)) * 3.0
            points.append(contentsOf: cloud(around: agg.coordinate,
                                            seed: agg.placeId.hashValue,
                                            count: cloudCount,
                                            spreadMeters: spread,
                                            weight: baseWeight))
        }
        liveLayer.weightedData = points
        liveLayer.clearTileCache()
    }

    /// Update planned heat from planned events (weighted by interest).
    func setPlanned(_ events: [PlannedEvent]) {
        var points: [GMUWeightedLatLng] = []
        for e in events {
            let cloudCount = max(32, e.interestedCount * 4)
            points.append(contentsOf: cloud(around: e.coordinate,
                                            seed: e.id.hashValue,
                                            count: cloudCount,
                                            spreadMeters: 280,
                                            weight: Float(max(1, e.interestedCount)) * 0.8))
        }
        plannedLayer.weightedData = points
        plannedLayer.clearTileCache()
    }

    func setVisible(live: Bool, planned: Bool) {
        liveLayer.map = live ? map : nil
        plannedLayer.map = planned ? map : nil
    }

    // MARK: - Helpers

    /// A deterministic scatter of weighted points around a center, normally distributed
    /// toward the middle so the blob has a hot core and soft edges.
    private func cloud(around center: CLLocationCoordinate2D, seed: Int, count: Int,
                       spreadMeters: Double, weight: Float) -> [GMUWeightedLatLng] {
        var rng = SeededGenerator(seed: UInt64(bitPattern: Int64(seed)))
        let metersPerDegLat = 111_320.0
        let metersPerDegLon = 111_320.0 * cos(center.latitude * .pi / 180)
        var result: [GMUWeightedLatLng] = []
        // One modest center anchor. The bold red core comes from the *density* of the
        // center-biased cloud below (overlapping kernels), not from a single hot spike —
        // a spike would inflate the global max and make the rest look faint.
        result.append(GMUWeightedLatLng(coordinate: center, intensity: weight))
        for _ in 0..<count {
            // Bias toward center: average of two uniforms ≈ triangular distribution.
            let r = (Double.random(in: 0...1, using: &rng) + Double.random(in: 0...1, using: &rng)) / 2
            let theta = Double.random(in: 0...(2 * .pi), using: &rng)
            let dist = r * spreadMeters
            let dLat = (dist * sin(theta)) / metersPerDegLat
            let dLon = (dist * cos(theta)) / metersPerDegLon
            let coord = CLLocationCoordinate2D(latitude: center.latitude + dLat,
                                               longitude: center.longitude + dLon)
            result.append(GMUWeightedLatLng(coordinate: coord, intensity: weight))
        }
        return result
    }
}

/// Tiny deterministic RNG so heat clouds are stable between refreshes (no flicker).
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}
#endif
