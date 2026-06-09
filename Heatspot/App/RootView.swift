import SwiftUI

/// Decides between first-run onboarding and the main tab UI, restores the session, and
/// handles invite deep links (heatspot://add?handle=<username>).
struct RootView: View {
    @EnvironmentObject private var services: ServiceContainer
    @EnvironmentObject private var router: AppRouter
    @AppStorage("hasOnboarded") private var hasOnboarded = false
    @State private var inviteMessage: String?
    @State private var pendingInviteHandle: String?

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
            if hasOnboarded && !services.auth.isSignedIn {
                try? await services.auth.signInAnonymously()
            }
            await processPendingInvite()   // a link that opened before we were signed in
        }
        .onOpenURL { url in handleInvite(url) }
        .alert("Heatspot", isPresented: Binding(
            get: { inviteMessage != nil }, set: { if !$0 { inviteMessage = nil } })) {
            Button("OK") { inviteMessage = nil }
        } message: { Text(inviteMessage ?? "") }
    }

    /// Parse heatspot://add?handle=<username> and send a friend request to that user.
    private func handleInvite(_ url: URL) {
        guard url.scheme == "heatspot", url.host == "add",
              let handle = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "handle" })?.value,
              !handle.isEmpty else { return }
        pendingInviteHandle = handle.lowercased()
        Task { await processPendingInvite() }
    }

    private func processPendingInvite() async {
        guard let handle = pendingInviteHandle else { return }
        guard services.auth.isSignedIn else { return }   // wait until onboarding finishes
        pendingInviteHandle = nil
        if handle == services.auth.currentProfile?.handle {
            inviteMessage = "That's your own invite link 🙂"
            return
        }
        do {
            try await services.friends.sendRequest(toHandle: handle)
            router.selectedTab = .you
            inviteMessage = "Friend request sent to @\(handle)!"
        } catch {
            inviteMessage = "Couldn't find @\(handle). Ask them for their exact username."
        }
    }
}
