import SwiftUI

/// Planned (blue) heat (Section 6). Upcoming sessions with Interested + threshold progress.
struct PlannedView: View {
    @EnvironmentObject private var services: ServiceContainer
    @EnvironmentObject private var router: AppRouter
    @StateObject private var vm = PlannedViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: HSSpacing.md) {
                    switch vm.phase {
                    case .loading where vm.events.isEmpty:
                        ProgressView().padding(.top, HSSpacing.xxl)
                    case .failed(let msg):
                        EmptyStateView(icon: "wifi.slash", title: "Can't reach Heatspot",
                                       message: msg, actionTitle: "Retry") {
                            Task { await vm.load() }
                        }
                        .padding(.top, HSSpacing.xxl)
                    default:
                        if vm.events.isEmpty {
                            EmptyStateView(
                                icon: "calendar.badge.plus",
                                title: "Nothing planned yet",
                                message: "Plan a run, a lift, or a hangout for later — friends can tap Interested.",
                                actionTitle: "Plan something"
                            ) { router.selectedTab = .create }
                            .padding(.top, HSSpacing.xxl)
                        }
                        ForEach(vm.events) { event in
                            PlannedRow(event: event) {
                                Task {
                                    await vm.toggleInterest(event)
                                    syncReminder(for: event.id)
                                }
                            }
                        }
                    }
                }
                .padding(HSSpacing.lg)
            }
            .navigationTitle("Planned")
            .refreshable { await vm.load() }
        }
        .onAppear {
            vm.configure(heat: services.heat, contributions: services.contributions)
            Task { await vm.load() }
        }
    }

    /// Schedule or cancel the local "starts soon" reminder based on RSVP state.
    private func syncReminder(for eventId: UUID) {
        guard let e = vm.events.first(where: { $0.id == eventId }) else {
            services.notifications.cancelEventReminder(eventId: eventId)
            return
        }
        if e.viewerInterested {
            services.notifications.scheduleEventReminder(
                eventId: e.id, title: e.primaryTagLabel, placeName: e.placeName, startsAt: e.scheduledAt)
        } else {
            services.notifications.cancelEventReminder(eventId: e.id)
        }
    }
}

private struct PlannedRow: View {
    let event: PlannedEvent
    let onInterested: () -> Void

    var body: some View {
        HSCard {
            VStack(alignment: .leading, spacing: HSSpacing.sm) {
                HStack {
                    HSPill(text: "\(timeString) · \(event.primaryTagLabel)", isPlanned: true)
                    Spacer()
                    Text(event.placeName)
                        .font(HSFont.caption())
                        .foregroundStyle(HSColor.textSecondary)
                }

                if let progress = event.thresholdProgress, let threshold = event.threshold {
                    VStack(alignment: .leading, spacing: HSSpacing.xs) {
                        ProgressView(value: progress)
                            .tint(HSColor.plannedHeat)
                        Text("\(event.interestedCount) / \(threshold) interested")
                            .font(HSFont.caption())
                            .foregroundStyle(HSColor.textSecondary)
                    }
                } else {
                    Text("\(event.interestedCount) interested")
                        .font(HSFont.caption())
                        .foregroundStyle(HSColor.textSecondary)
                }

                HStack(spacing: HSSpacing.sm) {
                    HSChip(title: event.viewerInterested ? "Interested ✓" : "Interested",
                           isSelected: event.viewerInterested,
                           action: onInterested)
                    ShareLink(item: shareText) {
                        HStack(spacing: HSSpacing.xs) {
                            Image(systemName: "square.and.arrow.up")
                            Text("Invite")
                        }
                        .font(HSFont.pill())
                        .foregroundStyle(HSColor.textPrimary)
                        .padding(.horizontal, HSSpacing.md)
                        .padding(.vertical, HSSpacing.sm)
                        .background(Capsule().fill(HSColor.chipIdle))
                    }
                }
            }
        }
    }

    private var timeString: String {
        event.scheduledAt.formatted(date: .omitted, time: .shortened)
    }

    private var shareText: String {
        "\(event.primaryTagLabel) at \(event.placeName) — \(timeString). Pull up on Heatspot."
    }
}

#Preview {
    PlannedView()
        .environmentObject(ServiceContainer())
        .environmentObject(AppRouter())
}
