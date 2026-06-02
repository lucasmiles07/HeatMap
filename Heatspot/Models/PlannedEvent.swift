import Foundation
import CoreLocation

/// A planned (blue) session shown in the Planned tab (Section 6, 7).
/// This is a read model returned by the `get_planned` RPC: it's a planned
/// contribution joined with its place and interest count, but exposes no user ids.
struct PlannedEvent: Identifiable, Codable, Hashable {
    let id: UUID                 // contribution id
    let placeId: UUID
    let placeName: String
    let latitude: Double
    let longitude: Double
    let activityTags: [String]   // free-form (Section 18); use Activity.label(_:) to display
    let label: String?
    let scheduledAt: Date
    let interestedCount: Int
    let threshold: Int?
    /// Whether the current user has tapped Interested (set per-request by the RPC).
    let viewerInterested: Bool

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Progress toward the interest threshold, 0...1 (nil if no threshold).
    var thresholdProgress: Double? {
        guard let threshold, threshold > 0 else { return nil }
        return min(1, Double(interestedCount) / Double(threshold))
    }

    var primaryTagLabel: String {
        activityTags.first.map(Activity.label) ?? "Session"
    }

    enum CodingKeys: String, CodingKey {
        case id, label, threshold
        case placeId = "place_id"
        case placeName = "place_name"
        case latitude, longitude
        case activityTags = "activity_tags"
        case scheduledAt = "scheduled_at"
        case interestedCount = "interested_count"
        case viewerInterested = "viewer_interested"
    }
}
