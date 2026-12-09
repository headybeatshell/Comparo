import CoreLocation
import UIKit
import UserNotifications

/// Accès nécessaires aux rappels : la position « Toujours » et les notifications.
@MainActor
final class ReminderPermission: NSObject, CLLocationManagerDelegate {
    enum State {
        /// Tout est accordé : la cloche peut s'allumer.
        case ready
        /// Il reste à demander (après la phrase d'explication).
        case needsAsking
        /// Refusé ou déjà demandé : seuls les Réglages peuvent l'accorder.
        case blocked
    }

    private let manager = CLLocationManager()
    private var waiter: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        manager.delegate = self
    }

    func state() async -> State {
        let notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        let location = manager.authorizationStatus
        let askedAlways = UserDefaults.standard.bool(forKey: ReminderStore.askedAlwaysKey)

        let notificationsOK = notifications == .authorized || notifications == .provisional
        if location == .authorizedAlways && notificationsOK { return .ready }
        if notifications == .denied || location == .denied || location == .restricted { return .blocked }
        if location == .authorizedWhenInUse && askedAlways { return .blocked }
        return .needsAsking
    }

    /// Demande les notifications puis la position « Toujours ». Rend l'état obtenu.
    func request() async -> State {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])

        if manager.authorizationStatus == .notDetermined {
            // Premier passage : iOS propose « Pendant l'utilisation »…
            await ask { manager.requestAlwaysAuthorization() }
        }
        if manager.authorizationStatus == .authorizedWhenInUse,
           !UserDefaults.standard.bool(forKey: ReminderStore.askedAlwaysKey) {
            // … puis, une seule fois, « Toujours ».
            UserDefaults.standard.set(true, forKey: ReminderStore.askedAlwaysKey)
            await ask { manager.requestAlwaysAuthorization() }
        }
        return await state()
    }

    /// Lance la demande et attend la réponse. Si iOS n'affiche rien, on n'attend pas.
    private func ask(_ action: () -> Void) async {
        let before = manager.authorizationStatus
        let resigned = NotificationCenter.default.notifications(named: UIApplication.willResignActiveNotification)
        action()
        // La fenêtre d'iOS fait passer l'app en arrière-plan ; sans elle, on repart tout de suite.
        let shown = await withTaskGroup(of: Bool.self) { group in
            group.addTask { for await _ in resigned { return true }; return false }
            group.addTask { try? await Task.sleep(for: .seconds(1)); return false }
            let first = await group.next() ?? false
            group.cancelAll()
            return first
        }
        guard shown, manager.authorizationStatus == before else { return }
        // Réponse de l'utilisateur : changement d'autorisation, ou retour dans l'app sans changement
        // (« Garder pendant l'utilisation »).
        let becameActive = NotificationCenter.default.notifications(named: UIApplication.didBecomeActiveNotification)
        let watcher = Task { @MainActor in
            for await _ in becameActive {
                try? await Task.sleep(for: .milliseconds(400))
                self.resumeWaiter()
                return
            }
        }
        await withCheckedContinuation { continuation in
            waiter = continuation
        }
        watcher.cancel()
    }

    private func resumeWaiter() {
        waiter?.resume()
        waiter = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.resumeWaiter() }
    }
}
