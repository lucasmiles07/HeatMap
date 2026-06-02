import SwiftUI

/// Decides between first-run onboarding and the main tab UI, and restores the session.
struct RootView: View {
    @EnvironmentObject private var services: ServiceContainer
    @AppStorage("hasOnboarded") private var hasOnboarded = false

    var body: some View {
        Group {
            if hasOnboarded {
                RootTabView()
            } else {
                OnboardingView { withAnimation { hasOnboarded = true } }
            }
        }
        .task {
            await services.auth.restoreSession()
            // Returning user whose session was lost: re-establish a (still anonymous)
            // session silently so the app keeps working.
            if hasOnboarded && !services.auth.isSignedIn {
                try? await services.auth.signInAnonymously()
            }
        }
    }
}
