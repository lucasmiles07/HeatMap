import SwiftUI
import CoreLocation

/// Bottom sheet shown when a hotspot/blob/pill is tapped (Section 6). Place-level only.
/// Shows: people there now, activity categories, planned events, and Join + Directions.
struct PlaceDetailSheet: View {
    let place: Place
    let aggregate: HeatAggregate?
    let planned: [PlannedEvent]
    let youHere: Bool
    let onJoin: () -> Void
    let onToggleInterest: (PlannedEvent) -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    private var meetsK: Bool { aggregate?.meetsKAnonymity ?? false }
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
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(place.name).font(HSFont.largeTitle())
            Text(place.type.rawValue.capitalized + (place.region.map { " · \($0)" } ?? ""))
                .font(HSFont.caption())
                .foregroundStyle(HSColor.textSecondary)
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
        // Below K: only the user's own spot is shown (privacy for others).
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
                    .font(HSFont.callout())
                    .foregroundStyle(HSColor.textSecondary)
            } else {
                ForEach(planned) { event in
                    plannedRow(event)
                }
            }
        }
    }

    private func plannedRow(_ event: PlannedEvent) -> some View {
        HStack(spacing: HSSpacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(event.scheduledAt.formatted(date: .abbreviated, time: .shortened))
                    .font(HSFont.headline())
                Text("\(event.primaryTagLabel) · \(event.interestedCount) interested")
                    .font(HSFont.caption())
                    .foregroundStyle(HSColor.textSecondary)
            }
            Spacer()
            Button { onToggleInterest(event) } label: {
                Text(event.viewerInterested ? "Going ✓" : "Interested")
                    .font(HSFont.pill())
                    .foregroundStyle(event.viewerInterested ? HSColor.accentOnDark : HSColor.textPrimary)
                    .padding(.horizontal, HSSpacing.md)
                    .padding(.vertical, HSSpacing.sm)
                    .background(Capsule().fill(event.viewerInterested ? HSColor.chipSelected : HSColor.chipIdle))
            }
            .buttonStyle(.plain)
        }
        .padding(HSSpacing.md)
        .background(RoundedRectangle(cornerRadius: HSRadius.card).fill(HSColor.surfaceElevated))
    }

    // MARK: - Action bar (Join + Directions)

    private var actionBar: some View {
        HStack(spacing: HSSpacing.md) {
            Button(action: { onJoin(); dismiss() }) {
                Text(youHere ? "You're in ✓" : "I'm here / Join")
                    .font(HSFont.headline())
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, HSSpacing.md)
                    .background(Capsule().fill(HSColor.liveHeat))
            }
            .buttonStyle(.plain)

            Button(action: openDirections) {
                Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(HSColor.textPrimary)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(HSColor.surfaceElevated))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Directions")
        }
        .padding(.horizontal, HSSpacing.lg)
        .padding(.vertical, HSSpacing.md)
        .background(.ultraThinMaterial)
    }

    private func openDirections() {
        let lat = place.latitude, lon = place.longitude
        let name = place.name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        if let url = URL(string: "http://maps.apple.com/?daddr=\(lat),\(lon)&q=\(name)") {
            openURL(url)
        }
    }
}

/// Simple wrapping tag row used for activity categories.
private struct FlowTags: View {
    let tags: [String]
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: HSSpacing.sm)],
                  alignment: .leading, spacing: HSSpacing.sm) {
            ForEach(tags, id: \.self) { tag in
                HSPill(text: Activity.label(tag))
            }
        }
    }
}
