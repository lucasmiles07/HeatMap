import SwiftUI

/// App-wide navigation state so any screen can switch tabs (e.g. a "Create" button on
/// the Map jumps to the Create tab). Injected via the environment.
@MainActor
final class AppRouter: ObservableObject {
    enum Tab: Hashable { case map, now, planned, create, you }
    @Published var selectedTab: Tab = .map

    /// Set by Create's "View it" → the Map focuses/zooms to this place and selects it.
    @Published var focusPlaceId: UUID?
}
