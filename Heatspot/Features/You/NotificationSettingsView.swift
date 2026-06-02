import SwiftUI

/// Notification settings with per-type toggles (Section: notifications). The event
/// reminder is local and works now; the three remote types light up once push (APNs +
/// server triggers) is enabled — they're shown so the preference is captured.
struct NotificationSettingsView: View {
    @ObservedObject var notifications: NotificationService
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        List {
            if !notifications.isAuthorized {
                Section {
                    Button {
                        Task { await notifications.requestAuthorization() }
                    } label: {
                        Label("Turn on notifications", systemImage: "bell.badge.fill")
                            .foregroundStyle(HSColor.liveHeat)
                    }
                } footer: {
                    Text("If you previously declined, enable Heatspot in iOS Settings → Notifications.")
                }
            }

            Section("Now") {
                Toggle("Before an event I'm interested in starts",
                       isOn: $notifications.prefs.eventReminders)
                Picker("Remind me", selection: $notifications.prefs.reminderLeadMinutes) {
                    Text("15 min before").tag(15)
                    Text("30 min before").tag(30)
                    Text("1 hour before").tag(60)
                }
            }

            Section {
                Toggle("When a friend joins a hotspot", isOn: $notifications.prefs.friendJoins)
                Toggle("When a place near me gets active", isOn: $notifications.prefs.nearbyActive)
                Toggle("When someone joins my planned event", isOn: $notifications.prefs.someoneJoinedMyEvent)
            } header: {
                Text("Push")
            } footer: {
                Text("These send push notifications — they switch on once Heatspot's push service is live.")
            }
        }
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await notifications.refreshStatus() } }
        }
    }
}
