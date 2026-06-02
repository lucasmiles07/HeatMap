import SwiftUI

/// SwiftUI representation of a map pill (Section 5). The map itself renders pills as
/// `GMSMarker` icons (see `PillMarker.swift`), but this view is the single source of
/// truth for their look and is reused for previews/snapshots.
struct HSPill: View {
    let text: String
    /// Planned pills carry a faint blue tint + dot to distinguish from live (Section 5).
    var isPlanned: Bool = false

    var body: some View {
        HStack(spacing: HSSpacing.xs) {
            if isPlanned {
                Circle()
                    .fill(HSColor.plannedHeat)
                    .frame(width: 6, height: 6)
            }
            Text(text)
                .font(HSFont.pill())
                .foregroundStyle(HSColor.textPrimary)
        }
        .padding(.horizontal, HSSpacing.md)
        .padding(.vertical, HSSpacing.sm)
        .background(
            Capsule().fill(isPlanned ? HSColor.plannedHeat.opacity(0.10) : HSColor.pillBackground)
        )
        .overlay(
            Capsule().stroke(HSColor.textTertiary.opacity(0.12), lineWidth: 0.5)
        )
        .hsPillShadow()
    }
}

#Preview {
    VStack(spacing: 12) {
        HSPill(text: "Pickup")
        HSPill(text: "6 PM · Wall Ball", isPlanned: true)
    }
    .padding()
    .background(Color.gray.opacity(0.2))
}
