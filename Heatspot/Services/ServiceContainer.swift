import Foundation
import SwiftUI

/// Dependency container (Section 11). All real services are Supabase-backed — there is no
/// demo/fake data. When the backend isn't configured yet the services return empty
/// results and the UI shows "no activity" / "connect backend" states.
@MainActor
final class ServiceContainer: ObservableObject {
    let auth: SupabaseAuthService
    let heat: HeatService
    let contributions: ContributionService
    let friends: FriendsService
    let location: LocationService
    let notifications: NotificationService

    init() {
        auth = SupabaseAuthService()
        heat = SupabaseHeatService()
        contributions = SupabaseContributionService()
        friends = SupabaseFriendsService()
        location = LocationService()
        notifications = NotificationService()
    }
}
// Injected via `.environmentObject(...)` in HeatspotApp; read with `@EnvironmentObject`.
