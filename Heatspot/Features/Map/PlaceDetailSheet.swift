import SwiftUI
import CoreLocation

/// Bottom sheet shown when a hotspot/blob/pill is tapped (Section 6). Place-level only.
/// Shows people there now, categories, planned events, Join + Directions — and, for heat
/// the current user created, owner actions (Edit, Remove My Heat / Cancel Plan).
struct PlaceDetailSheet: View {
    let place: Place
    let aggregate: HeatAggregate?
    let planned: [PlannedEvent]
    let youHere: Bool
    /// My own active contributions at this place (drives owner actions).
    var myContributions: [Contribution] = []
    let onJoin: () -> Void
    let onToggleInterest: (PlannedEvent) -> Void
    var onRemoveMyHeat: () -> Void = {}
    var onCancelPlan: (UUID) -> Void = { _ in }
    var onSaveEdit: (UUID, String, Date?) -> Void = { _, _, _ in }

    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    @State private var confirmRemoveHeat = false
    @State private var confirmCancelEvent: PlannedEvent?
    @State private var editing: EditTarget?

    private var meetsK: Bool { aggregate?.meetsKAnonymity ?? false }
    private var myLive: [Contribution] { myContributions.filter { $0.kind == .live } }
    private var myPlannedIds: Set<UUID> { Set(myContributions.filter { $0.kind == .planned }.map(\.id)) }
    private var iOwnLiveHeat: Bool { !myLive.isEmpty }
    private var categories: [String] {
        let live = aggregate?.dominantTags ?? []
        let fromPlanned = planned.flatMap { $0.activityTags }
        return Array(Set(live + fromPlanned))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HSSpacing.lg) {
                header
                statusRow
                if !categories.isEmpty { categorySection }
                plannedSection
                Spacer(minLength: HSSpacing.sm)
            }
            .padding(HSSpacing.lg)
            .padding(.bottom, HSSpacing.xxl)
        }
        .safeAreaInset(edge: .bottom) { actionBar }
        .alert("Remove this heat?", isPresented: $confirmRemoveHeat) {
            Button("Remove My Heat", role: .destructive) { onRemoveMyHeat(); dismiss() }
            Button("Keep", role: .cancel) {}
        } message: { Text("Are you sure you want to remove this heat?") }
        .alert("Cancel this plan?",
               isPresented: Binding(get: { confirmCancelEvent != nil },
                                    set: { if !$0 { confirmCancelEvent = nil } })) {
            Button("Cancel Plan", role: .destructive) {
                if let e = confirmCancelEvent { onCancelPlan(e.id) }
                confirmCancelEvent = nil
            }
            Button("Keep", role: .cancel) { confirmCancelEvent = nil }
        } message: { Text("Are you sure you want to remove this heat?") }
        .sheet(item: $editing) { target in
            EditHeatSheet(target: target) { activity, date in
                onSaveEdit(target.id, activity, date)
                editing = nil
            }
            .presentationDetents([.medium])
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(place.name).font(HSFont.largeTitle())
            Text(place.type.rawValue.capitalized + (place.region.map { " · \($0)" } ?? ""))
                .font(HSFont.caption()).foregroundStyle(HSColor.textSecondary)
        }
    }

    private var statusRow: some View {
        HStack(spacing: HSSpacing.sm) {
            Circle().fill(meetsK ? HSColor.liveHeat : HSColor.textTertiary)
                .frame(width: 12, height: 12)
            Text(statusText).font(HSFont.headline())
            Spacer()
        }
        .padding(HSSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: HSRadius.card).fill(HSColor.surfaceElevated))
    }

    private var statusText: String {
        let n = aggregate?.liveCount ?? 0
        if n >= AppEnvironment.kAnonymity { return "About \(n) people here now" }
        if youHere { return n <= 1 ? "You're here now" : "You + \(n - 1) here now" }
        if n >= 1 { return "\(n) here now" }
        return "Quiet right now"
    }

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: HSSpacing.sm) {
            Text("What's happening").font(HSFont.headline())
            FlowTags(tags: categories)
        }
    }

    private var plannedSection: some View {
        VStack(alignment: .leading, spacing: HSSpacing.sm) {
            Text("Planned here").font(HSFont.headline())
            if planned.isEmpty {
                Text("Nothing planned yet. Tap Create to start something.")
                    .font(HSFont.callout()).foregroundStyle(HSColor.textSecondary)
            } else {
                ForEach(planned) { event in plannedRow(event) }
            }
        }
    }

    private func plannedRow(_ event: PlannedEvent) -> some View {
        let mine = myPlannedIds.contains(event.id)
        return HStack(spacing: HSSpacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(event.scheduledAt.formatted(date: .abbreviated, time: .shortened))
                    .font(HSFont.headline())
                Text("\(event.primaryTagLabel) · \(event.interestedCount) interested")
                    .font(HSFont.caption()).foregroundStyle(HSColor.textSecondary)
            }
            Spacer()
            if mine {
                Button("Edit") { editing = EditTarget(from: event) }
                    .font(HSFont.caption()).foregroundStyle(HSColor.textPrimary)
                Button("Cancel Plan") { confirmCancelEvent = event }
                    .font(HSFont.caption().weight(.semibold)).foregroundStyle(.red)
            } else {
                Button { onToggleInterest(event) } label: {
                    Text(event.viewerInterested ? "Going ✓" : "Interested")
                        .font(HSFont.pill())
                        .foregroundStyle(event.viewerInterested ? HSColor.accentOnDark : HSColor.textPrimary)
                        .padding(.horizontal, HSSpacing.md).padding(.vertical, HSSpacing.sm)
                        .background(Capsule().fill(event.viewerInterested ? HSColor.chipSelected : HSColor.chipIdle))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(HSSpacing.md)
        .background(RoundedRectangle(cornerRadius: HSRadius.card).fill(HSColor.surfaceElevated))
    }

    // MARK: - Action bar

    private var actionBar: some View {
        HStack(spacing: HSSpacing.md) {
            if iOwnLiveHeat {
                Button(action: { confirmRemoveHeat = true }) {
                    Label("Remove My Heat", systemImage: "flame.slash")
                        .font(HSFont.headline()).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, HSSpacing.md)
                        .background(Capsule().fill(Color.red))
                }
                .buttonStyle(.plain)
                circleButton("pencil") {
                    if let c = myLive.first { editing = EditTarget(from: c) }
                }
            } else {
                Button(action: { onJoin(); dismiss() }) {
                    Text(youHere ? "You're in ✓" : "I'm here / Join")
                        .font(HSFont.headline()).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, HSSpacing.md)
                        .background(Capsule().fill(HSColor.liveHeat))
                }
                .buttonStyle(.plain)
            }
            circleButton("arrow.triangle.turn.up.right.diamond.fill", action: openDirections)
                .accessibilityLabel("Directions")
        }
        .padding(.horizontal, HSSpacing.lg).padding(.vertical, HSSpacing.md)
        .background(.ultraThinMaterial)
    }

    private func circleButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold)).foregroundStyle(HSColor.textPrimary)
                .frame(width: 52, height: 52)
                .background(Circle().fill(HSColor.surfaceElevated))
        }
        .buttonStyle(.plain)
    }

    private func openDirections() {
        let name = place.name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        if let url = URL(string: "http://maps.apple.com/?daddr=\(place.latitude),\(place.longitude)&q=\(name)") {
            openURL(url)
        }
    }
}

// MARK: - Edit

/// Identifies which contribution is being edited.
struct EditTarget: Identifiable {
    let id: UUID
    let kind: ContributionKind
    let activity: String
    let scheduledAt: Date?

    init(from c: Contribution) {
        id = c.id; kind = c.kind
        activity = c.activityTags.first ?? ""; scheduledAt = c.scheduledAt
    }
    init(from e: PlannedEvent) {
        id = e.id; kind = .planned
        activity = e.activityTags.first ?? ""; scheduledAt = e.scheduledAt
    }
}

private struct EditHeatSheet: View {
    let target: EditTarget
    let onSave: (String, Date?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var activity: String
    @State private var date: Date

    init(target: EditTarget, onSave: @escaping (String, Date?) -> Void) {
        self.target = target; self.onSave = onSave
        _activity = State(initialValue: target.activity.isEmpty ? "" : Activity.label(target.activity))
        _date = State(initialValue: target.scheduledAt ?? Date())
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: HSSpacing.lg) {
                VStack(alignment: .leading, spacing: HSSpacing.sm) {
                    Text("Activity").font(HSFont.headline())
                    TextField("Activity", text: $activity)
                        .padding(HSSpacing.md)
                        .background(RoundedRectangle(cornerRadius: HSRadius.chip).fill(HSColor.chipIdle))
                }
                if target.kind == .planned {
                    VStack(alignment: .leading, spacing: HSSpacing.sm) {
                        Text("When").font(HSFont.headline())
                        DatePicker("Starts", selection: $date, in: Date()...,
                                   displayedComponents: [.date, .hourAndMinute])
                            .datePickerStyle(.compact)
                    }
                }
                Spacer()
            }
            .padding(HSSpacing.lg)
            .navigationTitle("Edit").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        onSave(activity, target.kind == .planned ? date : nil)
                        dismiss()
                    }.fontWeight(.semibold)
                }
            }
        }
    }
}

/// Simple wrapping tag row used for activity categories.
private struct FlowTags: View {
    let tags: [String]
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: HSSpacing.sm)],
                  alignment: .leading, spacing: HSSpacing.sm) {
            ForEach(tags, id: \.self) { tag in HSPill(text: Activity.label(tag)) }
        }
    }
}
