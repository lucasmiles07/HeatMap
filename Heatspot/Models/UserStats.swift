import Foundation

/// Heat score + contribution stats (returned by the `get_my_stats` RPC).
struct UserStats: Codable, Hashable {
    var heatScore: Int
    var heatContributed: Int
    var spotsVisited: Int
    var eventsCreated: Int
    var plannedJoins: Int

    static let empty = UserStats(heatScore: 0, heatContributed: 0, spotsVisited: 0,
                                 eventsCreated: 0, plannedJoins: 0)

    enum CodingKeys: String, CodingKey {
        case heatScore = "heat_score"
        case heatContributed = "heat_contributed"
        case spotsVisited = "spots_visited"
        case eventsCreated = "events_created"
        case plannedJoins = "planned_joins"
    }
}
