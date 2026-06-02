import Foundation
import CoreLocation

enum PlaceType: String, Codable, CaseIterable, Hashable {
    case field, park, gym, court, beach, other
}

/// A real-world place that heat buckets to (Section 8).
struct Place: Identifiable, Codable, Hashable {
    let id: UUID
    let name: String
    let type: PlaceType
    let latitude: Double
    let longitude: Double
    let radiusM: Double
    let region: String?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    enum CodingKeys: String, CodingKey {
        case id, name, type, region
        case latitude, longitude
        case radiusM = "radius_m"
    }
}
