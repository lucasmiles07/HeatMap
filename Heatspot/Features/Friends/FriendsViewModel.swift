import Foundation
import SwiftUI

@MainActor
final class FriendsViewModel: ObservableObject {
    @Published var present: [CloseFriendPresence] = []
    @Published var friends: [Friend] = []
    @Published var requests: [Friend] = []
    @Published var myHandle = ""
    @Published var phase: LoadPhase = .idle
    @Published var actionError: String?
    @Published var addFeedback: String?

    private var service: FriendsService = SupabaseFriendsService()
    private weak var auth: AuthService?

    func configure(friends: FriendsService, auth: AuthService) {
        self.service = friends
        self.auth = auth
        myHandle = auth.currentProfile?.handle ?? ""
    }

    func load() async {
        if friends.isEmpty && requests.isEmpty { phase = .loading }
        do {
            // Run the three reads concurrently.
            async let present = service.closeFriendsPresent()
            async let friends = service.friends()
            async let requests = service.pendingRequests()
            self.present = try await present
            self.friends = try await friends
            self.requests = try await requests
            phase = .loaded
        } catch {
            phase = .failed("Couldn't load friends. Pull to retry.")
        }
    }

    func sendRequest(to handle: String) async {
        let clean = handle.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "@", with: "").lowercased()
        guard !clean.isEmpty else { return }
        guard clean != myHandle else { addFeedback = "That's your own handle 🙂"; return }
        do {
            try await service.sendRequest(toHandle: clean)
            addFeedback = "Request sent to @\(clean)"
        } catch {
            addFeedback = "No user found with handle @\(clean)"
        }
    }

    func accept(_ friend: Friend) async {
        do { try await service.accept(friendId: friend.id); await load() }
        catch { actionError = "Couldn't accept request." }
    }

    func remove(_ friend: Friend) async {
        do { try await service.remove(friendId: friend.id); await load() }
        catch { actionError = "Couldn't remove friend." }
    }
}

/// Small shared phase enum for list screens (drives loading/empty/error UI).
enum LoadPhase: Equatable {
    case idle, loading, loaded
    case failed(String)
}
