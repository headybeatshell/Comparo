import CoreLocation
import SwiftData

/// Enregistrement « Pin express », exécuté dans l'app (voir `QuickSaveIntent`).
@MainActor
enum QuickSave {
    static func run() async throws {
        guard UserDefaults.standard.bool(forKey: QuickSaveSettings.enabledKey) else {
            throw QuickSaveError.disabled
        }
        switch CLLocationManager().authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            break
        default:
            throw QuickSaveError.locationNotAuthorized
        }

        // Une action lancée par l'utilisateur (widget, contrôle) compte comme « app en cours d'utilisation ».
        let session = CLServiceSession(authorization: .whenInUse)
        defer { session.invalidate() }

        guard let location = await bestLocation() else {
            throw QuickSaveError.noLocation
        }
        let address = await LocationService.address(for: location)

        let context = ModelContext(PinStore.container)
        context.insert(Pin(coordinate: location.coordinate, address: address))
        try context.save()
        BadgeEvent.usedWidget.record()
    }

    /// Première position précise (≤ 30 m), ou la meilleure obtenue en 10 secondes.
    private static func bestLocation() async -> CLLocation? {
        await withTaskGroup(of: CLLocation?.self) { group in
            group.addTask { await preciseLocation() }
            group.addTask {
                try? await Task.sleep(for: .seconds(10))
                return recentCachedLocation()
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first ?? recentCachedLocation()
        }
    }

    nonisolated private static func preciseLocation() async -> CLLocation? {
        var best: CLLocation?
        do {
            for try await update in CLLocationUpdate.liveUpdates() {
                guard let location = update.location else { continue }
                if best == nil || location.horizontalAccuracy < best!.horizontalAccuracy {
                    best = location
                }
                if location.horizontalAccuracy <= 30 || Task.isCancelled { break }
            }
        } catch {
            return best
        }
        return best
    }

    /// Dernière position connue du système, si elle date de moins de 2 minutes.
    nonisolated private static func recentCachedLocation() -> CLLocation? {
        guard let location = CLLocationManager().location,
              location.timestamp.timeIntervalSinceNow > -120 else { return nil }
        return location
    }
}
