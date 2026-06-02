import Foundation
import Supabase

/// Owns the single `SupabaseClient` (Section 11). Built from `Secrets.plist`. When the
/// backend isn't configured yet the client is `nil` and the app shows empty/connect
/// states rather than any fake data.
@MainActor
final class SupabaseService {
    static let shared = SupabaseService()

    let client: SupabaseClient?

    private init() {
        if let url = AppEnvironment.supabaseURL, let key = AppEnvironment.supabaseAnonKey {
            client = SupabaseClient(supabaseURL: url, supabaseKey: key)
        } else {
            client = nil
        }
    }

    var isAvailable: Bool { client != nil }
}
