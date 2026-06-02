import Foundation

/// User profile (Section 8). Kept intentionally light — Heatspot is "where is everyone",
/// not social networking. No follower counts, no public profile.
struct Profile: Identifiable, Codable, Hashable {
    let id: UUID
    var handle: String            // username
    var displayName: String       // name
    var avatarURL: String?
    var avatarData: Data?         // local-only (just-picked image, not from server)
    var bio: String?
    var school: String?
    var grade: String?
    var interests: [Interest]
    var sports: [String]          // free-form sports/activities
    var intent: HostIntent
    // Privacy toggles
    var locationVisible: Bool
    var profilePublic: Bool
    var showHeatStats: Bool
    var notificationsEnabled: Bool
    var settings: ProfileSettings

    init(id: UUID, handle: String, displayName: String, avatarURL: String? = nil,
         avatarData: Data? = nil, bio: String? = nil, school: String? = nil, grade: String? = nil,
         interests: [Interest] = [], sports: [String] = [], intent: HostIntent = .both,
         locationVisible: Bool = true, profilePublic: Bool = true, showHeatStats: Bool = true,
         notificationsEnabled: Bool = true, settings: ProfileSettings = .default) {
        self.id = id; self.handle = handle; self.displayName = displayName
        self.avatarURL = avatarURL; self.avatarData = avatarData; self.bio = bio
        self.school = school; self.grade = grade; self.interests = interests; self.sports = sports
        self.intent = intent; self.locationVisible = locationVisible; self.profilePublic = profilePublic
        self.showHeatStats = showHeatStats; self.notificationsEnabled = notificationsEnabled
        self.settings = settings
    }

    enum CodingKeys: String, CodingKey {
        case id, handle, settings, bio, interests, intent, school, grade, sports
        case displayName = "display_name"
        case avatarURL = "avatar_url"
        case avatarData = "avatar_data"
        case locationVisible = "location_visible"
        case profilePublic = "profile_public"
        case showHeatStats = "show_heat_stats"
        case notificationsEnabled = "notifications_enabled"
    }
}

extension Profile {
    /// Resilient decode: tolerates missing columns and unknown interest values so a server
    /// row never fails to load (Section 18). Keeps the memberwise init available.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        handle = (try? c.decode(String.self, forKey: .handle)) ?? "user"
        displayName = (try? c.decode(String.self, forKey: .displayName)) ?? "You"
        avatarURL = (try? c.decodeIfPresent(String.self, forKey: .avatarURL)) ?? nil
        avatarData = nil
        bio = (try? c.decodeIfPresent(String.self, forKey: .bio)) ?? nil
        school = (try? c.decodeIfPresent(String.self, forKey: .school)) ?? nil
        grade = (try? c.decodeIfPresent(String.self, forKey: .grade)) ?? nil
        let rawInterests = (try? c.decode([String].self, forKey: .interests)) ?? []
        interests = rawInterests.compactMap(Interest.init(rawValue:))
        sports = (try? c.decode([String].self, forKey: .sports)) ?? []
        intent = HostIntent(rawValue: (try? c.decode(String.self, forKey: .intent)) ?? "both") ?? .both
        locationVisible = (try? c.decode(Bool.self, forKey: .locationVisible)) ?? true
        profilePublic = (try? c.decode(Bool.self, forKey: .profilePublic)) ?? true
        showHeatStats = (try? c.decode(Bool.self, forKey: .showHeatStats)) ?? true
        notificationsEnabled = (try? c.decode(Bool.self, forKey: .notificationsEnabled)) ?? true
        settings = (try? c.decode(ProfileSettings.self, forKey: .settings)) ?? .default
    }
}

/// Per-user privacy defaults (Section 6 "You", stored in `profiles.settings` jsonb).
struct ProfileSettings: Codable, Hashable {
    /// Default duration (minutes) preselected in Create.
    var defaultDurationMinutes: Int
    /// Default visibility for new contributions.
    var defaultVisibility: Visibility
    /// Default low-key state.
    var lowKeyByDefault: Bool

    static let `default` = ProfileSettings(
        defaultDurationMinutes: 60,
        defaultVisibility: .publicAnon,
        lowKeyByDefault: false
    )

    enum CodingKeys: String, CodingKey {
        case defaultDurationMinutes = "default_duration_minutes"
        case defaultVisibility = "default_visibility"
        case lowKeyByDefault = "low_key_by_default"
    }
}
