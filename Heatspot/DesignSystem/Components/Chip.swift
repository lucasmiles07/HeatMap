import SwiftUI

/// Selectable chip used in the Create sheet for Activity and Time (Section 5).
struct HSChip: View {
    let title: String
    var systemImage: String? = nil
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: HSSpacing.xs) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
            }
            .font(HSFont.pill())
            .foregroundStyle(isSelected ? HSColor.accentOnDark : HSColor.textPrimary)
            .padding(.horizontal, HSSpacing.md)
            .padding(.vertical, HSSpacing.sm)
            .background(
                Capsule().fill(isSelected ? HSColor.chipSelected : HSColor.chipIdle)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    HStack {
        HSChip(title: "Pickup", isSelected: true) {}
        HSChip(title: "Shooting", isSelected: false) {}
    }
    .padding()
}
