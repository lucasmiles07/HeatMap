import Foundation

/// A time-boxed, place-bucketed, anonymous check-in (Section 7, 8).
/// The client only ever reads full `Contribution` rows for itself or for mutual
/// close friends with `visibility == .closeFriends` (enforced by RLS, Section 8).
/// Public heat comes from `HeatAggregate`, never from these rows.
struct Contribution: Identifiable, Codable, Hashable {
    let id: UUID
    let userId: UUID
    let placeId: UUID
    let kind: ContributionKind
    let activityTags: [String]
    let pulse: Pulse?
    let label: String?
    let startAt: Date
    let expiresAt: Date
    let scheduledAt: Date?
    let lowKey: Bool
    let visibility: Visibility
    let threshold: Int?

    var isActive: Bool { Date() < expiresAt }

    enum CodingKeys: String, CodingKey {
        case id, kind, pulse, label, threshold
        case userId = "user_id"
        case placeId = "place_id"
        case activityTags = "activity_tags"
        case startAt = "start_at"
        case expiresAt = "expires_at"
        case scheduledAt = "scheduled_at"
        case lowKey = "low_key"
        case visibility
    }
}

/// Payload for creating a contribution via the `create_contribution` RPC (Section 9).
struct NewContribution: Codable {
    let placeId: UUID
    let kind: ContributionKind
    let activityTags: [String]
    let label: String?
    let notes: String?             // free-text description
    let durationMinutes: Int?      // for live (now / duration)
    let scheduledAt: Date?         // for planned — any future date & time
    let expectedAttendance: Int?   // organizer's headcount estimate
    let lowKey: Bool
    let visibility: Visibility     // public_anon (public) or close_friends (private)
    let threshold: Int?

    enum CodingKeys: String, CodingKey {
        case kind, label, notes, threshold, visibility
        case placeId = "place_id"
        case activityTags = "activity_tags"
        case durationMinutes = "duration_minutes"
        case scheduledAt = "scheduled_at"
        case expectedAttendance = "expected_attendance"
        case lowKey = "low_key"
    }
}
