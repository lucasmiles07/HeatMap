import Foundation
import CoreLocation
import Supabase

/// Visible-region bounding box used to scope queries/subscriptions (Section 9).
struct RegionBounds: Equatable {
    let minLat, minLon, maxLat, maxLon: Double

    func contains(_ c: CLLocationCoordinate2D) -> Bool {
        c.latitude >= minLat && c.latitude <= maxLat &&
        c.longitude >= minLon && c.longitude <= maxLon
    }
}

/// Fetches and subscribes to k-anonymized place heat (Section 11). `@MainActor` because
/// all consumers (view models) are main-isolated.
@MainActor
protocol HeatService: AnyObject {
    func fetchHeat(in bounds: RegionBounds) async throws -> [HeatAggregate]
    func fetchPlanned(in bounds: RegionBounds) async throws -> [PlannedEvent]
    /// Realtime stream of heat refreshes for the region (Section 9).
    func heatUpdates(in bounds: RegionBounds) -> AsyncStream<Void>
}

@MainActor
final class SupabaseHeatService: HeatService {
    private let service: SupabaseService
    init(service: SupabaseService = .shared) { self.service = service }

    func fetchHeat(in bounds: RegionBounds) async throws -> [HeatAggregate] {
        guard let client = service.client else { return [] }
        // `get_place_heat` applies K-anonymity server-side (Section 8).
        let rows: [HeatAggregate] = try await client
            .rpc("get_place_heat", params: bbox(bounds))
            .execute().value
        return rows.filter { $0.meetsKAnonymity } // defense in depth (Section 12)
    }

    func fetchPlanned(in bounds: RegionBounds) async throws -> [PlannedEvent] {
        guard let client = service.client else { return [] }
        return try await client
            .rpc("get_planned", params: bbox(bounds))
            .execute().value
    }

    /// Subscribes to changes on contributions + interests and emits a tick so the caller
    /// re-fetches aggregates. Coarse but correct for MVP volumes (Section 9).
    func heatUpdates(in bounds: RegionBounds) -> AsyncStream<Void> {
        AsyncStream { continuation in
            guard let client = service.client else { continuation.finish(); return }
            let task = Task {
                // Subscribe to the public `activity_pulse` row (RLS-safe), which a trigger
                // bumps on any contribution/interest change → cross-user realtime.
                let channel = client.channel("public:activity_pulse")
                let pulse = channel.postgresChange(
                    AnyAction.self, schema: "public", table: "activity_pulse")
                await channel.subscribe()
                continuation.yield(()) // initial load
                for await _ in pulse { continuation.yield(()) }
                await channel.unsubscribe()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func bbox(_ b: RegionBounds) -> [String: Double] {
        ["min_lat": b.minLat, "min_lon": b.minLon, "max_lat": b.maxLat, "max_lon": b.maxLon]
    }
}
