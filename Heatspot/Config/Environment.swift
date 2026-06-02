import Foundation

/// Central, type-safe access to configuration and secrets (Section 14).
///
/// Secrets live in `Secrets.plist` (git-ignored; copy from `Secrets.example.plist`).
/// Nothing here is hard-coded — if a key is missing we fail loudly in DEBUG so the
/// developer notices during setup, and degrade gracefully (demo mode) in release.
enum AppEnvironment {

    // MARK: - Raw secret access

    private static let secrets: [String: Any] = {
        guard
            let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
            let data = try? Data(contentsOf: url),
            let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else {
            #if DEBUG
            print("⚠️ Secrets.plist not found. Copy Heatspot/Config/Secrets.example.plist → Secrets.plist and fill it in. Running in DEMO mode.")
            #endif
            return [:]
        }
        return dict
    }()

    private static func string(_ key: String) -> String? {
        guard let value = secrets[key] as? String, !value.isEmpty,
              !value.hasPrefix("YOUR-"), !value.contains("YOUR-PROJECT") else { return nil }
        return value
    }

    // MARK: - Typed values

    static var supabaseURL: URL? { string("SUPABASE_URL").flatMap(URL.init(string:)) }

    static var supabaseAnonKey: String? { string("SUPABASE_ANON_KEY") }

    static var googleMapsAPIKey: String? { string("GOOGLE_MAPS_API_KEY") }

    /// k-anonymity threshold (Section 4). Defaults to 3 when unset.
    static var kAnonymity: Int { (secrets["K_ANONYMITY"] as? Int) ?? 3 }

    /// When true (or when Supabase isn't configured) the app shows seeded demo heat
    /// so the map is never empty (Section 10).
    static var demoMode: Bool {
        if !isSupabaseConfigured { return true }
        return (secrets["DEMO_MODE"] as? Bool) ?? false
    }

    static var isSupabaseConfigured: Bool {
        supabaseURL != nil && supabaseAnonKey != nil
    }

    static var isGoogleMapsConfigured: Bool { googleMapsAPIKey != nil }
}
