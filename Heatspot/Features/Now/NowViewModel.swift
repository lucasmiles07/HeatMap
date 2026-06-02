import Foundation
import SwiftUI

@MainActor
final class NowViewModel: ObservableObject {
    @Published var places: [HeatAggregate] = []
    @Published var phase: LoadPhase = .idle

    private var heat: HeatService = SupabaseHeatService()
    private var configured = false

    private var bounds: RegionBounds {
        RegionBounds(minLat: 47.30, minLon: -122.50, maxLat: 47.80, maxLon: -121.90)
    }

    func configure(heat: HeatService) {
        guard !configured else { return }
        self.heat = heat
        configured = true
    }

    func load() async {
        if places.isEmpty { phase = .loading }
        do {
            let all = try await heat.fetchHeat(in: bounds)
            // Sorted by heat; only K-anonymous places (Section 4).
            places = all.filter { $0.meetsKAnonymity }.sorted { $0.liveCount > $1.liveCount }
            phase = .loaded
        } catch {
            phase = .failed("Couldn't load activity. Pull to retry.")
        }
    }

    /// Coarse human label for intensity ("packed" / "active" / "medium").
    func heatLabel(for agg: HeatAggregate) -> String {
        switch agg.intensity {
        case 0.75...: return "packed"
        case 0.45..<0.75: return "active"
        default: return "medium"
        }
    }
}
