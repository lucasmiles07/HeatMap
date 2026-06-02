import Foundation

enum FriendshipStatus: String, Codable, Hashable {
    case pending, accepted, blocked
}

/// A directed friendship row (Section 8). Mutual close-friendship = accepted both ways.
struct Friendship: Identifiable, Codable, Hashable {
    let id: UUID
    let userId: UUID
    let friendId: UUID
    let status: FriendshipStatus

    enum CodingKeys: String, CodingKey {
        case id, status
        case userId = "user_id"
        case friendId = "friend_id"
    }
}

/// Lightweight friend row for the Friends list (matches the columns returned by
/// `get_accepted_friends` / `get_pending_requests` — not the full Profile).
struct Friend: Identifiable, Codable, Hashable {
    let id: UUID
    let handle: String
    let displayName: String
    let avatarURL: String?

    enum CodingKeys: String, CodingKey {
        case id, handle
        case displayName = "display_name"
        case avatarURL = "avatar_url"
    }
}

/// A close friend currently present in the heat, named place-level (Section 4, 7).
/// Returned ONLY by `get_close_friends_present()` under all Section 4 conditions.
struct CloseFriendPresence: Identifiable, Codable, Hashable {
    let friendId: UUID
    let displayName: String
    let placeId: UUID
    let placeName: String

    var id: UUID { friendId }

    enum CodingKeys: String, CodingKey {
        case friendId = "friend_id"
        case displayName = "display_name"
        case placeId = "place_id"
        case placeName = "place_name"
    }
}
