import SwiftUI
import CoreLocation

/// Map home (Section 6). Location-first: auto-centers on the user, shows live (red) +
/// planned (blue) heat, a left-side quick-Heat button, zoom/recenter, and Create.
struct MapView: View {
    @EnvironmentObject private var services: ServiceContainer
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var vm = MapViewModel()
    @StateObject private var mapController = MapController()

    /// Show the heat explainer once per install.
    @AppStorage("hasSeenHeatTip") private var hasSeenHeatTip = false

    @State private var locStatus: CLAuthorizationStatus = .notDetermined
    @State private var centeredOnUser = false
    @State private var pendingQuickHeat = false
    @State private var lowAccuracy = false
    @State private var noActivityDismissed = false
    @State private var dismissedAt: CLLocation?

    private var locationAllowed: Bool { services.auth.currentProfile?.locationVisible ?? true }
    private var canShowUserDot: Bool {
        locationAllowed && (locStatus == .authorizedWhenInUse || locStatus == .authorizedAlways)
    }

    var body: some View {
        ZStack {
            mapLayer
                .ignoresSafeArea()

            // Top: title + legend, then the location banner / one-time tooltip.
            VStack(spacing: HSSpacing.sm) {
                header
                if locStatus == .denied || locStatus == .restricted {
                    LocationDeniedBanner()
                } else if lowAccuracy {
                    InfoBanner(icon: "location.magnifyingglass", text: "Finding more accurate GPS…")
                } else if !hasSeenHeatTip {
                    HeatTooltip { withAnimation { hasSeenHeatTip = true } }
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer()
            }
            .padding(.horizontal, HSSpacing.lg)
            .padding(.top, HSSpacing.sm)

            // Bottom-LEFT quick Heat button (above the tab bar; mirrors Create on the right).
            VStack {
                Spacer()
                HStack {
                    QuickHeatButton(isActive: vm.activeQuickHeatId != nil) {
                        if vm.activeQuickHeatId != nil {
                            Task { await vm.cancelQuickHeat() }
                        } else {
                            tapQuickHeat()
                        }
                    }
                    Spacer()
                }
            }
            .padding(.leading, HSSpacing.lg)
            .padding(.bottom, HSSpacing.xl)

            // Transient confirmation / cooldown toast.
            if let toast = vm.toast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(HSFont.callout()).foregroundStyle(.white)
                        .padding(.horizontal, HSSpacing.lg).padding(.vertical, HSSpacing.sm)
                        .background(Capsule().fill(Color.black.opacity(0.8)))
                        .padding(.bottom, 130)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }

            // Clean empty state when there's no activity (incl. your own) yet — dismissible.
            if vm.loaded && !noActivityDismissed && vm.redHeat.isEmpty && vm.bluePlanned.isEmpty {
                NoActivityCard(
                    onCreate: { router.selectedTab = .create },
                    onClose: { withAnimation { noActivityDismissed = true }
                               dismissedAt = services.location.lastLocation }
                )
                .padding(.horizontal, HSSpacing.xl)
            }

            // Bottom-trailing controls: zoom, recenter, and the Create button.
            VStack(alignment: .trailing, spacing: HSSpacing.md) {
                Spacer()
                MapControls(controller: mapController)
                CreateButton { router.selectedTab = .create }
            }
            .padding(.trailing, HSSpacing.lg)
            .padding(.bottom, HSSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .sheet(item: $vm.selectedPlace) { place in
            PlaceDetailSheet(
                place: place,
                aggregate: vm.aggregate(for: place.id),
                planned: vm.plannedEvents(at: place.id),
                youHere: vm.isMine(place.id),
                myContributions: vm.myContributions(at: place.id),
                onJoin: { Task { await vm.joinPlace(place.id) } },
                onToggleInterest: { event in Task { await vm.toggleInterest(event) } },
                onRemoveMyHeat: { Task { await vm.removeMyHeat(at: place.id) } },
                onCancelPlan: { id in Task { await vm.cancelPlan(id) } },
                onSaveEdit: { id, activity, date in Task { await vm.editContribution(id, activity: activity, scheduledAt: date) } }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        // After tapping Heat: optionally tag what's happening.
        .sheet(isPresented: $vm.showTagSheet) {
            QuickHeatTagSheet(
                onSave: { tag in Task { await vm.tagQuickHeat(tag) } },
                onSkip: {}
            )
            .presentationDetents([.height(320)])
            .presentationDragIndicator(.visible)
        }
        .onAppear {
            vm.configure(heat: services.heat, contributions: services.contributions)
            vm.onAppear()
            mapController.onRecenterWithoutLocation = { startLocation() }
            startLocation()
        }
        .onDisappear { vm.onDisappear(); services.location.stop() }
        // Location-first: react to permission + location updates.
        .onReceive(services.location.$authorizationStatus) { status in
            locStatus = status
            if locationAllowed, status == .authorizedWhenInUse || status == .authorizedAlways {
                services.location.start()
            }
        }
        .onReceive(services.location.$lastLocation) { loc in
            guard let loc, locationAllowed else { return }
            mapController.userLocation = loc.coordinate   // recenter button targets the user
            lowAccuracy = loc.horizontalAccuracy > 100    // "Finding more accurate GPS…"
            // Re-allow the empty-state popup if the user moved a significant distance.
            if noActivityDismissed, let from = dismissedAt, loc.distance(from: from) > 500 {
                noActivityDismissed = false
                dismissedAt = nil
            }
            if pendingQuickHeat {
                pendingQuickHeat = false
                Task { await vm.quickHeat(at: loc.coordinate) }
            } else if !centeredOnUser {
                centeredOnUser = true
                vm.focusRequest = MapFocus(coordinate: loc.coordinate, zoom: MapDefaults.userZoom)
            }
        }
        // Auto-dismiss the toast.
        .onChange(of: vm.toast) { _, newValue in
            guard newValue != nil else { return }
            Task { try? await Task.sleep(nanoseconds: 2_200_000_000); withAnimation { vm.toast = nil } }
        }
        // Create → "View it": pull the new item, select + center on it.
        .onChange(of: router.focusPlaceId) { _, placeId in
            guard let placeId else { return }
            Task {
                await vm.focusAfterCreate(placeId)
                router.focusPlaceId = nil
            }
        }
        // Animate the camera whenever a focus is requested.
        .onChange(of: vm.focusRequest) { _, req in
            if let req { mapController.focus(req) }
        }
    }

    // MARK: - Location & quick heat

    private func startLocation() {
        guard locationAllowed else { return }
        switch services.location.authorizationStatus {
        case .notDetermined: services.location.requestWhenInUse()
        case .authorizedWhenInUse, .authorizedAlways: services.location.start() // continuous, precise
        default: break
        }
    }

    private func tapQuickHeat() {
        // 1) If we already have a fix, use it (any accuracy — just drop the heat).
        if let loc = services.location.lastLocation {
            Task { await vm.quickHeat(at: loc.coordinate) }
            return
        }
        // 2) No fix yet. On the simulator (no location set) fall back so it always works.
        if MapDefaults.hasSimulatorFallback {
            Task { await vm.quickHeat(at: MapDefaults.simulatorFallback) }
            return
        }
        // 3) On device: request a fix and place the heat as soon as it arrives.
        switch services.location.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            pendingQuickHeat = true
            services.location.requestOneShotLocation()
            vm.toast = "Getting your location…"
        case .notDetermined:
            pendingQuickHeat = true
            services.location.requestWhenInUse()
        default:
            vm.toast = "Turn on location in Settings to add heat"
        }
    }

    @ViewBuilder
    private var mapLayer: some View {
        #if canImport(GoogleMaps)
        if AppEnvironment.isGoogleMapsConfigured {
            GoogleMapView(
                center: vm.center,
                liveHeat: vm.redHeat,       // live + started events → red
                planned: vm.bluePlanned,    // future events → blue
                showLive: vm.showLive,
                showPlanned: vm.showPlanned,
                showUserLocation: canShowUserDot,
                colorScheme: colorScheme,
                controller: mapController,
                onTapPlace: { vm.selectPlace(id: $0) },
                onTapPlanned: { vm.selectPlanned(eventId: $0) },
                onTapCoordinate: { vm.selectNearest(to: $0) }
            )
        } else {
            MapSetupPlaceholder()
        }
        #else
        MapSetupPlaceholder()
        #endif
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Heatspot")
                    .font(HSFont.title())
                    .foregroundStyle(HSColor.textPrimary)
                Text("Where everyone is right now")
                    .font(HSFont.caption())
                    .foregroundStyle(HSColor.textSecondary)
            }
            .padding(.horizontal, HSSpacing.md)
            .padding(.vertical, HSSpacing.sm)
            .background(Capsule().fill(HSColor.surface.opacity(0.92)))
            .hsPillShadow()

            Spacer()
            HeatLegend()
        }
    }
}

// MARK: - Tag-your-heat sheet (after tapping Heat)

private struct QuickHeatTagSheet: View {
    let onSave: (String) -> Void
    let onSkip: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }
    private var matches: [(value: String, label: String)] {
        Array(Activity.filtered(query).prefix(10))
    }
    private var showCustom: Bool {
        let q = Activity.normalize(trimmed)
        return !q.isEmpty && !matches.contains { $0.value == q }
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: HSSpacing.md) {
                Text("Tag what's happening (optional)")
                    .font(HSFont.headline()).foregroundStyle(HSColor.textSecondary)
                HStack(spacing: HSSpacing.sm) {
                    Image(systemName: "magnifyingglass").foregroundStyle(HSColor.textSecondary)
                    TextField("Search or type an activity", text: $query)
                        .autocorrectionDisabled().submitLabel(.done)
                        .onSubmit { if !trimmed.isEmpty { commit(Activity.normalize(trimmed)) } }
                }
                .padding(HSSpacing.md)
                .background(RoundedRectangle(cornerRadius: HSRadius.chip).fill(HSColor.chipIdle))

                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: HSSpacing.sm)],
                              alignment: .leading, spacing: HSSpacing.sm) {
                        if showCustom {
                            chip("Use “\(trimmed)”") { commit(Activity.normalize(trimmed)) }
                        }
                        ForEach(matches, id: \.value) { item in
                            chip(item.label) { commit(item.value) }
                        }
                    }
                }
            }
            .padding(HSSpacing.lg)
            .navigationTitle("Your heat").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Skip") { onSkip(); dismiss() }
                }
            }
        }
    }

    private func chip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(HSFont.caption().weight(.medium)).foregroundStyle(HSColor.textPrimary)
                .padding(.horizontal, HSSpacing.md).padding(.vertical, 7)
                .background(Capsule().fill(HSColor.chipIdle))
        }
        .buttonStyle(.plain)
    }

    private func commit(_ value: String) {
        guard !value.isEmpty else { return }
        onSave(value)
        dismiss()
    }
}

// MARK: - Quick heat button (left side)

private struct QuickHeatButton: View {
    let isActive: Bool   // already contributed → show "Cancel Heat"
    let action: () -> Void
    private var tint: Color { isActive ? Color(red: 0.62, green: 0.13, blue: 0.18) : HSColor.liveHeat }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: isActive ? "flame.slash.fill" : "flame.fill")
                    .font(.system(size: 17, weight: .bold))
                Text(isActive ? "Cancel Heat" : "Heat").font(HSFont.headline())
            }
            .foregroundStyle(.white)
            .padding(.horizontal, HSSpacing.lg).padding(.vertical, HSSpacing.md)
            .background(Capsule().fill(tint))
            .shadow(color: tint.opacity(0.5), radius: 10, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isActive ? "Cancel my heat" : "Add heat at my location")
    }
}

// MARK: - Small info banner (e.g. low GPS accuracy)

private struct InfoBanner: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(spacing: HSSpacing.sm) {
            Image(systemName: icon).foregroundStyle(HSColor.liveHeat)
            Text(text).font(HSFont.caption()).foregroundStyle(HSColor.textPrimary)
            Spacer(minLength: 0)
        }
        .padding(HSSpacing.md)
        .background(RoundedRectangle(cornerRadius: HSRadius.card, style: .continuous).fill(HSColor.surface))
        .hsSoftShadow()
        .allowsHitTesting(false)
    }
}

// MARK: - Location denied banner

private struct LocationDeniedBanner: View {
    @Environment(\.openURL) private var openURL
    var body: some View {
        HStack(spacing: HSSpacing.sm) {
            Image(systemName: "location.slash.fill").foregroundStyle(HSColor.liveHeat)
            Text("Turn on location to see what's happening near you.")
                .font(HSFont.caption()).foregroundStyle(HSColor.textPrimary)
            Spacer(minLength: 0)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .font(HSFont.caption().weight(.semibold)).foregroundStyle(HSColor.liveHeat)
        }
        .padding(HSSpacing.md)
        .background(RoundedRectangle(cornerRadius: HSRadius.card, style: .continuous).fill(HSColor.surface))
        .hsSoftShadow()
    }
}

// MARK: - Empty state ("No active spots yet")

private struct NoActivityCard: View {
    let onCreate: () -> Void
    let onClose: () -> Void
    var body: some View {
        VStack(spacing: HSSpacing.sm) {
            Text("🔥").font(.system(size: 40))
            Text("No active spots yet").font(HSFont.headline())
            Text("Nobody's checked in around here right now. Be the first — start something and friends will see it light up.")
                .font(HSFont.callout())
                .foregroundStyle(HSColor.textSecondary)
                .multilineTextAlignment(.center)
            Button(action: onCreate) {
                Text("Create")
                    .font(HSFont.headline()).foregroundStyle(.white)
                    .padding(.horizontal, HSSpacing.xl).padding(.vertical, HSSpacing.md)
                    .background(Capsule().fill(HSColor.liveHeat))
            }
            .buttonStyle(.plain)
            .padding(.top, HSSpacing.xs)
        }
        .padding(HSSpacing.xl)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: HSRadius.card, style: .continuous).fill(HSColor.surface))
        .hsSoftShadow()
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(HSColor.textTertiary)
                    .padding(HSSpacing.sm)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
    }
}

// MARK: - Heat explainer tooltip (one-time)

private struct HeatTooltip: View {
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: HSSpacing.sm) {
            Text("🔥")
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text("Hotter areas = more people & activity")
                    .font(HSFont.headline())
                    .foregroundStyle(HSColor.textPrimary)
                Text("Tap a glowing spot to see what's happening there right now.")
                    .font(HSFont.caption())
                    .foregroundStyle(HSColor.textSecondary)
            }
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(HSColor.textTertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(HSSpacing.md)
        .background(RoundedRectangle(cornerRadius: HSRadius.card, style: .continuous)
            .fill(HSColor.surface))
        .hsSoftShadow()
    }
}

// MARK: - Map controls (zoom + recenter)

private struct MapControls: View {
    @ObservedObject var controller: MapController

    var body: some View {
        VStack(spacing: HSSpacing.sm) {
            // Zoom +/- grouped in one capsule.
            VStack(spacing: 0) {
                controlButton("plus") { controller.zoomIn() }
                Divider().frame(width: 28)
                controlButton("minus") { controller.zoomOut() }
            }
            .background(Capsule().fill(HSColor.surface))
            .hsPillShadow()

            // Recenter on the user's real location (requests it if not known yet).
            Button { controller.recenter() } label: {
                Image(systemName: "location.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(HSColor.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(HSColor.surface))
                    .hsPillShadow()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Recenter on my location")
        }
    }

    private func controlButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(HSColor.textPrimary)
                .frame(width: 44, height: 40)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Prominent Create button

private struct CreateButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: HSSpacing.sm) {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .bold))
                Text("Create")
                    .font(HSFont.headline())
            }
            .foregroundStyle(.white)
            .padding(.horizontal, HSSpacing.lg)
            .padding(.vertical, HSSpacing.md)
            .background(Capsule().fill(HSColor.liveHeat))
            .shadow(color: HSColor.liveHeat.opacity(0.45), radius: 10, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Create a spot or planned session")
    }
}

// MARK: - Legend

private struct HeatLegend: View {
    var body: some View {
        HStack(spacing: HSSpacing.md) {
            legendDot(HSColor.liveHeat, "Now")
            legendDot(HSColor.plannedHeat, "Planned")
        }
        .padding(.horizontal, HSSpacing.md)
        .padding(.vertical, HSSpacing.sm)
        .background(Capsule().fill(HSColor.surface.opacity(0.92)))
        .hsPillShadow()
    }

    private func legendDot(_ color: Color, _ label: String) -> some View {
        HStack(spacing: HSSpacing.xs) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).font(HSFont.caption()).foregroundStyle(HSColor.textSecondary)
        }
    }
}

/// Shown when the Google Maps key isn't set yet (Section 14). Keeps the app runnable.
struct MapSetupPlaceholder: View {
    var body: some View {
        ZStack {
            HSColor.surfaceElevated
            VStack(spacing: HSSpacing.md) {
                Image(systemName: "map")
                    .font(.system(size: 44))
                    .foregroundStyle(HSColor.textTertiary)
                Text("Add your Google Maps key")
                    .font(HSFont.headline())
                Text("Copy Secrets.example.plist → Secrets.plist and set GOOGLE_MAPS_API_KEY.\nSee README for setup.")
                    .font(HSFont.callout())
                    .foregroundStyle(HSColor.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(HSSpacing.xl)
        }
    }
}

#Preview {
    MapView()
        .environmentObject(ServiceContainer())
        .environmentObject(AppRouter())
}
