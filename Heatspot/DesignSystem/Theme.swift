import SwiftUI

/// Design tokens: spacing, radii, shadows (Section 5).
enum HSSpacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

enum HSRadius {
    static let card: CGFloat = 16
    static let chip: CGFloat = 12
    static let pill: CGFloat = 100   // full-capsule
    static let sheet: CGFloat = 24
}

enum HSShadow {
    /// Soft, Apple-like elevation used on cards and pills.
    static func soft(_ content: some View) -> some View {
        content.shadow(color: .black.opacity(0.10), radius: 12, x: 0, y: 4)
    }
    static func pill(_ content: some View) -> some View {
        content.shadow(color: .black.opacity(0.15), radius: 6, x: 0, y: 2)
    }
}

extension View {
    /// Standard soft card elevation.
    func hsSoftShadow() -> some View { HSShadow.soft(self) }
    func hsPillShadow() -> some View { HSShadow.pill(self) }
}
