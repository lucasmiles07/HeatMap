import SwiftUI

/// Onboarding (Section 6) — understandable in <10s: a value screen, one-tap sign-in,
/// optional profile, then the notification permission ask. Default sign-in is anonymous
/// (no account); Sign in with Apple turns on once enrolled in the Apple Developer Program.
struct OnboardingView: View {
    @EnvironmentObject private var services: ServiceContainer
    var onComplete: () -> Void

    private enum Step { case intro, profile, notifications }
    @State private var step: Step = .intro
    @State private var working = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .intro: intro
                case .profile: ProfileSetupView { step = .notifications }
                case .notifications: NotificationPermissionStep { onComplete() }
                }
            }
        }
        .alert("Couldn't sign in", isPresented: .constant(errorMessage != nil)) {
            Button("OK") { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private var intro: some View {
        VStack(spacing: HSSpacing.xl) {
            Spacer()
            VStack(spacing: HSSpacing.sm) {
                Text("🔥").font(.system(size: 60))
                Text("Heatspot").font(HSFont.largeTitle())
                Text("See where everyone is — and jump in.")
                    .font(HSFont.body()).foregroundStyle(HSColor.textSecondary)
                    .multilineTextAlignment(.center)
            }
            VStack(alignment: .leading, spacing: HSSpacing.lg) {
                point("📍", "Where people are", "Glowing spots = where it's busy right now.")
                point("⚡️", "What's happening", "Tap a spot to see live and planned activity.")
                point("🙌", "Jump in", "Hit Join, or Create your own in seconds.")
            }
            .padding(HSSpacing.lg)
            .background(RoundedRectangle(cornerRadius: HSRadius.card).fill(HSColor.surfaceElevated))
            Spacer()

            VStack(spacing: HSSpacing.sm) {
                Button(action: { start(toProfile: true) }) {
                    Group {
                        if working { ProgressView().tint(.white) }
                        else { Text("Get started").font(HSFont.headline()) }
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, HSSpacing.md)
                    .background(Capsule().fill(HSColor.liveHeat))
                }
                .disabled(working)

                Button("Skip setup") { start(toProfile: false) }
                    .font(HSFont.callout()).foregroundStyle(HSColor.textSecondary)
                    .disabled(working)
            }
        }
        .padding(HSSpacing.xl)
    }

    private func start(toProfile: Bool) {
        working = true
        Task {
            do {
                try await services.auth.signInAnonymously()
                step = toProfile ? .profile : .notifications
            } catch {
                errorMessage = error.localizedDescription
            }
            working = false
        }
    }

    private func point(_ emoji: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: HSSpacing.md) {
            Text(emoji).font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(HSFont.headline())
                Text(detail).font(HSFont.caption()).foregroundStyle(HSColor.textSecondary)
            }
            Spacer(minLength: 0)
        }
    }
}

/// Notification permission ask (Section: notifications) — shown during onboarding.
struct NotificationPermissionStep: View {
    @EnvironmentObject private var services: ServiceContainer
    var onDone: () -> Void

    var body: some View {
        VStack(spacing: HSSpacing.xl) {
            Spacer()
            Image(systemName: "bell.badge.fill")
                .font(.system(size: 56)).foregroundStyle(HSColor.liveHeat)
            VStack(spacing: HSSpacing.sm) {
                Text("Stay in the loop").font(HSFont.largeTitle()).multilineTextAlignment(.center)
                Text("Get a heads-up before events start, when friends pull up, and when a spot near you heats up.")
                    .font(HSFont.body()).foregroundStyle(HSColor.textSecondary)
                    .multilineTextAlignment(.center)
            }
            Spacer()
            VStack(spacing: HSSpacing.sm) {
                Button(action: { Task { await services.notifications.requestAuthorization(); onDone() } }) {
                    Text("Enable notifications").font(HSFont.headline())
                        .foregroundStyle(.white).frame(maxWidth: .infinity)
                        .padding(.vertical, HSSpacing.md)
                        .background(Capsule().fill(HSColor.liveHeat))
                }
                Button("Not now") { onDone() }
                    .font(HSFont.callout()).foregroundStyle(HSColor.textSecondary)
            }
        }
        .padding(HSSpacing.xl)
    }
}

#Preview {
    OnboardingView(onComplete: {}).environmentObject(ServiceContainer())
}
