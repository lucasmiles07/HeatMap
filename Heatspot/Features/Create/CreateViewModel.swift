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

/// Create is **plan-only** — it creates future (planned/blue) events. "Happening now" heat
/// is added with the one-tap Heat button on the map instead.
@MainActor
final class CreateViewModel: ObservableObject {
    @Published var activity: String = ""         // stored value (free-form); pick one to enable Plan
    @Published var activityQuery: String = ""    // text in the search/type-in field
    @Published var date: Date = Date().addingTimeInterval(3600) // default +1h
    @Published var chosen: ChosenLocation?
    @Published var locationQuery: String = ""
    @Published var notes: String = ""
    @Published var expectedAttendance: Int = 6
    @Published var isPublic: Bool = true
    @Published var lowKey = false

    @Published var places: [Place] = []
    @Published var isSubmitting = false
    @Published var didSucceed = false
    @Published var createdPlaceId: UUID?
    @Published var errorMessage: String?

    private var contributions: ContributionService = SupabaseContributionService()
    private var configured = false

    var canConfirm: Bool { !activity.isEmpty && chosen != nil && !isSubmitting }

    /// Future-only floor for the planned date picker.
    var earliestDate: Date { Date() }

    func configure(contributions: ContributionService) {
        guard !configured else { return }
        self.contributions = contributions
        configured = true
        Task {
            // Load known places for suggestions. We do NOT pre-select one — the user must
            // pick/type a location so heat is never created at a stale default place.
            if let loaded = try? await contributions.places(), !loaded.isEmpty { places = loaded }
        }
    }

    func confirm() async {
        guard !activity.isEmpty else { return }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        do {
            // Resolve the chosen (searched/picked) location to a real place id.
            guard let chosen else { errorMessage = "Pick a location."; return }
            let placeId: UUID
            switch chosen {
            case .existing(let p): placeId = p.id
            case .custom(let name, let lat, let lon):
                placeId = try await contributions.findOrCreatePlace(name: name, latitude: lat, longitude: lon)
            }

            let new = NewContribution(
                placeId: placeId,
                kind: .planned,
                activityTags: [activity],
                label: notes.isEmpty ? nil : String(notes.prefix(40)),
                notes: notes.isEmpty ? nil : notes,
                durationMinutes: nil,
                scheduledAt: date,
                expectedAttendance: expectedAttendance,
                lowKey: lowKey,
                visibility: isPublic ? .publicAnon : .closeFriends,
                threshold: expectedAttendance
            )
            _ = try await contributions.createContribution(new)
            createdPlaceId = placeId
            didSucceed = true
        } catch {
            print("[Create] FAILED: \(error)")
            errorMessage = "Couldn't create that: \(error.localizedDescription)"
        }
    }

    func reset() {
        didSucceed = false
        activity = ""
        activityQuery = ""
        notes = ""
        expectedAttendance = 6
        isPublic = true
        lowKey = false
        date = Date().addingTimeInterval(3600)
    }
}
