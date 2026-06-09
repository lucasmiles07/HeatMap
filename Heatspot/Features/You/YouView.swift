import SwiftUI

/// You tab: profile header, a Heat Score / contribution stats card, your active stuff,
/// and Edit Profile. Light-red accents; blue reserved for planned.
struct YouView: View {
    @EnvironmentObject private var services: ServiceContainer
    @EnvironmentObject private var router: AppRouter
    @AppStorage("hasOnboarded") private var hasOnboarded = false
    @StateObject private var vm = YouViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: HSSpacing.lg) {
                    header
                    statsCard
                    activeSection
                    links
                }
                .padding(HSSpacing.lg)
            }
            .background(HSColor.surface)
            .navigationTitle("You")
        }
        .onAppear {
            vm.configure(auth: services.auth, contributions: services.contributions)
            Task { await vm.load() }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: HSSpacing.md) {
            avatar
            VStack(alignment: .leading, spacing: 2) {
                Text(vm.displayName).font(HSFont.title())
                if let subtitle = vm.subtitle {
                    Text(subtitle).font(HSFont.caption()).foregroundStyle(HSColor.textSecondary)
                }
                Text("@\(vm.handle)").font(HSFont.caption()).foregroundStyle(HSColor.textTertiary)
            }
            Spacer()
        }
    }

    private var avatar: some View {
        Group {
            if let data = vm.profile?.avatarData, let img = UIImage(data: data) {
                Image(uiImage: img).resizable().scaledToFill()
            } else if let s = vm.profile?.avatarURL, let url = URL(string: s) {
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: {
                    Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(HSColor.textTertiary)
                }
            } else {
                Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(HSColor.textTertiary)
            }
        }
        .frame(width: 64, height: 64).clipShape(Circle())
    }

    // MARK: - Stats card

    @ViewBuilder private var statsCard: some View {
        if vm.profile?.showHeatStats ?? true {
            VStack(alignment: .leading, spacing: HSSpacing.md) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Heat Score").font(HSFont.headline())
                    Spacer()
                    Text("\(vm.stats.heatScore)")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(HSColor.liveHeat)
                }
                Divider()
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 2),
                          spacing: HSSpacing.md) {
                    stat("Heat contributed", vm.stats.heatContributed)
                    stat("Spots visited", vm.stats.spotsVisited)
                    stat("Events created", vm.stats.eventsCreated)
                    stat("Planned joins", vm.stats.plannedJoins)
                }
            }
            .padding(HSSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: HSRadius.card, style: .continuous).fill(HSColor.surfaceElevated))
        }
    }

    private func stat(_ label: String, _ value: Int) -> some View {
        HStack(spacing: HSSpacing.sm) {
            Text("\(value)").font(HSFont.headline()).foregroundStyle(HSColor.liveHeat)
            Text(label).font(HSFont.callout()).foregroundStyle(HSColor.textSecondary)
        }
    }

    // MARK: - Active

    private var activeSection: some View {
        VStack(alignment: .leading, spacing: HSSpacing.sm) {
            Text("Active now").font(HSFont.headline()).frame(maxWidth: .infinity, alignment: .leading)
            if vm.activeContributions.isEmpty {
                Button { router.selectedTab = .create } label: {
                    Label("Start something", systemImage: "plus.circle.fill")
                        .foregroundStyle(HSColor.liveHeat)
                }
            } else {
                ForEach(vm.activeContributions) { c in
                    HStack {
                        Image(systemName: c.kind == .planned ? "calendar" : "flame.fill")
                            .foregroundStyle(c.kind == .planned ? HSColor.plannedHeat : HSColor.liveHeat)
                        Text(c.activityTags.first.map(Activity.label) ?? "Session")
                        Spacer()
                        Button("Stop", role: .destructive) { Task { await vm.stop(c) } }
                            .font(HSFont.caption())
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding(HSSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: HSRadius.card, style: .continuous).fill(HSColor.surfaceElevated))
    }

    // MARK: - Links

    private var inviteText: String {
        "Add me on Heatspot — see what's happening near you right now. My username: @\(vm.handle). "
        + "Open in the app: heatspot://add?handle=\(vm.handle)"
    }

    private var links: some View {
        VStack(spacing: HSSpacing.sm) {
            ShareLink(item: inviteText) {
                rowLabel("Invite friends", icon: "person.badge.plus", tint: HSColor.liveHeat)
            }
            NavigationLink {
                ProfileSettingsView(profile: vm.profile) { Task { await vm.load() } }
            } label: {
                rowLabel("Edit profile", icon: "person.crop.circle", tint: HSColor.liveHeat)
            }
            NavigationLink { FriendsView() } label: {
                rowLabel("Friends", icon: "person.2")
            }
            NavigationLink { NotificationSettingsView(notifications: services.notifications) } label: {
                rowLabel("Notifications", icon: "bell")
            }
            Button {
                Task { await services.auth.signOut(); hasOnboarded = false }
            } label: {
                rowLabel("Sign out", icon: "rectangle.portrait.and.arrow.right", tint: HSColor.liveHeat)
            }
        }
    }

    private func rowLabel(_ title: String, icon: String, tint: Color = HSColor.textPrimary) -> some View {
        HStack {
            Label(title, systemImage: icon).foregroundStyle(tint)
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(HSColor.textTertiary)
        }
        .padding(HSSpacing.md)
        .background(RoundedRectangle(cornerRadius: HSRadius.chip, style: .continuous).fill(HSColor.surfaceElevated))
    }
}

#Preview {
    YouView().environmentObject(ServiceContainer()).environmentObject(AppRouter())
}
