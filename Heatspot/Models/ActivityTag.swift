import Foundation

/// Anonymous activity tags attached to contributions (Sections 1, 5, 7).
/// Designed as an open extension point so new activities are easy to add later
/// (Section 18) without touching call sites.
enum ActivityTag: String, Codable, CaseIterable, Identifiable, Hashable {
    case pickup
    case shooting
    case sixVsix = "6v6"
    case wallBall = "wall_ball"
    case goalie
    case speedWork = "speed_work"
    case lifting
    case needOneMore = "need_one_more"

    var id: String { rawValue }

    /// Human label shown on chips and pills.
    var label: String {
        switch self {
        case .pickup: return "Pickup"
        case .shooting: return "Shooting"
        case .sixVsix: return "6v6"
        case .wallBall: return "Wall ball"
        case .goalie: return "Goalie"
        case .speedWork: return "Speed work"
        case .lifting: return "Lifting"
        case .needOneMore: return "Need one more"
        }
    }
}

/// Lightweight one-tap status (Section 7). Expires quickly server-side.
enum Pulse: String, Codable, CaseIterable, Identifiable, Hashable {
    case packed
    case dead
    case pullingUp = "pulling_up"
    case startingIn15 = "starting_in_15"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .packed: return "Packed"
        case .dead: return "Dead"
        case .pullingUp: return "Pulling up"
        case .startingIn15: return "Starting in 15"
        }
    }
}

/// Who may see a contribution by name (Section 4, 8).
enum Visibility: String, Codable, Hashable {
    case publicAnon = "public_anon"   // counts toward public heat, never named
    case closeFriends = "close_friends" // named to mutual close friends only
    case hidden                         // counts toward heat, never named to anyone
}

enum ContributionKind: String, Codable, Hashable {
    case live
    case planned
}
