import Foundation
import Supabase

/// Friendships + the close-friends-present overlay (Section 8, 11). The overlay is the
/// only place a name appears, under all Section 4 conditions (enforced server-side).
@MainActor
protocol FriendsService: AnyObject {
    func closeFriendsPresent() async throws -> [CloseFriendPresence]
    func friends() async throws -> [Friend]
    func pendingRequests() async throws -> [Friend]
    func sendRequest(toHandle handle: String) async throws
    func accept(friendId: UUID) async throws
    func remove(friendId: UUID) async throws
}

@MainActor
final class SupabaseFriendsService: FriendsService {
    private let service: SupabaseService
    init(service: SupabaseService = .shared) { self.service = service }

    func closeFriendsPresent() async throws -> [CloseFriendPresence] {
        guard let client = service.client else { return [] }
        return try await client.rpc("get_close_friends_present").execute().value
    }
    func friends() async throws -> [Friend] {
        guard let client = service.client else { return [] }
        return try await client.rpc("get_accepted_friends").execute().value
    }
    func pendingRequests() async throws -> [Friend] {
        guard let client = service.client else { return [] }
        return try await client.rpc("get_pending_requests").execute().value
    }
    func sendRequest(toHandle handle: String) async throws {
        guard let client = service.client else { throw ServiceError.notConfigured }
        try await client.rpc("send_friend_request", params: ["target_handle": handle]).execute()
    }
    func accept(friendId: UUID) async throws {
        guard let client = service.client else { throw ServiceError.notConfigured }
        try await client.rpc("accept_friend", params: ["requester_id": friendId]).execute()
    }
    func remove(friendId: UUID) async throws {
        guard let client = service.client else { throw ServiceError.notConfigured }
        try await client.rpc("remove_friend", params: ["other_id": friendId]).execute()
    }
}
