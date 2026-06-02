import SwiftUI
import CoreLocation

/// Create flow (Section 5/6). "Happening now" uses the user's real GPS; "Plan for later"
/// lets them search/pick any location. Activity, notes, attendance, public/private.
struct CreateView: View {
    @EnvironmentObject private var services: ServiceContainer
    @EnvironmentObject private var router: AppRouter
    @StateObject private var vm = CreateViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HSSpacing.xl) {
                    modePicker

                    section("Activity", "What are you doing?") {
                        ActivityPicker(vm: vm)
                    }

                    if vm.mode == .later {
                        section("When", "Pick any future date & time") {
                            DatePicker("Starts", selection: $vm.date,
                                       in: vm.earliestDate...,
                                       displayedComponents: [.date, .hourAndMinute])
                                .datePickerStyle(.compact)
                        }
                    }

                    if vm.mode == .now {
                        section("Where", "Posting at your current location") {
                            currentLocationRow
                        }
                    } else {
                        section("Where", "Search or type a location") {
                            LocationPicker(vm: vm, near: services.location.lastLocation?.coordinate)
                        }
                    }

                    section("Notes", "Add a detail (optional)") {
                        TextField("e.g. bring a white & dark shirt", text: $vm.notes, axis: .vertical)
                            .lineLimit(1...3)
                            .padding(HSSpacing.md)
                            .background(RoundedRectangle(cornerRadius: HSRadius.chip).fill(HSColor.chipIdle))
                    }

                    if vm.mode == .later {
                        section("Expected turnout", nil) {
                            Stepper("~\(vm.expectedAttendance) people", value: $vm.expectedAttendance, in: 2...50)
                        }
                    }

                    visibilityToggle
                    lowKeyToggle
                }
                .padding(HSSpacing.lg)
                .padding(.bottom, 90)
            }
            .navigationTitle("Create")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { confirmBar }
        }
        .task {
            vm.configure(contributions: services.contributions)
            // Make sure we have GPS ready for "Happening now".
            if services.location.authorizationStatus == .notDetermined { services.location.requestWhenInUse() }
            else if services.location.isAuthorized { services.location.requestOneShotLocation() }
            vm.currentLocation = services.location.lastLocation?.coordinate
        }
        .onReceive(services.location.$lastLocation) { vm.currentLocation = $0?.coordinate }
        .alert("Couldn't create", isPresented: Binding(
            get: { vm.errorMessage != nil }, set: { if !$0 { vm.errorMessage = nil } })) {
            Button("OK") { vm.errorMessage = nil }
        } message: { Text(vm.errorMessage ?? "") }
        .alert(vm.lastWasPlanned ? "Planned!" : "You're on the map", isPresented: $vm.didSucceed) {
            Button("View it") {
                router.focusPlaceId = vm.createdPlaceId   // Map will select + center on it
                router.selectedTab = .map
                vm.reset()
            }
            Button("Done", role: .cancel) { vm.reset() }
        } message: {
            Text(successMessage)
        }
    }

    private var successMessage: String {
        if vm.lastWasPlanned {
            let where_ = vm.chosen?.displayName ?? "your spot"
            return "Your session at \(where_) is in Planned. Invite friends to hit the turnout."
        }
        return "You're on the map at your current location. Tap Heat anytime to keep it alive."
    }

    // MARK: - Pieces

    private var modePicker: some View {
        Picker("Mode", selection: $vm.mode) {
            ForEach(CreateViewModel.Mode.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    private var currentLocationRow: some View {
        HStack(spacing: HSSpacing.sm) {
            Image(systemName: "location.fill").foregroundStyle(HSColor.liveHeat)
            Text(vm.currentLocation != nil ? "Your current location"
                                           : "Enable location to post here")
                .foregroundStyle(vm.currentLocation != nil ? HSColor.textPrimary : HSColor.textSecondary)
            Spacer()
        }
        .font(HSFont.body())
        .padding(HSSpacing.md)
        .background(RoundedRectangle(cornerRadius: HSRadius.chip).fill(HSColor.chipIdle))
    }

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
            title: vm.isSubmitting ? "Posting…"
                 : (vm.mode == .now ? "I'm here now" : "Plan this"),
            isEnabled: vm.canConfirm,
            tint: vm.mode == .now ? HSColor.liveHeat : HSColor.plannedHeat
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
