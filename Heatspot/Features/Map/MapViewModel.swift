import Foundation
import CoreLocation
import SwiftUI

/// One animated camera move (Equatable by token so SwiftUI `onChange` fires once).
struct MapFocus: Equatable {
    let token = UUID()
    let coordinate: CLLocationCoordinate2D
    var zoom: Float = 16
    static func == (l: MapFocus, r: MapFocus) -> Bool { l.token == r.token }
}

@MainActor
final class MapViewModel: ObservableObject {
    @Published var liveHeat: [HeatAggregate] = []      // public, k-anonymized heat
    @Published var planned: [PlannedEvent] = []
    @Published var places: [Place] = []
    @Published var myActive: [Contribution] = []        // my own live/planned (always visible to me)
    @Published var center: CLLocationCoordinate2D = MapDefaults.initialCenter
    @Published var selectedPlace: Place?
    @Published var focusRequest: MapFocus?              // drives camera animation
    @Published var showLive = true
    @Published var showPlanned = true
    @Published var loaded = false

    private var heat: HeatService = SupabaseHeatService()
    private var contributions: ContributionService = SupabaseContributionService()
    private var configured = false
    private var updatesTask: Task<Void, Never>?

    private var bounds: RegionBounds {
        RegionBounds(minLat: 47.30, minLon: -122.50, maxLat: 47.80, maxLon: -121.90)
    }

    func configure(heat: HeatService, contributions: ContributionService) {
        guard !configured else { return }
        self.heat = heat
        self.contributions = contributions
        configured = true
    }

    func onAppear() {
        Task { await load() }
        subscribe()
    }

    func onDisappear() {
        updatesTask?.cancel()
        updatesTask = nil
    }

    private func load() async {
        async let live = (try? await heat.fetchHeat(in: bounds)) ?? []
        async let plan = (try? await heat.fetchPlanned(in: bounds)) ?? []
        async let plc = (try? await contributions.places()) ?? []
        liveHeat = await live
        planned = await plan
        places = await plc
        await refreshMine()
        loaded = true
    }

    private func subscribe() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            guard let self else { return }
            for await _ in heat.heatUpdates(in: bounds) {
                self.liveHeat = (try? await self.heat.fetchHeat(in: self.bounds)) ?? self.liveHeat
                self.planned = (try? await self.heat.fetchPlanned(in: self.bounds)) ?? self.planned
                await self.refreshMine()
            }
        }
    }

    private func refreshMine() async {
        myActive = (try? await contributions.myActiveContributions()) ?? []
    }

    // MARK: - What the map actually renders

    /// Public heat PLUS the current user's own active live spots — so a solo check-in is
    /// visible to its creator immediately, even below K (privacy for *others* is unchanged:
    /// their sub-K spots are never returned by the server). Section 4/12.
    var displayHeat: [HeatAggregate] {
        var result = liveHeat
        let publicIds = Set(liveHeat.map(\.placeId))
        let mineLive = myActive.filter { $0.kind == .live }
        let byPlace = Dictionary(grouping: mineLive, by: \.placeId)
        for (placeId, contribs) in byPlace where !publicIds.contains(placeId) {
            guard let p = places.first(where: { $0.id == placeId }) else { continue }
            let tags = Array(Set(contribs.flatMap { $0.activityTags }))
            result.append(HeatAggregate(
                placeId: p.id, placeName: p.name,
                latitude: p.latitude, longitude: p.longitude,
                liveCount: max(1, contribs.count), plannedCount: 0,
                intensity: 0.18,                         // small for one person; grows w/ crowd
                dominantTags: tags, meetsKAnonymity: true // force-render my own
            ))
        }
        return result
    }

    var myPlaceIds: Set<UUID> { Set(myActive.map(\.placeId)) }

    // MARK: - Color by start time (planned/future = blue, happening-now = red)

    /// Planned events whose start time is still in the future → render BLUE.
    var bluePlanned: [PlannedEvent] {
        planned.filter { $0.scheduledAt > Date() }
    }

    /// RED heat = live spots (incl. your own) + planned events whose time has arrived
    /// (start time now or already started → "happening now"). Merged by place.
    var redHeat: [HeatAggregate] {
        var byPlace: [UUID: HeatAggregate] = [:]
        func add(_ a: HeatAggregate) {
            if let ex = byPlace[a.placeId] {
                byPlace[a.placeId] = HeatAggregate(
                    placeId: a.placeId, placeName: ex.placeName,
                    latitude: ex.latitude, longitude: ex.longitude,
                    liveCount: ex.liveCount + a.liveCount, plannedCount: 0,
                    intensity: min(1, max(ex.intensity, a.intensity)),
                    dominantTags: Array(Set(ex.dominantTags + a.dominantTags)),
                    meetsKAnonymity: true)
            } else { byPlace[a.placeId] = a }
        }
        displayHeat.forEach(add)
        for e in planned where e.scheduledAt <= Date() {
            add(HeatAggregate(
                placeId: e.placeId, placeName: e.placeName,
                latitude: e.latitude, longitude: e.longitude,
                liveCount: max(1, e.interestedCount), plannedCount: 0,
                intensity: min(1, 0.18 + Double(e.interestedCount) / 8.0),
                dominantTags: e.activityTags, meetsKAnonymity: true))
        }
        return Array(byPlace.values)
    }

    // MARK: - Selection (every tap opens a sheet)

    func selectPlace(id: UUID) {
        selectedPlace = places.first { $0.id == id } ?? placeFromHeat(id)
    }

    func selectPlanned(eventId: UUID) {
        guard let event = planned.first(where: { $0.id == eventId }) else { return }
        selectPlace(id: event.placeId)
    }

    func selectNearest(to coordinate: CLLocationCoordinate2D) {
        let here = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let nearest = places.min { a, b in
            here.distance(from: CLLocation(latitude: a.latitude, longitude: a.longitude)) <
            here.distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
        }
        guard let nearest else { return }
        let d = here.distance(from: CLLocation(latitude: nearest.latitude, longitude: nearest.longitude))
        if d <= max(nearest.radiusM * 2, 400) { selectedPlace = nearest }
    }

    private func placeFromHeat(_ id: UUID) -> Place? {
        guard let a = displayHeat.first(where: { $0.placeId == id }) else { return nil }
        return Place(id: a.placeId, name: a.placeName, type: .other,
                     latitude: a.latitude, longitude: a.longitude, radiusM: 200, region: nil)
    }

    // MARK: - Detail data + actions

    func aggregate(for placeId: UUID) -> HeatAggregate? {
        redHeat.first { $0.placeId == placeId }
    }

    func plannedEvents(at placeId: UUID) -> [PlannedEvent] {
        planned.filter { $0.placeId == placeId }
    }

    func isMine(_ placeId: UUID) -> Bool { myPlaceIds.contains(placeId) }

    /// My own active contributions at a place (used to show owner actions).
    func myContributions(at placeId: UUID) -> [Contribution] {
        myActive.filter { $0.placeId == placeId }
    }

    // MARK: - Owner: remove / cancel / edit (only your own rows; RLS enforces it)

    /// Remove ALL of my live heat at this place. Only my contributions are deleted — other
    /// people's heat stays, so the spot only disappears if I was the only contributor.
    func removeMyHeat(at placeId: UUID) async {
        let mine = myContributions(at: placeId).filter { $0.kind == .live }
        guard !mine.isEmpty else { return }
        do {
            for c in mine { try await contributions.deleteContribution(c.id) }
            await refreshAfterWrite()
            toast = "Your heat was removed"
        } catch {
            print("[RemoveHeat] FAILED: \(error)")
            toast = "Couldn't remove heat: \(error.localizedDescription)"
        }
    }

    /// Cancel one of my planned events.
    func cancelPlan(_ contributionId: UUID) async {
        do {
            try await contributions.deleteContribution(contributionId)
            await refreshAfterWrite()
            toast = "Plan canceled"
        } catch {
            print("[CancelPlan] FAILED: \(error)")
            toast = "Couldn't cancel: \(error.localizedDescription)"
        }
    }

    /// Edit one of my contributions (activity, and for planned the time).
    func editContribution(_ id: UUID, activity: String, scheduledAt: Date?) async {
        do {
            try await contributions.updateContribution(id, activity: activity, scheduledAt: scheduledAt)
            await refreshAfterWrite()
            toast = "Updated"
        } catch {
            print("[EditHeat] FAILED: \(error)")
            toast = "Couldn't update: \(error.localizedDescription)"
        }
    }

    /// Reuse whatever activity is already happening at the place; no default tag otherwise.
    private func tags(for placeId: UUID) -> [String] {
        aggregate(for: placeId)?.dominantTags
            ?? plannedEvents(at: placeId).first?.activityTags
            ?? []
    }

    func joinPlace(_ placeId: UUID) async {
        let new = NewContribution(
            placeId: placeId, kind: .live, activityTags: tags(for: placeId),
            label: nil, notes: nil, durationMinutes: 60, scheduledAt: nil,
            expectedAttendance: nil, lowKey: false, visibility: .publicAnon, threshold: nil
        )
        _ = try? await contributions.createContribution(new)
        await refreshAfterWrite()
    }

    func toggleInterest(_ event: PlannedEvent) async {
        _ = try? await contributions.toggleInterest(contributionId: event.id)
        planned = (try? await heat.fetchPlanned(in: bounds)) ?? planned
    }

    // MARK: - Quick heat (one tap, no form) + instant cancel

    @Published var toast: String?
    /// The contribution id of the user's current quick heat (drives Heat ↔ Cancel Heat).
    @Published var activeQuickHeatId: UUID?
    /// After adding quick heat, offer to tag it (optional).
    @Published var showTagSheet = false

    /// Add/replace the activity tag on the user's current quick heat.
    func tagQuickHeat(_ tag: String) async {
        guard let id = activeQuickHeatId, !tag.isEmpty else { return }
        do {
            try await contributions.updateContribution(id, activity: tag, scheduledAt: nil)
            await refreshAfterWrite()
            toast = "Tagged \(Activity.label(tag))"
        } catch {
            print("[TagHeat] FAILED: \(error)")
            toast = "Couldn't add tag: \(error.localizedDescription)"
        }
    }

    /// Tap "Cancel Heat" — remove the contribution instantly, no cooldown afterward.
    func cancelQuickHeat() async {
        guard let id = activeQuickHeatId else { return }
        activeQuickHeatId = nil                       // flip the button back immediately
        myActive.removeAll { $0.id == id }            // remove the blob instantly (no wait)
        do {
            try await contributions.cancelQuickHeat(id)
            toast = "Heat removed"
            await refreshAfterWrite()                 // reconcile heat + counts with the server
        } catch {
            print("[CancelHeat] FAILED: \(error)")
            toast = "Couldn't remove heat: \(error.localizedDescription)"
            activeQuickHeatId = id                     // restore on failure
            await refreshMine()
        }
    }

    /// Add heat at the user's REAL GPS coordinate without opening Create. Resolves/creates
    /// the nearest place, inserts a heat contribution (server enforces the 30-min cooldown),
    /// then refreshes the map + stats in place. Never fails silently.
    func quickHeat(at coordinate: CLLocationCoordinate2D) async {
        // Guard against nil/zero coordinates.
        guard CLLocationCoordinate2DIsValid(coordinate),
              !(coordinate.latitude == 0 && coordinate.longitude == 0) else {
            toast = "Couldn't get your location. Try again."
            print("[QuickHeat] invalid coordinate: \(coordinate)")
            return
        }
        do {
            let placeId = try await contributions.findOrCreatePlace(
                name: "Current spot", latitude: coordinate.latitude, longitude: coordinate.longitude)
            let newId = try await contributions.addQuickHeat(
                placeId: placeId, activity: "",   // quick heat has NO tag by default
                latitude: coordinate.latitude, longitude: coordinate.longitude)
            if let newId {
                activeQuickHeatId = newId           // button becomes "Cancel Heat"
                await refreshAfterWrite()           // heat layer + my own spots, in place (no reset)
                focusRequest = MapFocus(coordinate: coordinate, zoom: MapDefaults.userZoom)
                showTagSheet = true                 // offer to tag what's happening (optional)
            } else {
                toast = "You already added heat here recently."
            }
        } catch {
            // Print the exact Supabase error for Xcode; show a readable message.
            print("[QuickHeat] FAILED: \(error)")
            toast = "Couldn't add heat: \(error.localizedDescription)"
        }
    }

    // MARK: - Create → instant show + focus

    /// Called when arriving on the map after a successful Create ("View it"). Self-fetches
    /// the authoritative state (no realtime wait), then selects + centers on the new place.
    func focusAfterCreate(_ placeId: UUID) async {
        await refreshAfterWrite()
        guard let place = places.first(where: { $0.id == placeId }) ?? placeFromHeat(placeId)
        else { return }
        selectedPlace = place
        focusRequest = MapFocus(coordinate: place.coordinate, zoom: 16)
    }

    /// Re-pull places (if needed), my own rows, and public heat/planned right now.
    private func refreshAfterWrite() async {
        // Always refetch places so a just-created CUSTOM place is known (for rendering + focus).
        places = (try? await contributions.places()) ?? places
        await refreshMine()
        liveHeat = (try? await heat.fetchHeat(in: bounds)) ?? liveHeat
        planned = (try? await heat.fetchPlanned(in: bounds)) ?? planned
        loaded = true
    }
}
