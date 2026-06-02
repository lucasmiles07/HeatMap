import SwiftUI
import MapKit
import CoreLocation

/// Wraps `MKLocalSearchCompleter` for live "search as you type" location suggestions,
/// biased around Mercer Island. Plain ObservableObject (delegate fires on the main thread).
final class LocationSearchCompleter: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published var results: [MKLocalSearchCompletion] = []
    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
        // Simulator-only initial bias; on device we bias to the user's real location below.
        if MapDefaults.hasSimulatorFallback {
            setRegion(around: MapDefaults.simulatorFallback)
        }
    }

    /// Bias suggestions around a coordinate (the user's real GPS location when available).
    func setRegion(around center: CLLocationCoordinate2D) {
        guard CLLocationCoordinate2DIsValid(center),
              !(center.latitude == 0 && center.longitude == 0) else { return }
        completer.region = MKCoordinateRegion(
            center: center, latitudinalMeters: 35_000, longitudinalMeters: 35_000)
    }

    func update(_ query: String) {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { results = []; return }
        completer.queryFragment = q
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        results = Array(completer.results.prefix(6))
    }
    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        results = []
    }

    /// Resolve a tapped suggestion to a coordinate.
    func resolve(_ completion: MKLocalSearchCompletion) async -> (String, CLLocationCoordinate2D)? {
        let req = MKLocalSearch.Request(completion: completion)
        guard let item = try? await MKLocalSearch(request: req).start().mapItems.first else { return nil }
        return (completion.title, item.placemark.coordinate)
    }

    /// Geocode free-typed text that wasn't picked from suggestions.
    func geocode(_ text: String) async -> CLLocationCoordinate2D? {
        try? await CLGeocoder().geocodeAddressString(text).first?.location?.coordinate
    }
}

/// "Where" field: a searchable type box with seeded + nearby suggestions, that also
/// accepts any custom typed location (Section 5/6).
struct LocationPicker: View {
    @ObservedObject var vm: CreateViewModel
    /// The user's real location, used to bias suggestions (nil → SDK/simulator default).
    var near: CLLocationCoordinate2D? = nil
    @StateObject private var search = LocationSearchCompleter()
    @FocusState private var focused: Bool

    private var trimmed: String { vm.locationQuery.trimmingCharacters(in: .whitespaces) }

    private var seededMatches: [Place] {
        guard !trimmed.isEmpty else { return Array(vm.places.prefix(6)) }
        return vm.places.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }.prefix(6).map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: HSSpacing.sm) {
            HStack {
                Image(systemName: "mappin.and.ellipse").foregroundStyle(HSColor.liveHeat)
                TextField("Search or type a location", text: $vm.locationQuery)
                    .focused($focused)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onChange(of: vm.locationQuery) { _, q in search.update(q) }
                    .onSubmit { commitFreeText() }
                if !vm.locationQuery.isEmpty {
                    Button { clear() } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(HSColor.textTertiary)
                    }.buttonStyle(.plain)
                }
            }
            .padding(HSSpacing.md)
            .background(RoundedRectangle(cornerRadius: HSRadius.chip).fill(HSColor.chipIdle))

            if focused { suggestions }
        }
        .onAppear { if let near { search.setRegion(around: near) } }
        .onChange(of: near?.latitude) { _, _ in if let near { search.setRegion(around: near) } }
    }

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Known places (seeded — Marymoor, Mercer Island Middle School, etc.).
            ForEach(seededMatches) { place in
                row(icon: "star.fill", title: place.name, subtitle: place.region) {
                    select(.existing(place), display: place.name)
                }
            }
            // Live nearby suggestions from MapKit.
            ForEach(search.results, id: \.self) { c in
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

    /// Commit whatever the user typed: a seeded match if it matches, else geocode → custom.
    private func commitFreeText() {
        guard !trimmed.isEmpty else { return }
        if let exact = vm.places.first(where: { $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }) {
            select(.existing(exact), display: exact.name); return
        }
        let text = trimmed
        Task {
            if let coord = await search.geocode(text) {
                select(.custom(name: text, latitude: coord.latitude, longitude: coord.longitude), display: text)
            } else if let first = search.results.first, let (name, coord) = await search.resolve(first) {
                select(.custom(name: name, latitude: coord.latitude, longitude: coord.longitude), display: name)
            }
            // If geocoding fails entirely, leave the field as-is (chosen unchanged).
        }
    }

    private func clear() {
        vm.locationQuery = ""
        vm.chosen = nil
        search.results = []
    }
}
