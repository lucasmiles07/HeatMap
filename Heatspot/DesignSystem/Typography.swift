import SwiftUI

/// SF Pro text styles (Section 5). Uses the system font (= SF Pro) and Dynamic Type
/// relative styles so text scales with the user's accessibility settings.
enum HSFont {
    static func largeTitle() -> Font { .system(.largeTitle, design: .default, weight: .bold) }
    static func title() -> Font { .system(.title2, design: .default, weight: .semibold) }
    static func headline() -> Font { .system(.headline, design: .default, weight: .semibold) }
    static func body() -> Font { .system(.body) }
    static func callout() -> Font { .system(.callout) }
    static func pill() -> Font { .system(.subheadline, design: .default, weight: .semibold) }
    static func caption() -> Font { .system(.caption, design: .default, weight: .medium) }
}
