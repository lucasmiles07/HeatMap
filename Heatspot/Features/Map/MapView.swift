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
                } else if !hasSeenHeatTip {
                    HeatTooltip { withAnimation { hasSeenHeatTip = true } }
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer()
            }
            .padding(.horizontal, HSSpacing.lg)
            .padding(.top, HSSpacing.sm)

            // Left-side quick Heat button (one tap, no form).
            VStack {
                Spacer()
                HStack {
                    QuickHeatButton(action: tapQuickHeat)
                    Spacer()
                }
                Spacer()
            }
            .padding(.leading, HSSpacing.lg)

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

            // Clean empty state when there's no activity (incl. your own) yet.
            if vm.loaded && vm.redHeat.isEmpty && vm.bluePlanned.isEmpty {
                NoActivityCard { router.selectedTab = .create }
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
                onJoin: { Task { await vm.joinPlace(place.id) } },
                onToggleInterest: { event in Task { await vm.toggleInterest(event) } }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .onAppear {
            vm.configure(heat: services.heat, contributions: services.contributions)
            vm.onAppear()
            mapController.onRecenterWithoutLocation = { startLocation() }
            startLocation()
        }
        .onDisappear { vm.onDisappear() }
        // Location-first: react to permission + location updates.
        .onReceive(services.location.$authorizationStatus) { status in
            locStatus = status
            if locationAllowed, status == .authorizedWhenInUse || status == .authorizedAlways {
                services.location.requestOneShotLocation()
            }
        }
        .onReceive(services.location.$lastLocation) { loc in
            guard let loc, locationAllowed else { return }
            mapController.userLocation = loc.coordinate   // recenter button targets the user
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
        case .authorizedWhenInUse, .authorizedAlways: services.location.requestOneShotLocation()
        default: break
        }
    }

    private func tapQuickHeat() {
        guard locationAllowed else { vm.toast = "Turn on location to add heat"; return }
        if let loc = services.location.lastLocation {
            Task { await vm.quickHeat(at: loc.coordinate) }
        } else if services.location.isAuthorized {
            pendingQuickHeat = true
            services.location.requestOneShotLocation()
            vm.toast = "Getting your location…"
        } else {
            pendingQuickHeat = true
            services.location.requestWhenInUse()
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

// MARK: - Quick heat button (left side)

private struct QuickHeatButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: "flame.fill").font(.system(size: 22, weight: .bold))
                Text("Heat").font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(width: 60, height: 60)
            .background(Circle().fill(HSColor.liveHeat))
            .shadow(color: HSColor.liveHeat.opacity(0.5), radius: 10, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add heat at my location")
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
        .background(RoundedRectangle(cornerRadius: HSRadius.card, style: .continuous).fill(HSColor.surface))
        .hsSoftShadow()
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

            // Recenter on Mercer Island.
            Button { controller.recenter() } label: {
                Image(systemName: "location.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(HSColor.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(HSColor.surface))
                    .hsPillShadow()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Recenter on Mercer Island")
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
