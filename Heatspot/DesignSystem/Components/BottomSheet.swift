import SwiftUI

/// A lightweight rounded "card floating above the tab bar" container (Section 5).
/// For full detents we rely on SwiftUI's `.presentationDetents` where a sheet is
/// presented; this view styles inline floating cards (e.g. the Create sheet body).
struct HSBottomSheetCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(HSColor.textTertiary.opacity(0.35))
                .frame(width: 36, height: 5)
                .padding(.top, HSSpacing.sm)
                .padding(.bottom, HSSpacing.md)
            content
        }
        .padding(.horizontal, HSSpacing.lg)
        .padding(.bottom, HSSpacing.lg)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: HSRadius.sheet, style: .continuous)
                .fill(HSColor.surface)
        )
        .hsSoftShadow()
    }
}
