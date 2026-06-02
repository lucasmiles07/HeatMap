import SwiftUI
import UIKit

/// The 5-tab shell (Section 5). Minimal line icons + labels; selected tab is emphasized
/// in the brand coral, unselected tabs are dimmed. Translucent blurred bar with a
/// hairline top. Map is the default tab.
struct RootTabView: View {
    @EnvironmentObject private var router: AppRouter

    init() { Self.configureTabBarAppearance() }

    var body: some View {
        TabView(selection: $router.selectedTab) {
            MapView()
                .tag(AppRouter.Tab.map)
                .tabItem { Label("Map", systemImage: router.selectedTab == .map ? "map.fill" : "map") }

            NowView()
                .tag(AppRouter.Tab.now)
                .tabItem { Label("Now", systemImage: "bolt.fill") }

            PlannedView()
                .tag(AppRouter.Tab.planned)
                .tabItem { Label("Planned", systemImage: router.selectedTab == .planned ? "calendar.circle.fill" : "calendar") }

            CreateView()
                .tag(AppRouter.Tab.create)
                .tabItem { Label("Create", systemImage: "plus.circle.fill") }

            YouView()
                .tag(AppRouter.Tab.you)
                .tabItem { Label("You", systemImage: router.selectedTab == .you ? "person.crop.circle.fill" : "person.crop.circle") }
        }
        .tint(Color(HSTabBar.selected))
    }

    private static func configureTabBarAppearance() {
        let appearance = UITabBarAppearance()
        appearance.configureWithDefaultBackground()  // system blur material
        // Subtle hairline on top of the bar.
        appearance.shadowColor = UIColor.label.withAlphaComponent(0.12)

        let item = UITabBarItemAppearance()
        let selectedFont = UIFont.systemFont(ofSize: 10, weight: .semibold)
        let normalFont = UIFont.systemFont(ofSize: 10, weight: .medium)

        item.selected.iconColor = HSTabBar.selected
        item.selected.titleTextAttributes = [.foregroundColor: HSTabBar.selected, .font: selectedFont]
        item.normal.iconColor = HSTabBar.normal
        item.normal.titleTextAttributes = [.foregroundColor: HSTabBar.normal, .font: normalFont]

        appearance.stackedLayoutAppearance = item
        appearance.inlineLayoutAppearance = item
        appearance.compactInlineLayoutAppearance = item

        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }
}

private enum HSTabBar {
    static let selected = UIColor(red: 1.00, green: 0.30, blue: 0.33, alpha: 1) // light red
    static let normal = UIColor.tertiaryLabel
}

#Preview {
    RootTabView()
        .environmentObject(ServiceContainer())
        .environmentObject(AppRouter())
}
