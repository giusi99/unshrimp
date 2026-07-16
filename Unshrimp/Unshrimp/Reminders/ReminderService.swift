import AppKit
import Foundation
import UserNotifications

enum ReminderAuthorizationState: String, Equatable, Sendable {
    case notDetermined
    case denied
    case authorized
    case unavailable
}

protocol ReminderServing: AnyObject {
    var authorizationState: ReminderAuthorizationState { get }
    var onAuthorizationChange: ((ReminderAuthorizationState) -> Void)? { get set }

    func refreshAuthorization()
    func requestAuthorizationIfNeeded()
    func sendPostureReminder()
}

protocol AlertSoundPlaying: AnyObject {
    func playAlertSound()
}

final class BundledAlertSoundPlayer: AlertSoundPlaying {
    private let sound: NSSound?

    init(bundle: Bundle = .main) {
        sound = bundle.url(
            forResource: "warning-notification-sound",
            withExtension: "mp3"
        ).flatMap { NSSound(contentsOf: $0, byReference: false) }
    }

    func playAlertSound() {
        sound?.stop()
        sound?.play()
    }
}

final class LocalNotificationReminderService: ReminderServing {
    private(set) var authorizationState: ReminderAuthorizationState = .notDetermined
    var onAuthorizationChange: ((ReminderAuthorizationState) -> Void)?

    private let center: UNUserNotificationCenter
    private var requestedThisLaunch = false

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
        refreshAuthorization()
    }

    func refreshAuthorization() {
        center.getNotificationSettings { [weak self] settings in
            self?.apply(settings.authorizationStatus)
        }
    }

    func requestAuthorizationIfNeeded() {
        guard authorizationState == .notDetermined, !requestedThisLaunch else { return }
        requestedThisLaunch = true
        center.requestAuthorization(options: [.alert, .sound]) { [weak self] _, _ in
            self?.refreshAuthorization()
        }
    }

    func sendPostureReminder() {
        guard authorizationState == .authorized else { return }

        let content = UNMutableNotificationContent()
        content.title = "\(Brand.displayName) posture check"
        content.body = "Your head has been tilted for a while. Find a comfortable upright position."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "posture-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        center.add(request)
    }

    private func apply(_ status: UNAuthorizationStatus) {
        let mapped: ReminderAuthorizationState
        switch status {
        case .notDetermined:
            mapped = .notDetermined
        case .denied:
            mapped = .denied
        case .authorized, .provisional, .ephemeral:
            mapped = .authorized
        @unknown default:
            mapped = .unavailable
        }
        authorizationState = mapped
        onAuthorizationChange?(mapped)
    }
}
