import Foundation
import SwiftUI

@MainActor
final class YouViewModel: ObservableObject {
    @Published var profile: Profile?
    @Published var stats: UserStats = .empty
    @Published var activeContributions: [Contribution] = []

    private var auth: AuthService?
    private var contributions: ContributionService = SupabaseContributionService()

    var displayName: String { profile?.displayName ?? "You" }
    var handle: String { profile?.handle ?? "you" }
    var subtitle: String? {
        let parts = [profile?.school, profile?.grade].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    func configure(auth: AuthService, contributions: ContributionService) {
        self.auth = auth
        self.contributions = contributions
        profile = auth.currentProfile
    }

    func load() async {
        profile = auth?.currentProfile
        async let s = (try? await contributions.myStats()) ?? .empty
        async let c = (try? await contributions.myActiveContributions()) ?? []
        stats = await s
        activeContributions = await c
    }

    func stop(_ contribution: Contribution) async {
        try? await contributions.stopContribution(contribution.id)
        await load()
    }
}
