import Foundation

/// Free-form activities (Section 18 — not restricted to sports). Activities are stored as
/// plain strings in `contributions.activity_tags` (text[]). This helper supplies the default
/// suggestions and a consistent display label for any stored value, custom or known.
enum Activity {
    /// Default suggestions shown in the Activity picker: (stored value, display label).
    /// Custom typed activities are still allowed; this is just the curated launch list.
    static let suggestions: [(value: String, label: String)] = [
        ("basketball", "Basketball"),
        ("soccer", "Soccer"),
        ("lacrosse", "Lacrosse"),
        ("football", "Football"),
        ("volleyball", "Volleyball"),
        ("tennis", "Tennis"),
        ("hiking", "Hiking"),
        ("surfing", "Surfing"),
        ("party", "Party"),
        ("study_group", "Study Group"),
        ("protest", "Protest"),
        ("concert", "Concert"),
        ("business_networking", "Business Networking"),
        ("tutoring", "Tutoring"),
        ("other", "Other")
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
