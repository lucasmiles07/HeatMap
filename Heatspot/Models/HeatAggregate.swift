import Foundation
import CoreLocation

/// Public, k-anonymized per-place heat (Section 8 `place_heat`). This is the ONLY
/// heat shape the client gets for places — it carries no user ids and no precise
/// coordinates, just safe aggregates. Returned by the `get_place_heat` RPC, which
/// already drops places below K (Section 4 defense-in-depth; we also re-check here).
struct HeatAggregate: Identifiable, Codable, Hashable {
    let placeId: UUID
    let placeName: String
    let latitude: Double
    let longitude: Double
    /// Distinct active live contributors. Only meaningful at/above K.
    let liveCount: Int
    let plannedCount: Int
    /// 0...1 normalized intensity used to weight heatmap points.
    let intensity: Double
    let dominantTags: [String]
    /// True only when liveCount >= K (server-computed). The client must not render
    /// public heat/pills when this is false.
    let meetsKAnonymity: Bool

    var id: UUID { placeId }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// The dominant tag rendered on the live pill, if any.
    var pillLabel: String? {
        guard meetsKAnonymity else { return nil }
        return dominantTags.first.map { Activity.label($0) }
    }

    enum CodingKeys: String, CodingKey {
        case placeId = "place_id"
        case placeName = "place_name"
        case latitude, longitude, intensity
        case liveCount = "live_count"
        case plannedCount = "planned_count"
        case dominantTags = "dominant_tags"
        case meetsKAnonymity = "meets_k_anonymity"
    }
}
