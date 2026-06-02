import Foundation

/// Interests a user can pick during profile setup (kept lightweight — profiles are not
/// the focus; this just helps surface relevant activity later). Open for extension.
enum Interest: String, Codable, CaseIterable, Identifiable, Hashable {
    case lacrosse, basketball, football, soccer, pickup, lifting, running
    case studying, food, gaming, music, hiking

    var id: String { rawValue }

    var label: String {
        switch self {
        case .lacrosse: return "Lacrosse"
        case .basketball: return "Basketball"
        case .football: return "Football"
        case .soccer: return "Soccer"
        case .pickup: return "Pickup sports"
        case .lifting: return "Lifting"
        case .running: return "Running"
        case .studying: return "Studying"
        case .food: return "Food"
        case .gaming: return "Gaming"
        case .music: return "Music"
        case .hiking: return "Hiking"
        }
    }

    var emoji: String {
        switch self {
        case .lacrosse: return "🥍"
        case .basketball: return "🏀"
        case .football: return "🏈"
        case .soccer: return "⚽️"
        case .pickup: return "🤾"
        case .lifting: return "🏋️"
        case .running: return "🏃"
        case .studying: return "📚"
        case .food: return "🍔"
        case .gaming: return "🎮"
        case .music: return "🎧"
        case .hiking: return "🥾"
        }
    }
}

/// Whether a user mainly wants to join activities, host them, or both.
enum HostIntent: String, Codable, CaseIterable, Identifiable, Hashable {
    case join, host, both

    var id: String { rawValue }

    var label: String {
        switch self {
        case .join: return "Join activities"
        case .host: return "Host activities"
        case .both: return "Both"
        }
    }

    var emoji: String {
        switch self {
        case .join: return "🙌"
        case .host: return "📣"
        case .both: return "🔁"
        }
    }
}
