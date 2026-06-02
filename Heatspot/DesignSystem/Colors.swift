import SwiftUI

/// Color palette (Section 5). Heat colors are fixed brand hues; surface/text colors
/// adapt automatically to light/dark via the system color scheme.
extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

enum HSColor {
    // Heat — live = light red (happening now), planned = blue (later). No orange.
    static let liveHeat = Color(hex: 0xFF4D55)        // light red
    static let liveHeatSoft = Color(hex: 0xFF9499)
    static let plannedHeat = Color(hex: 0x3E8EF7)     // blue
    static let plannedHeatSoft = Color(hex: 0x9CC4FB)

    // Adaptive surfaces (cards, sheets, pills).
    static let surface = Color(UIColor.systemBackground)
    static let surfaceElevated = Color(UIColor.secondarySystemBackground)
    static let pillBackground = Color(UIColor.systemBackground)

    // Text.
    static let textPrimary = Color(UIColor.label)
    static let textSecondary = Color(UIColor.secondaryLabel)
    static let textTertiary = Color(UIColor.tertiaryLabel)

    // Accent used for selected controls / confirm buttons (near-black, Apple-like).
    static let accent = Color(UIColor.label)
    static let accentOnDark = Color(UIColor.systemBackground)

    // Chip states.
    static let chipIdle = Color(UIColor.tertiarySystemFill)
    static let chipSelected = Color(UIColor.label)
}
