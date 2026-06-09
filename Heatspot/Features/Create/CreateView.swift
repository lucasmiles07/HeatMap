import SwiftUI
import CoreLocation

/// Create flow (Section 5/6) — **plan a future event**. Pick what, when, and where (via
/// Google Places). Live "happening now" heat is added with the Heat button on the map.
struct CreateView: View {
    @EnvironmentObject private var services: ServiceContainer
    @EnvironmentObject private var router: AppRouter
    @StateObject private var vm = CreateViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HSSpacing.xl) {
                    section("Activity", "What are you planning?") {
                        ActivityPicker(vm: vm,
                                       interests: services.auth.currentProfile?.interests.map(\.rawValue) ?? [])
                    }

                    section("When", "Pick any future date & time") {
                        DatePicker("Starts", selection: $vm.date,
                                   in: vm.earliestDate...,
                                   displayedComponents: [.date, .hourAndMinute])
                            .datePickerStyle(.compact)
                    }

                    section("Where", "Search a location") {
                        LocationPicker(vm: vm, near: services.location.lastLocation?.coordinate)
                    }

                    section("Notes", "Add a detail (optional)") {
                        TextField("e.g. bring a white & dark shirt", text: $vm.notes, axis: .vertical)
                            .lineLimit(1...3)
                            .padding(HSSpacing.md)
                            .background(RoundedRectangle(cornerRadius: HSRadius.chip).fill(HSColor.chipIdle))
                    }

                    section("Expected turnout", nil) {
                        Stepper("~\(vm.expectedAttendance) people", value: $vm.expectedAttendance, in: 2...50)
                    }

                    visibilityToggle
                    lowKeyToggle
                }
                .padding(HSSpacing.lg)
                .padding(.bottom, 90)
            }
            .navigationTitle("Plan something")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { confirmBar }
        }
        .task {
            vm.configure(contributions: services.contributions)
            // Get a fix so the location search can bias to the user.
            if services.location.authorizationStatus == .notDetermined { services.location.requestWhenInUse() }
            else if services.location.isAuthorized { services.location.requestOneShotLocation() }
        }
        .alert("Couldn't create", isPresented: Binding(
            get: { vm.errorMessage != nil }, set: { if !$0 { vm.errorMessage = nil } })) {
            Button("OK") { vm.errorMessage = nil }
        } message: { Text(vm.errorMessage ?? "") }
        .alert("Planned!", isPresented: $vm.didSucceed) {
            Button("View it") {
                router.focusPlaceId = vm.createdPlaceId   // Map will select + center on it
                router.selectedTab = .map
                vm.reset()
            }
            Button("Done", role: .cancel) { vm.reset() }
        } message: {
            Text("Your plan at \(vm.chosen?.displayName ?? "your spot") is up. Invite friends to hit the turnout.")
        }
    }

    // MARK: - Pieces

    private var visibilityToggle: some View {
        Toggle(isOn: $vm.isPublic) {
            VStack(alignment: .leading, spacing: 2) {
                Text(vm.isPublic ? "Public" : "Private").font(HSFont.body())
                Text(vm.isPublic ? "Anyone nearby can see and join"
                                 : "Only your close friends can see this")
                    .font(HSFont.caption()).foregroundStyle(HSColor.textSecondary)
            }
        }
        .tint(HSColor.liveHeat)
    }

    private var lowKeyToggle: some View {
        Toggle(isOn: $vm.lowKey) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Keep it low-key").font(HSFont.body())
                Text("Small group — won't inflate public heat")
                    .font(HSFont.caption()).foregroundStyle(HSColor.textSecondary)
            }
        }
        .tint(HSColor.textPrimary)
    }

    private var confirmBar: some View {
        HSPrimaryButton(
            title: vm.isSubmitting ? "Posting…" : "Plan this",
            isEnabled: vm.canConfirm,
            tint: HSColor.plannedHeat   // planned = blue
        ) {
            Task { await vm.confirm() }
        }
        .padding(.horizontal, HSSpacing.lg)
        .padding(.vertical, HSSpacing.md)
        .background(.ultraThinMaterial)
    }

    private func section<Content: View>(_ title: String, _ subtitle: String?,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: HSSpacing.sm) {
            Text(title).font(HSFont.headline())
            if let subtitle {
                Text(subtitle).font(HSFont.caption()).foregroundStyle(HSColor.textSecondary)
            }
            content()
        }
    }
}

#Preview {
    CreateView()
        .environmentObject(ServiceContainer())
        .environmentObject(AppRouter())
}
