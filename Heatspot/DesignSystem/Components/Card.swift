import SwiftUI

/// Rounded, soft-shadowed surface used for sheets, list rows, and detail cards (Section 5).
struct HSCard<Content: View>: View {
    var padding: CGFloat = HSSpacing.lg
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: HSRadius.card, style: .continuous)
                    .fill(HSColor.surface)
            )
            .hsSoftShadow()
    }
}

/// Full-width dark confirm button (Section 5 — Create sheet).
struct HSPrimaryButton: View {
    let title: String
    var isEnabled: Bool = true
    /// Background tint (defaults to the near-black accent; Create passes red/blue).
    var tint: Color = HSColor.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(HSFont.headline())
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, HSSpacing.md)
                .background(
                    RoundedRectangle(cornerRadius: HSRadius.chip, style: .continuous)
                        .fill(tint.opacity(isEnabled ? 1 : 0.35))
                )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}
