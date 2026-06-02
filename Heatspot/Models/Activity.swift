import Foundation

/// Free-form activities (Section 18 — not restricted to sports). Activities are stored as
/// plain strings in `contributions.activity_tags` (text[]). This helper supplies the default
/// suggestions and a consistent display label for any stored value, custom or known.
enum Activity {
    /// Default suggestions shown in the Activity picker: (stored value, display label).
    static let suggestions: [(value: String, label: String)] = [
        // Sports / workouts
        ("pickup", "Pickup"), ("shooting", "Shooting"), ("6v6", "6v6"), ("lifting", "Lifting"),
        ("wall_ball", "Wall ball"), ("goalie", "Goalie"), ("speed_work", "Speed work"),
        ("run", "Run"), ("gym", "Gym"), ("basketball", "Basketball"), ("soccer", "Soccer"),
        ("tennis", "Tennis"), ("volleyball", "Volleyball"),
        // Social
        ("party", "Party"), ("hangout", "Hangout"), ("food", "Food"), ("study_group", "Study group"),
        ("club_meeting", "Club meeting"), ("game_watch", "Game watch"), ("concert", "Concert"),
        ("event", "Event"),
        // Campus / public
        ("protest", "Protest"), ("rally", "Rally"), ("meeting", "Meeting"),
        ("fundraiser", "Fundraiser"), ("volunteer", "Volunteer"), ("speaker_event", "Speaker event"),
        ("school_event", "School event"),
        // Other
        ("need_one_more", "Need one more"), ("open_invite", "Open invite"), ("other", "Other")
    ]

    /// Normalize free-typed text into a stored value (lowercase, trimmed).
    static func normalize(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Human-readable label for any stored value (known suggestion or custom).
    static func label(_ value: String) -> String {
        if let s = suggestions.first(where: { $0.value == value }) { return s.label }
        let cleaned = value.replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespaces)
        guard !cleaned.isEmpty else { return "Activity" }
        return cleaned.split(separator: " ")
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }

    /// Suggestions filtered by a query. Empty query → all popular defaults.
    static func filtered(_ query: String) -> [(value: String, label: String)] {
        let q = normalize(query)
        guard !q.isEmpty else { return suggestions }
        return suggestions.filter { $0.label.lowercased().contains(q) || $0.value.contains(q) }
    }
}
