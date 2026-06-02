import Foundation
import SwiftUI

@MainActor
final class PlannedViewModel: ObservableObject {
    @Published var events: [PlannedEvent] = []
    @Published var phase: LoadPhase = .idle

    private var heat: HeatService = SupabaseHeatService()
    private var contributions: ContributionService = SupabaseContributionService()
    private var configured = false

    private var bounds: RegionBounds {
        RegionBounds(minLat: 47.30, minLon: -122.50, maxLat: 47.80, maxLon: -121.90)
    }

    func configure(heat: HeatService, contributions: ContributionService) {
        guard !configured else { return }
        self.heat = heat
        self.contributions = contributions
        configured = true
    }

    func load() async {
        if events.isEmpty { phase = .loading }
        do {
            let all = try await heat.fetchPlanned(in: bounds)
            events = all.sorted { $0.scheduledAt < $1.scheduledAt }
            phase = .loaded
        } catch {
            phase = .failed("Couldn't load plans. Pull to retry.")
        }
    }

    func toggleInterest(_ event: PlannedEvent) async {
        // Optimistic update.
        guard let idx = events.firstIndex(of: event) else { return }
        let nowInterested = !event.viewerInterested
        events[idx] = PlannedEvent(
            id: event.id, placeId: event.placeId, placeName: event.placeName,
            latitude: event.latitude, longitude: event.longitude,
            activityTags: event.activityTags, label: event.label,
            scheduledAt: event.scheduledAt,
            interestedCount: event.interestedCount + (nowInterested ? 1 : -1),
            threshold: event.threshold, viewerInterested: nowInterested
        )
        _ = try? await contributions.toggleInterest(contributionId: event.id)
    }
}
