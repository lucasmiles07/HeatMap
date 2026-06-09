import Foundation
import CoreLocation
import UIKit
#if canImport(GoogleMaps)
import GoogleMaps

/// Renders heat as a soft **radiating** spot per place using stacked `GMSCircle`s (the most
/// reliable Google Maps overlay) — not a scattered point-cloud. Concentric translucent
/// rings fade from a stronger core to a soft edge.
///   • Few people  → small, light red.
///   • Many people → larger (capped) and darker red.
/// Planned = blue. (`GMSCircle` always renders and scales correctly with zoom.)
final class HeatLayerManager {
    private weak var map: GMSMapView?
    private var liveCircles: [GMSCircle] = []
    private var plannedCircles: [GMSCircle] = []
    private var liveVisible = true
    private var plannedVisible = true

    // Concentric ring fractions (of the outer radius) and their fill alphas (outer→inner).
    private let ringFractions: [Double] = [1.00, 0.80, 0.62, 0.46, 0.32, 0.20]
    private let ringAlphas: [CGFloat]   = [0.08, 0.12, 0.16, 0.22, 0.28, 0.34]

    func attach(to map: GMSMapView) { self.map = map }

    /// Update live heat. Only K-anonymous aggregates reach here (Section 4/12), plus the
    /// user's own sub-K spots (force-rendered so a solo "Heat" tap is visible to its owner).
    func setLive(_ aggregates: [HeatAggregate]) {
        liveCircles.forEach { $0.map = nil }
        liveCircles = aggregates
            .filter { $0.meetsKAnonymity }
            .flatMap { agg -> [GMSCircle] in
                let count = max(1, agg.liveCount)
                return rings(at: agg.coordinate, radiusM: liveRadius(for: count),
                             color: liveColor(for: count), zBase: 200)
            }
        applyLive()
    }

    func setPlanned(_ events: [PlannedEvent]) {
        plannedCircles.forEach { $0.map = nil }
        let blue = UIColor(red: 0.24, green: 0.56, blue: 0.97, alpha: 1)
        plannedCircles = events.flatMap { event -> [GMSCircle] in
            rings(at: event.coordinate, radiusM: plannedRadius(for: event.interestedCount),
                  color: blue, zBase: 150)
        }
        applyPlanned()
    }

    func setVisible(live: Bool, planned: Bool) {
        liveVisible = live
        plannedVisible = planned
        applyLive()
        applyPlanned()
    }

    private func applyLive() { liveCircles.forEach { $0.map = liveVisible ? map : nil } }
    private func applyPlanned() { plannedCircles.forEach { $0.map = plannedVisible ? map : nil } }

    // MARK: - Crowd → size + color

    /// Small for a few, larger but capped for a crowd. 1 ≈ 65 m … 10+ ≈ 210 m.
    private func liveRadius(for count: Int) -> Double { 50 + Double(min(count, 10)) * 16 }
    private func plannedRadius(for interested: Int) -> Double { 55 + Double(min(interested, 10)) * 12 }

    /// Light red (#FF8C93) for a few → deep red (#C7192A) for many.
    private func liveColor(for count: Int) -> UIColor {
        let t = CGFloat(min(max(count, 1), 10) - 1) / 9.0
        return UIColor(red: lerp(1.00, 0.78, t), green: lerp(0.55, 0.10, t),
                       blue: lerp(0.58, 0.16, t), alpha: 1)
    }
    private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }

    // MARK: - Build the stacked rings

    private func rings(at coord: CLLocationCoordinate2D, radiusM: Double,
                       color: UIColor, zBase: Int32) -> [GMSCircle] {
        zip(ringFractions, ringAlphas).enumerated().map { idx, pair in
            let (frac, alpha) = pair
            let circle = GMSCircle(position: coord, radius: max(8, radiusM * frac))
            circle.fillColor = color.withAlphaComponent(alpha)
            circle.strokeColor = .clear
            circle.strokeWidth = 0
            circle.zIndex = zBase + Int32(idx)
            circle.isTappable = false   // taps fall through to the map (place resolution)
            return circle
        }
    }
}
#endif
