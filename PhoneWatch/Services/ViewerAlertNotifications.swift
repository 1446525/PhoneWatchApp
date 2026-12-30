import Foundation
import UserNotifications

@MainActor
final class ViewerAlertNotifications: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ViewerAlertNotifications()

    private let center = UNUserNotificationCenter.current()

    private override init() {
        super.init()
        center.delegate = self
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await withCheckedContinuation { continuation in
            center.getNotificationSettings { settings in
                continuation.resume(returning: settings.authorizationStatus)
            }
        }
    }

    func requestAuthorization() async -> UNAuthorizationStatus {
        if await authorizationStatus() == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
        return await authorizationStatus()
    }

    func notifyLowBattery(_ alert: DeviceAlert, deviceName: String) async -> Bool {
        guard canDeliver(await authorizationStatus()) else { return false }
        let content = UNMutableNotificationContent()
        content.title = "\(deviceName) battery is low"
        content.body = "Battery reached \(alert.value ?? 0)%, below your \(alert.threshold ?? 20)% alert level."
        content.sound = .default
        do {
            try await center.add(UNNotificationRequest(
                identifier: "phonewatch.alert.\(alert.id)",
                content: content,
                trigger: nil
            ))
            return true
        } catch {
            return false
        }
    }

    func scheduleStaleSync(code: String, deviceName: String, lastSeen: Date?, thresholdMinutes: Int) async {
        let identifier = "phonewatch.stale.\(code)"
        let markerKey = "phonewatch.stale.marker.\(code)"
        guard let lastSeen else {
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
            UserDefaults.standard.removeObject(forKey: markerKey)
            return
        }

        guard canDeliver(await authorizationStatus()) else { return }
        let marker = "\(lastSeen.timeIntervalSince1970)|\(thresholdMinutes)"
        guard UserDefaults.standard.string(forKey: markerKey) != marker else { return }

        let content = UNMutableNotificationContent()
        content.title = "\(deviceName) hasn't synced"
        content.body = "No sync for \(thresholdMinutes) minutes. Open PhoneWatch to check the connection."
        content.sound = .default
        let dueAt = lastSeen.addingTimeInterval(TimeInterval(thresholdMinutes * 60))
        let delay = max(1, dueAt.timeIntervalSinceNow)
        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        )
        do {
            try await center.add(request)
            UserDefaults.standard.set(marker, forKey: markerKey)
        } catch {
            // Keep the marker unset so a later refresh can retry scheduling.
        }
    }

    func clearStaleSync(code: String) {
        center.removePendingNotificationRequests(withIdentifiers: ["phonewatch.stale.\(code)"])
        UserDefaults.standard.removeObject(forKey: "phonewatch.stale.marker.\(code)")
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    private func canDeliver(_ status: UNAuthorizationStatus) -> Bool {
        status == .authorized || status == .provisional || status == .ephemeral
    }
}
