import Foundation
import UserNotifications

/// User-facing notification toggles. The event-reminder one is fully functional now via
/// local notifications; the other three are remote push, scaffolded for when the Apple
/// Developer account + APNs are set up.
struct NotificationPrefs: Codable, Equatable {
    var eventReminders = true        // local — before an event you're interested in starts
    var friendJoins = true           // remote (later)
    var nearbyActive = true          // remote (later)
    var someoneJoinedMyEvent = true  // remote (later)

    /// How long before an event to fire the local reminder.
    var reminderLeadMinutes = 30
}

/// Local notifications + permission state (Section: notifications). Remote push (APNs +
/// device-token registration) is added once the Apple Developer account is in place.
@MainActor
final class NotificationService: ObservableObject {
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published var prefs: NotificationPrefs {
        didSet { persistPrefs() }
    }

    private let center = UNUserNotificationCenter.current()
    private let prefsKey = "notification.prefs.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: prefsKey),
           let p = try? JSONDecoder().decode(NotificationPrefs.self, from: data) {
            prefs = p
        } else {
            prefs = NotificationPrefs()
        }
        Task { await refreshStatus() }
    }

    func refreshStatus() async {
        authorizationStatus = await center.notificationSettings().authorizationStatus
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        await refreshStatus()
        return granted
    }

    var isAuthorized: Bool {
        authorizationStatus == .authorized || authorizationStatus == .provisional
    }

    // MARK: - Local event reminders (functional now)

    /// Schedule a local reminder before an event starts. Called when you tap Interested.
    func scheduleEventReminder(eventId: UUID, title: String, placeName: String, startsAt: Date) {
        guard prefs.eventReminders, isAuthorized else { return }
        let fireDate = startsAt.addingTimeInterval(-Double(prefs.reminderLeadMinutes) * 60)
        guard fireDate > Date() else { return }

        let content = UNMutableNotificationContent()
        content.title = "\(title) starts soon"
        content.body = "At \(placeName) in \(prefs.reminderLeadMinutes) min. Heading over?"
        content.sound = .default

        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let request = UNNotificationRequest(identifier: reminderId(eventId), content: content, trigger: trigger)
        center.add(request)
    }

    func cancelEventReminder(eventId: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: [reminderId(eventId)])
    }

    private func reminderId(_ id: UUID) -> String { "event-reminder-\(id.uuidString)" }

    private func persistPrefs() {
        if let data = try? JSONEncoder().encode(prefs) {
            UserDefaults.standard.set(data, forKey: prefsKey)
        }
    }
}
