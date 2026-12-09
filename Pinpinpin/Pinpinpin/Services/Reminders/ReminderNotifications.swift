import SwiftUI
import UIKit
import UserNotifications

/// Notification « Chez Lucette est à 150 m », avec « Y aller » et « Pas aujourd'hui ».
@MainActor
enum ReminderNotifications {
    static let categoryID = "PIN_REMINDER"
    static let goActionID = "GO"
    static let notTodayActionID = "NOT_TODAY"
    static let pinIDKey = "pinID"

    static func registerCategory() {
        let go = UNNotificationAction(identifier: goActionID, title: "Y aller", options: [.foreground])
        let notToday = UNNotificationAction(identifier: notTodayActionID, title: "Pas aujourd'hui", options: [])
        let category = UNNotificationCategory(identifier: categoryID, actions: [go, notToday],
                                              intentIdentifiers: [], options: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    static func post(for pin: Pin, in category: PinCategory) async {
        let content = UNMutableNotificationContent()
        content.title = "\(pin.displayTitle) est à \(Int(ReminderRules.radius)) m"
        let note = pin.note.trimmingCharacters(in: .whitespacesAndNewlines)
        content.body = note.isEmpty ? "Dans ta Pinlist \(category.name)." : "Dans ta Pinlist \(category.name). \(note)"
        content.categoryIdentifier = categoryID
        content.threadIdentifier = "reminders"
        content.sound = .default
        content.userInfo = [pinIDKey: pin.id.uuidString]
        if let attachment = thumbnail(for: pin) {
            content.attachments = [attachment]
        }
        let request = UNNotificationRequest(identifier: "reminder-\(pin.id.uuidString)", content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }

    /// La vignette : l'image du pin (photo, illustration, oiseau ou plan), en fichier pour la notification.
    private static func thumbnail(for pin: Pin) -> UNNotificationAttachment? {
        let image: UIImage?
        if pin.image == .photo, let data = pin.thumbnailData {
            image = UIImage(data: data)
        } else {
            let renderer = ImageRenderer(content:
                ImageArt(image: pin.image, seed: pin.id.stableSeed, small: true)
                    .frame(width: 180, height: 180)
                    .clipped())
            renderer.scale = 2
            image = renderer.uiImage
        }
        guard let data = image?.jpegData(compressionQuality: 0.8) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rappel-\(UUID().uuidString).jpg")
        do {
            try data.write(to: url)
            return try UNNotificationAttachment(identifier: "image", url: url)
        } catch {
            return nil
        }
    }
}

// MARK: - Ouvrir l'app au bon endroit

/// Ce que l'app doit montrer après un toucher sur une notification ou le widget.
@MainActor
final class PinRouter: ObservableObject {
    static let shared = PinRouter()

    /// Ouvrir la fiche de ce pin.
    @Published var openPin: UUID?
    /// Ouvrir la carte centrée sur ce pin (« Y aller »).
    @Published var showOnMap: UUID?

    private init() {}
}

// MARK: - Délégué de l'app

/// Démarre la surveillance des zones au lancement (iOS relance l'app en arrière-plan pour une zone)
/// et reçoit les réponses aux notifications.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        MainActor.assumeIsolated {
            ReminderNotifications.registerCategory()
            ProximityReminders.shared.start()
        }
        return true
    }

    /// App ouverte : la notification s'affiche quand même.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let raw = response.notification.request.content.userInfo[ReminderNotifications.pinIDKey] as? String
        let action = response.actionIdentifier
        Task { @MainActor in
            if let raw, let pinID = UUID(uuidString: raw) {
                switch action {
                case ReminderNotifications.notTodayActionID:
                    ReminderStore.snoozeUntilTomorrow(pinID)
                case ReminderNotifications.goActionID:
                    PinRouter.shared.showOnMap = pinID
                case UNNotificationDefaultActionIdentifier:
                    PinRouter.shared.openPin = pinID
                default:
                    break
                }
            }
            completionHandler()
        }
    }
}
