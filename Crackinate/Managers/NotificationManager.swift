import Foundation
import UserNotifications

/// Central notification manager for all user-facing alerts.
final class NotificationManager {
    static let shared = NotificationManager()
    private init() {}

    /// UNUserNotificationCenter crashes outside a proper .app bundle (e.g. `make run`).
    private var isAvailable: Bool { Bundle.main.bundleURL.pathExtension == "app" }

    func requestPermission() {
        guard isAvailable else {
            print("[Crackinate] Skipping notification permission — not running in .app bundle")
            return
        }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error = error {
                print("[Crackinate] Notification permission error: \(error.localizedDescription)")
            }
        }
    }

    func send(title: String, body: String) {
        guard isAvailable else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
