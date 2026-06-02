import SwiftUI

/// "Where is everyone right now" (Section 6). Live red heat as a sorted, tappable list.
struct NowView: View {
    @EnvironmentObject private var services: ServiceContainer
    @EnvironmentObject private var router: AppRouter
    @StateObject private var vm = NowViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: HSSpacing.md) {
                    switch vm.phase {
                    case .loading where vm.places.isEmpty:
                        ProgressView().padding(.top, HSSpacing.xxl)
                    case .failed(let msg):
                        EmptyStateView(icon: "wifi.slash", title: "Can't reach Heatspot",
                                       message: msg, actionTitle: "Retry") {
                            Task { await vm.load() }
                        }
                        .padding(.top, HSSpacing.xxl)
                    default:
                        if vm.places.isEmpty {
                            EmptyStateView(
                                icon: "bolt.slash",
                                title: "It's quiet right now",
                                message: "No spots are live yet. Be the first — start something and others will see it.",
                                actionTitle: "Create something"
                            ) { router.selectedTab = .create }
                            .padding(.top, HSSpacing.xxl)
                        }
                        ForEach(vm.places) { place in
                            Button { router.selectedTab = .map } label: {
                                NowRow(place: place, label: vm.heatLabel(for: place))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(HSSpacing.lg)
            }
            .navigationTitle("Now")
            .refreshable { await vm.load() }
        }
        .onAppear {
            vm.configure(heat: services.heat)
            Task { await vm.load() }
        }
    }
}

private struct NowRow: View {
    let place: HeatAggregate
    let label: String

    var body: some View {
        HSCard {
            VStack(alignment: .leading, spacing: HSSpacing.sm) {
                HStack {
                    Text(place.placeName).font(HSFont.headline())
                    Spacer()
                    HStack(spacing: HSSpacing.xs) {
                        Circle().fill(HSColor.liveHeat).frame(width: 8, height: 8)
                        Text(label).font(HSFont.caption()).foregroundStyle(HSColor.textSecondary)
                    }
                }
                Text("About \(place.liveCount) people here now")
                    .font(HSFont.callout())
                    .foregroundStyle(HSColor.textSecondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: HSSpacing.sm) {
                        ForEach(place.dominantTags, id: \.self) { tag in
                            HSPill(text: Activity.label(tag))
                        }
                    }
                }
            }
        }
    }
}

/// Reusable empty/error state with an optional call-to-action (Section 6).
struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: HSSpacing.md) {
            Image(systemName: icon)
                .font(.system(size: 40))
                .foregroundStyle(HSColor.textTertiary)
            Text(title).font(HSFont.headline())
            Text(message)
                .font(HSFont.callout())
                .foregroundStyle(HSColor.textSecondary)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(HSFont.headline())
                        .foregroundStyle(.white)
                        .padding(.horizontal, HSSpacing.xl)
                        .padding(.vertical, HSSpacing.md)
                        .background(Capsule().fill(HSColor.liveHeat))
                }
                .buttonStyle(.plain)
                .padding(.top, HSSpacing.xs)
            }
        }
        .padding(HSSpacing.xl)
    }
}

#Preview {
    NowView()
        .environmentObject(ServiceContainer())
        .environmentObject(AppRouter())
}
