import SwiftUI
import CoreLocation

/// "Where" field: a Google Places–powered search box that resolves a typed place to its
/// exact coordinate. Seeded "popular spots" appear only as quick picks when empty (Section 5/6).
struct LocationPicker: View {
    @ObservedObject var vm: CreateViewModel
    /// The user's real location, used to bias suggestions toward them.
    var near: CLLocationCoordinate2D? = nil
    @StateObject private var search = GooglePlacesSearch()
    @FocusState private var focused: Bool

    private var trimmed: String { vm.locationQuery.trimmingCharacters(in: .whitespaces) }

    /// Every location now comes from Google Places (precise). Rough seeded pins are no longer
    /// offered in the picker so a searched place always lands exactly where it is.
    private var seededMatches: [Place] { [] }

    var body: some View {
        VStack(alignment: .leading, spacing: HSSpacing.sm) {
            HStack {
                Image(systemName: "mappin.and.ellipse").foregroundStyle(HSColor.liveHeat)
                TextField("Search or type a location", text: $vm.locationQuery)
                    .focused($focused)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onChange(of: vm.locationQuery) { _, q in
                        search.update(q)
                        // Keep selection in sync with the text — never submit a stale location.
                        if let chosen = vm.chosen,
                           chosen.displayName.caseInsensitiveCompare(q.trimmingCharacters(in: .whitespaces)) != .orderedSame {
                            vm.chosen = nil
                        }
                    }
                    .onChange(of: focused) { _, isFocused in
                        // If they typed something and tapped away without picking, resolve it.
                        if !isFocused && vm.chosen == nil && !trimmed.isEmpty { commitFreeText() }
                    }
                    .onSubmit { commitFreeText() }
                if !vm.locationQuery.isEmpty {
                    Button { clear() } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(HSColor.textTertiary)
                    }.buttonStyle(.plain)
                }
            }
            .padding(HSSpacing.md)
            .background(RoundedRectangle(cornerRadius: HSRadius.chip).fill(HSColor.chipIdle))

            if focused && !trimmed.isEmpty { suggestions }
        }
        .onAppear { search.setBias(near) }
        .onChange(of: near?.latitude) { _, _ in search.setBias(near) }
    }

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Known places (seeded — Marymoor, Mercer Island Middle School, etc.).
            ForEach(seededMatches) { place in
                row(icon: "star.fill", title: place.name, subtitle: place.region) {
                    select(.existing(place), display: place.name)
                }
            }
            // Precise suggestions from Google Places.
            ForEach(search.results) { c in
                row(icon: "mappin.circle", title: c.title, subtitle: c.subtitle.isEmpty ? nil : c.subtitle) {
                    Task {
                        if let (name, coord) = await search.resolve(c) {
                            select(.custom(name: name, latitude: coord.latitude, longitude: coord.longitude),
                                   display: name)
                        }
                    }
                }
            }
            // Always allow a custom typed location.
            if !trimmed.isEmpty &&
                !seededMatches.contains(where: { $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }) {
                row(icon: "plus.circle", title: "Use “\(trimmed)”", subtitle: "Custom location") {
                    commitFreeText()
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: HSRadius.chip).fill(HSColor.surfaceElevated))
    }

    private func row(icon: String, title: String, subtitle: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: HSSpacing.sm) {
                Image(systemName: icon).foregroundStyle(HSColor.textSecondary).frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(HSFont.body()).foregroundStyle(HSColor.textPrimary)
                        .lineLimit(1)
                    if let subtitle { Text(subtitle).font(HSFont.caption()).foregroundStyle(HSColor.textSecondary).lineLimit(1) }
                }
                Spacer()
            }
            .padding(.horizontal, HSSpacing.md)
            .padding(.vertical, HSSpacing.sm)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func select(_ location: ChosenLocation, display: String) {
        vm.chosen = location
        vm.locationQuery = display
        search.results = []
        focused = false
    }

    /// Commit whatever the user typed — preferring the PRECISE MapKit coordinate.
    private func commitFreeText() {
        guard !trimmed.isEmpty else { return }
        let text = trimmed
        Task {
            // 1) Precise, region-biased MapKit result (Apple's POI database).
            if let first = search.results.first, let (name, coord) = await search.resolve(first) {
                select(.custom(name: name, latitude: coord.latitude, longitude: coord.longitude), display: name)
                return
            }
            // 2) An exact known/popular place (so heat aggregates there).
            if let exact = vm.places.first(where: { $0.name.localizedCaseInsensitiveCompare(text) == .orderedSame }) {
                select(.existing(exact), display: exact.name)
                return
            }
            // 3) Geocode fallback.
            if let coord = await search.geocode(text) {
                select(.custom(name: text, latitude: coord.latitude, longitude: coord.longitude), display: text)
            }
            // If nothing resolves, leave chosen nil so the user must pick (Plan stays disabled).
        }
    }

    private func clear() {
        vm.locationQuery = ""
        vm.chosen = nil
        search.results = []
    }
}
