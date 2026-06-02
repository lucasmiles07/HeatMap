import SwiftUI

/// "Activity" field — a searchable type-in box with tappable suggestion pills that also
/// accepts any custom activity (Section 18 — not restricted to sports). The type-in field
/// is first; popular suggestions stay visible when it's empty.
struct ActivityPicker: View {
    @ObservedObject var vm: CreateViewModel
    @FocusState private var focused: Bool

    private var trimmed: String { vm.activityQuery.trimmingCharacters(in: .whitespaces) }
    private var matches: [(value: String, label: String)] { Activity.filtered(vm.activityQuery) }

    /// Show a "Use '…'" pill when the typed text isn't one of the suggestions.
    private var customValue: String? {
        let q = Activity.normalize(trimmed)
        guard !q.isEmpty,
              !matches.contains(where: { $0.value == q || $0.label.lowercased() == q })
        else { return nil }
        return q
    }

    var body: some View {
        VStack(alignment: .leading, spacing: HSSpacing.sm) {
            // 1) Type-in field first.
            HStack {
                Image(systemName: "figure.run").foregroundStyle(HSColor.liveHeat)
                TextField("Search or type an activity", text: $vm.activityQuery)
                    .focused($focused)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit(commitCustom)
                if !vm.activityQuery.isEmpty {
                    Button { vm.activityQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(HSColor.textTertiary)
                    }.buttonStyle(.plain)
                }
            }
            .padding(HSSpacing.md)
            .background(RoundedRectangle(cornerRadius: HSRadius.chip).fill(HSColor.chipIdle))

            // 2) Suggestions as tappable pills (popular defaults when the field is empty).
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: HSSpacing.sm)],
                      alignment: .leading, spacing: HSSpacing.sm) {
                if let custom = customValue {
                    HSChip(title: "Use “\(trimmed)”", isSelected: vm.activity == custom) {
                        commitCustom()
                    }
                }
                ForEach(matches, id: \.value) { item in
                    HSChip(title: item.label, isSelected: vm.activity == item.value) {
                        select(value: item.value)
                    }
                }
            }
        }
    }

    private func select(value: String) {
        vm.activity = value
        vm.activityQuery = ""   // clear search so all pills reappear, selected one highlighted
        focused = false
    }

    private func commitCustom() {
        let q = Activity.normalize(trimmed)
        guard !q.isEmpty else { return }
        if let match = matches.first(where: { $0.value == q || $0.label.lowercased() == q }) {
            select(value: match.value)
        } else {
            vm.activity = q        // store the custom activity; keep the field text so the
            focused = false        // "Use '…'" pill stays visible and highlighted
        }
    }
}
