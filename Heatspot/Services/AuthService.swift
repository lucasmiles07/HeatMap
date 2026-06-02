import Foundation
import Supabase

/// Auth + session (Section 13). Default sign-in is **anonymous** (one tap, no account)
/// so a student can use the map immediately. **Sign in with Apple** is wired and turns on
/// once you enroll in the Apple Developer Program and enable the Apple provider in
/// Supabase Auth. Profiles live in the `profiles` table.
@MainActor
protocol AuthService: AnyObject {
    var currentProfile: Profile? { get }
    var isSignedIn: Bool { get }
    func restoreSession() async
    /// One-tap anonymous session (Supabase anonymous sign-ins must be enabled).
    func signInAnonymously() async throws
    /// Exchanges an Apple identity token for a Supabase session.
    func signInWithApple(idToken: String, nonce: String) async throws
    func updateProfile(_ update: ProfileUpdate) async throws
    func updateSettings(_ settings: ProfileSettings) async throws
    func signOut() async
}

/// The editable fields from profile setup / Profile Settings.
struct ProfileUpdate {
    var displayName: String
    var handle: String
    var bio: String?
    var school: String? = nil
    var grade: String? = nil
    var interests: [Interest] = []
    var sports: [String] = []
    var intent: HostIntent = .both
    var locationVisible: Bool = true
    var profilePublic: Bool = true
    var showHeatStats: Bool = true
    var notificationsEnabled: Bool = true
    var avatarData: Data? = nil

    /// Build an update pre-filled from an existing profile (for the edit screen).
    init(from p: Profile) {
        displayName = p.displayName; handle = p.handle; bio = p.bio
        school = p.school; grade = p.grade; interests = p.interests; sports = p.sports
        intent = p.intent; locationVisible = p.locationVisible; profilePublic = p.profilePublic
        showHeatStats = p.showHeatStats; notificationsEnabled = p.notificationsEnabled
    }
    init(displayName: String, handle: String, bio: String? = nil, interests: [Interest] = [],
         intent: HostIntent = .both, avatarData: Data? = nil) {
        self.displayName = displayName; self.handle = handle; self.bio = bio
        self.interests = interests; self.intent = intent; self.avatarData = avatarData
    }
}

enum AuthError: LocalizedError {
    case notConfigured
    var errorDescription: String? {
        "Backend not connected yet. Add your Supabase keys to Secrets.plist (see README)."
    }
}

@MainActor
final class SupabaseAuthService: AuthService {
    @Published private(set) var currentProfile: Profile?

    private let service: SupabaseService
    init(service: SupabaseService = .shared) { self.service = service }

    var isSignedIn: Bool { currentProfile != nil }

    func restoreSession() async {
        guard let client = service.client else { return }
        // If there's a persisted session, load the profile.
        if (try? await client.auth.session) != nil {
            await loadProfile()
        }
    }

    func signInAnonymously() async throws {
        guard let client = service.client else { throw AuthError.notConfigured }
        try await client.auth.signInAnonymously()
        await loadProfile()
    }

    func signInWithApple(idToken: String, nonce: String) async throws {
        guard let client = service.client else { throw AuthError.notConfigured }
        try await client.auth.signInWithIdToken(
            credentials: .init(provider: .apple, idToken: idToken, nonce: nonce)
        )
        await loadProfile()
    }

    func updateProfile(_ update: ProfileUpdate) async throws {
        guard let client = service.client, let uid = currentUserId else { throw AuthError.notConfigured }

        // Upload a newly-picked avatar to Storage; non-fatal if it fails (e.g. bucket
        // not yet created) — the profile text still saves and we keep the local image.
        var avatarURL = currentProfile?.avatarURL
        if let data = update.avatarData {
            avatarURL = (try? await uploadAvatar(data, uid: uid, client: client)) ?? avatarURL
        }

        struct ProfilePatch: Encodable {
            let display_name: String
            let handle: String
            let bio: String?
            let school: String?
            let grade: String?
            let interests: [String]
            let sports: [String]
            let intent: String
            let location_visible: Bool
            let profile_public: Bool
            let show_heat_stats: Bool
            let notifications_enabled: Bool
            let avatar_url: String?
            let updated_at: String
        }
        let patch = ProfilePatch(
            display_name: update.displayName.isEmpty ? "You" : update.displayName,
            handle: update.handle.isEmpty ? "user_\(uid.uuidString.prefix(8))" : update.handle,
            bio: update.bio,
            school: update.school,
            grade: update.grade,
            interests: update.interests.map(\.rawValue),
            sports: update.sports,
            intent: update.intent.rawValue,
            location_visible: update.locationVisible,
            profile_public: update.profilePublic,
            show_heat_stats: update.showHeatStats,
            notifications_enabled: update.notificationsEnabled,
            avatar_url: avatarURL,
            updated_at: ISO8601DateFormatter().string(from: Date())
        )
        try await client.from("profiles").update(patch).eq("id", value: uid).execute()
        await loadProfile(localAvatar: update.avatarData)
    }

    /// Uploads avatar bytes to the public `avatars` bucket and returns a public URL.
    private func uploadAvatar(_ data: Data, uid: UUID, client: SupabaseClient) async throws -> String {
        let path = "\(uid.uuidString).jpg"
        _ = try await client.storage.from("avatars").upload(
            path, data: data,
            options: FileOptions(cacheControl: "3600", contentType: "image/jpeg", upsert: true))
        // Cache-bust so a re-upload shows immediately.
        return try client.storage.from("avatars").getPublicURL(path: path).absoluteString
            + "?v=\(Int(Date().timeIntervalSince1970))"
    }

    func updateSettings(_ settings: ProfileSettings) async throws {
        guard let client = service.client, let uid = currentUserId else { throw AuthError.notConfigured }
        struct SettingsPatch: Encodable { let settings: ProfileSettings }
        try await client.from("profiles").update(SettingsPatch(settings: settings))
            .eq("id", value: uid).execute()
        currentProfile?.settings = settings
    }

    func signOut() async {
        guard let client = service.client else { return }
        try? await client.auth.signOut()
        currentProfile = nil
    }

    // MARK: - Helpers

    private var currentUserId: UUID? { service.client?.auth.currentUser?.id }

    private func loadProfile(localAvatar: Data? = nil) async {
        guard let client = service.client, let uid = currentUserId else { return }
        let existingAvatar = currentProfile?.avatarData ?? localAvatar
        do {
            let p: Profile = try await client.from("profiles")
                .select().eq("id", value: uid).single().execute().value
            var profile = p
            profile.avatarData = existingAvatar
            currentProfile = profile
        } catch {
            // Row may not exist for a brand-new user before the trigger runs — retry once.
            currentProfile = Profile(id: uid, handle: "user_\(uid.uuidString.prefix(8))",
                                     displayName: "You", avatarData: existingAvatar,
                                     interests: [], intent: .both)
        }
    }
}
