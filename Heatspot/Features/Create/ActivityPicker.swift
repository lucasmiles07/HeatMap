import SwiftUI

/// "Activity" field — a compact search box with up to 6 priority suggestion chips. Tapping
/// the box expands a dropdown that filters as you type and accepts any custom activity
/// (Section 18). Priority: profile interests → recently used → fallback defaults.
struct ActivityPicker: View {
    @ObservedObject var vm: CreateViewModel
    /// The user's saved interests (raw values) for personalization.
    var interests: [String] = []

    @FocusState private var focused: Bool
    @AppStorage("recentActivities") private var recentsRaw: String = ""

    private var recents: [String] {
        recentsRaw.split(separator: ",").map(String.init).filter { !$0.isEmpty }
    }
    private var trimmed: String { vm.activityQuery.trimmingCharacters(in: .whitespaces) }

    /// Max 6 chips: interests, then recents, then general fallbacks.
    private var topSuggestions: [(value: String, label: String)] {
        var values: [String] = []
        func add(_ v: String) {
            let n = Activity.normalize(v)
            if !n.isEmpty, !values.contains(n) { values.append(n) }
        }
        interests.forEach(add)
        recents.forEach(add)
        ["basketball", "soccer", "party", "study_group", "tutoring", "other"].forEach(add)
        return values.prefix(6).map { ($0, Activity.label($0)) }
    }

    private var customValue: String? {
        let q = Activity.normalize(trimmed)
        guard !q.isEmpty,
              !Activity.suggestions.contains(where: { $0.value == q || $0.label.lowercased() == q })
        else { return nil }
        return q
    }

    var body: some View {
        VStack(alignment: .leading, spacing: HSSpacing.sm) {
            searchField
            if focused { dropdown } else { chips }
        }
    }

    // MARK: - Search field

    private var searchField: some View {
        HStack(spacing: HSSpacing.sm) {
            Image(systemName: "magnifyingglass").foregroundStyle(HSColor.textSecondary)
            TextField("Search or type an activity", text: $vm.activityQuery)
                .focused($focused)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit(commitCustom)
            if !vm.activityQuery.isEmpty {
                Button { vm.activityQuery = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(HSColor.textTertiary)
                }.buttonStyle(.plain)
            } else if focused {
                Button("Done") { focused = false }.font(HSFont.caption()).foregroundStyle(HSColor.liveHeat)
            }
        }
        .padding(HSSpacing.md)
        .background(RoundedRectangle(cornerRadius: HSRadius.chip).fill(HSColor.chipIdle))
    }

    // MARK: - Compact chips (default, ≤6, single scrollable row)

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: HSSpacing.sm) {
                ForEach(topSuggestions, id: \.value) { item in
                    chip(item.label, selected: vm.activity == item.value) { select(item.value) }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(HSFont.caption().weight(.medium))
                .foregroundStyle(selected ? .white : HSColor.textPrimary)
                .padding(.horizontal, HSSpacing.md)
                .padding(.vertical, 7)
                .background(Capsule().fill(selected ? HSColor.liveHeat : HSColor.chipIdle))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Dropdown (only when focused)

    private var dropdown: some View {
        let items = trimmed.isEmpty ? topSuggestions
                                    : Array(Activity.filtered(vm.activityQuery).prefix(8))
        return VStack(alignment: .leading, spacing: 0) {
            if let custom = customValue {
                row("Use “\(trimmed)”", icon: "plus.circle", selected: vm.activity == custom) { commitCustom() }
                if !items.isEmpty { Divider() }
            }
            ForEach(Array(items.enumerated()), id: \.element.value) { idx, item in
                if idx > 0 { Divider() }
                row(item.label, icon: "flame", selected: vm.activity == item.value) { select(item.value) }
            }
        }
        .background(RoundedRectangle(cornerRadius: HSRadius.chip).fill(HSColor.surfaceElevated))
    }

    private func row(_ title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: HSSpacing.sm) {
                Image(systemName: icon).foregroundStyle(HSColor.textSecondary).frame(width: 20)
                Text(title).foregroundStyle(HSColor.textPrimary)
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(HSColor.liveHeat) }
            }
            .font(HSFont.body())
            .padding(.horizontal, HSSpacing.md).padding(.vertical, HSSpacing.sm)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Selection

    private func select(_ value: String) {
        vm.activity = value
        vm.activityQuery = ""
        pushRecent(value)
        focused = false
    }

    private func commitCustom() {
        let q = Activity.normalize(trimmed)
        guard !q.isEmpty else { return }
        if let match = Activity.suggestions.first(where: { $0.value == q || $0.label.lowercased() == q }) {
            select(match.value)
        } else {
            select(q)   // custom: stored + added to recents so it shows as a chip
        }
    }

    private func pushRecent(_ value: String) {
        var list = recents.filter { $0 != value }
        list.insert(value, at: 0)
        recentsRaw = list.prefix(8).joined(separator: ",")
    }
}
