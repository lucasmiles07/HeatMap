import Foundation
import CoreLocation
import SwiftUI

/// A location the user chose in Create — either a known place or a custom typed/searched one.
enum ChosenLocation: Equatable {
    case existing(Place)
    case custom(name: String, latitude: Double, longitude: Double)

    var displayName: String {
        switch self {
        case .existing(let p): return p.name
        case .custom(let name, _, _): return name
        }
    }
}

@MainActor
final class CreateViewModel: ObservableObject {
    enum Mode: String, CaseIterable, Identifiable {
        case now = "Happening now"
        case later = "Plan for later"
        var id: String { rawValue }
    }

    @Published var mode: Mode = .now
    @Published var activity: String = "pickup"   // stored value (free-form, Section 18)
    @Published var activityQuery: String = ""    // text in the search/type-in field
    @Published var date: Date = Date().addingTimeInterval(3600) // default +1h for planned
    @Published var chosen: ChosenLocation?
    @Published var locationQuery: String = ""
    @Published var notes: String = ""
    @Published var expectedAttendance: Int = 6
    @Published var isPublic: Bool = true
    @Published var lowKey = false

    @Published var places: [Place] = []
    /// The user's real GPS location (fed from CoreLocation). "Happening now" uses this.
    @Published var currentLocation: CLLocationCoordinate2D?
    @Published var isSubmitting = false
    @Published var didSucceed = false
    @Published var lastWasPlanned = false
    @Published var createdPlaceId: UUID?
    @Published var errorMessage: String?

    private var contributions: ContributionService = SupabaseContributionService()
    private var configured = false

    /// Now → needs real GPS; Later → needs a chosen location.
    var canConfirm: Bool {
        guard !activity.isEmpty, !isSubmitting else { return false }
        return mode == .now ? currentLocation != nil : chosen != nil
    }

    /// Future-only floor for the planned date picker.
    var earliestDate: Date { Date() }

    func configure(contributions: ContributionService) {
        guard !configured else { return }
        self.contributions = contributions
        configured = true
        Task {
            if let loaded = try? await contributions.places(), !loaded.isEmpty { places = loaded }
            if chosen == nil, let first = places.first {
                chosen = .existing(first)
                locationQuery = first.name
            }
        }
    }

    func confirm() async {
        guard !activity.isEmpty else { return }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        do {
            // Resolve the place id. "Happening now" ALWAYS uses real GPS; "Plan for later"
            // uses the chosen (current/searched/manual) location.
            let placeId: UUID
            if mode == .now {
                guard let loc = currentLocation else {
                    errorMessage = "Enable location to post here now."
                    return
                }
                placeId = try await contributions.findOrCreatePlace(
                    name: "Current spot", latitude: loc.latitude, longitude: loc.longitude)
            } else {
                guard let chosen else { errorMessage = "Pick a location."; return }
                switch chosen {
                case .existing(let p): placeId = p.id
                case .custom(let name, let lat, let lon):
                    placeId = try await contributions.findOrCreatePlace(name: name, latitude: lat, longitude: lon)
                }
            }

            let planned = (mode == .later)
            let new = NewContribution(
                placeId: placeId,
                kind: planned ? .planned : .live,
                activityTags: [activity],
                label: notes.isEmpty ? nil : String(notes.prefix(40)),
                notes: notes.isEmpty ? nil : notes,
                durationMinutes: planned ? nil : 60,
                scheduledAt: planned ? date : nil,
                expectedAttendance: planned ? expectedAttendance : nil,
                lowKey: lowKey,
                visibility: isPublic ? .publicAnon : .closeFriends,
                threshold: planned ? expectedAttendance : nil
            )
            _ = try await contributions.createContribution(new)
            lastWasPlanned = planned
            createdPlaceId = placeId
            didSucceed = true
        } catch {
            print("[Create] FAILED: \(error)")
            errorMessage = "Couldn't create that: \(error.localizedDescription)"
        }
    }

    func reset() {
        didSucceed = false
        activity = "pickup"
        activityQuery = ""
        notes = ""
        expectedAttendance = 6
        isPublic = true
        lowKey = false
        date = Date().addingTimeInterval(3600)
    }
}
