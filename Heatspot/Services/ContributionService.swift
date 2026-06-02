import Foundation
import Supabase

/// Create / stop / extend contributions and RSVP to planned events (Section 9, 11).
@MainActor
protocol ContributionService: AnyObject {
    func createContribution(_ new: NewContribution) async throws -> UUID
    func stopContribution(_ id: UUID) async throws
    func extendContribution(_ id: UUID, byMinutes: Int) async throws
    func toggleInterest(contributionId: UUID) async throws -> Bool
    func myActiveContributions() async throws -> [Contribution]
    func places() async throws -> [Place]
    /// Resolve a typed/searched location to a real place id (reuse nearby or create).
    func findOrCreatePlace(name: String, latitude: Double, longitude: Double) async throws -> UUID
    /// One-tap heat at a place. Returns false if blocked by the 30-min cooldown.
    func addQuickHeat(placeId: UUID, activity: String, latitude: Double, longitude: Double) async throws -> Bool
    /// The signed-in user's heat score + contribution stats.
    func myStats() async throws -> UserStats
}

enum ServiceError: LocalizedError {
    case notConfigured
    var errorDescription: String? { "Backend not connected. Add Supabase keys (see README)." }
}

@MainActor
final class SupabaseContributionService: ContributionService {
    private let service: SupabaseService
    init(service: SupabaseService = .shared) { self.service = service }

    func createContribution(_ new: NewContribution) async throws -> UUID {
        guard let client = service.client else { throw ServiceError.notConfigured }
        return try await client.rpc("create_contribution", params: new).execute().value
    }

    func stopContribution(_ id: UUID) async throws {
        guard let client = service.client else { throw ServiceError.notConfigured }
        try await client.rpc("stop_contribution", params: ["contribution_id": id]).execute()
    }

    func extendContribution(_ id: UUID, byMinutes: Int) async throws {
        guard let client = service.client else { throw ServiceError.notConfigured }
        struct P: Encodable { let contribution_id: UUID; let minutes: Int }
        try await client.rpc("extend_contribution", params: P(contribution_id: id, minutes: byMinutes)).execute()
    }

    func toggleInterest(contributionId: UUID) async throws -> Bool {
        guard let client = service.client else { throw ServiceError.notConfigured }
        return try await client.rpc("toggle_interest", params: ["contribution_id": contributionId])
            .execute().value
    }

    func myActiveContributions() async throws -> [Contribution] {
        guard let client = service.client, let uid = client.auth.currentUser?.id else { return [] }
        let nowISO = ISO8601DateFormatter().string(from: Date())
        return try await client.from("contributions")
            .select()
            .eq("user_id", value: uid)
            .gt("expires_at", value: nowISO)
            .order("start_at", ascending: false)
            .execute().value
    }

    func places() async throws -> [Place] {
        guard let client = service.client else { return [] }
        return try await client.from("places_with_latlon").select().execute().value
    }

    func findOrCreatePlace(name: String, latitude: Double, longitude: Double) async throws -> UUID {
        guard let client = service.client else { throw ServiceError.notConfigured }
        struct P: Encodable { let p_name: String; let p_lat: Double; let p_lon: Double }
        return try await client.rpc("find_or_create_place",
                                    params: P(p_name: name, p_lat: latitude, p_lon: longitude))
            .execute().value
    }

    func addQuickHeat(placeId: UUID, activity: String, latitude: Double, longitude: Double) async throws -> Bool {
        guard let client = service.client else { throw ServiceError.notConfigured }
        struct P: Encodable { let p_place_id: UUID; let p_activity: String; let p_lat: Double; let p_lon: Double }
        return try await client.rpc("add_quick_heat",
                                    params: P(p_place_id: placeId, p_activity: activity,
                                              p_lat: latitude, p_lon: longitude))
            .execute().value
    }

    func myStats() async throws -> UserStats {
        guard let client = service.client else { return .empty }
        // RPC returns a single-row table; decode the first element.
        let rows: [UserStats] = try await client.rpc("get_my_stats").execute().value
        return rows.first ?? .empty
    }
}
