import CoreLocation
import SwiftData
import WidgetKit

/// Surveille les pins des Pinlists avec cloche et prévient quand on passe à moins de 150 m.
///
/// iOS limite une app à 20 zones surveillées (même avec `CLMonitor`, iOS 17+) : on garde les
/// 19 pins couverts les plus proches, plus une zone de 1 km autour de l'utilisateur.
/// En sortir relance le calcul. Tout se calcule sur l'iPhone.
@MainActor
final class ProximityReminders {
    static let shared = ProximityReminders()

    /// Lettres et chiffres seulement : iOS refuse les noms avec un point (« Monitor name is not valid »).
    private static let monitorName = "PinpinReminders"
    private static let anchorID = "anchor"
    private static let pinPrefix = "pin:"
    /// La surveillance a déjà servi : il faut la reprendre à chaque lancement (zones encore enregistrées).
    private static let startedKey = "reminders.monitorStarted"

    private var monitor: CLMonitor?
    private var listening: Task<Void, Never>?
    private var refreshing = false
    private var refreshAgain = false

    private init() {}

    static var hasAlwaysAccess: Bool {
        CLLocationManager().authorizationStatus == .authorizedAlways
    }

    /// À appeler au lancement de l'app (y compris quand iOS la relance en arrière-plan pour une zone).
    /// Ne fait rien tant qu'aucune cloche n'est active, ou sans l'accès « Toujours ».
    func start() {
        guard listening == nil,
              !ReminderStore.enabledPinlists.isEmpty || UserDefaults.standard.bool(forKey: Self.startedKey),
              Self.hasAlwaysAccess else { return }
        UserDefaults.standard.set(true, forKey: Self.startedKey)
        listening = Task { [weak self] in
            let monitor = await CLMonitor(Self.monitorName)
            self?.monitor = monitor
            await self?.refresh()
            do {
                for try await event in await monitor.events {
                    await self?.handle(event)
                }
            } catch {}
        }
    }

    /// Recalcule les zones : les 19 pins couverts les plus proches, et la zone autour de l'utilisateur.
    func refresh() async {
        guard let monitor else {
            // Première cloche activée : la surveillance démarre (et fera le calcul).
            start()
            return
        }
        if refreshing { refreshAgain = true; return }
        refreshing = true

        let enabled = ReminderStore.enabledPinlists
        let pins = coveredPins(in: enabled)
        var here: CLLocation?
        if !pins.isEmpty, Self.hasAlwaysAccess {
            here = await currentLocation()
        }

        // Les pins couverts, du plus proche au plus lointain (ou dans l'ordre de la base sans position).
        let sorted: [Pin]
        if let here {
            sorted = pins.sorted { here.distance(from: location(of: $0)) < here.distance(from: location(of: $1)) }
        } else {
            sorted = pins
        }
        let chosen = Self.hasAlwaysAccess ? Array(sorted.prefix(ReminderRules.monitoredPins)) : []

        // Zones voulues → on retire les autres, on ajoute les nouvelles.
        var wanted: [String: (center: CLLocationCoordinate2D, radius: CLLocationDistance, inside: Bool)] = [:]
        for pin in chosen {
            let inside = here.map { $0.distance(from: location(of: pin)) <= ReminderRules.radius } ?? false
            wanted[Self.pinPrefix + pin.id.uuidString] = (pin.coordinate, ReminderRules.radius, inside)
        }
        if let here, !chosen.isEmpty {
            wanted[Self.anchorID] = (here.coordinate, ReminderRules.recalcRadius, true)
        }
        let existing = Set(await monitor.identifiers)
        for identifier in existing where wanted[identifier] == nil || identifier == Self.anchorID {
            await monitor.remove(identifier)
        }
        for (identifier, zone) in wanted where !existing.contains(identifier) || identifier == Self.anchorID {
            // Déjà dans la zone : pas de rappel pour l'endroit où l'on se trouve déjà.
            await monitor.add(CLMonitor.CircularGeographicCondition(center: zone.center, radius: zone.radius),
                              identifier: identifier,
                              assuming: zone.inside ? .satisfied : .unsatisfied)
        }

        saveSnapshot(sorted: sorted, here: here, hasReminders: !enabled.isEmpty)

        refreshing = false
        if refreshAgain {
            refreshAgain = false
            await refresh()
        }
    }

    // MARK: Évènements

    private func handle(_ event: CLMonitor.Event) async {
        if event.identifier == Self.anchorID {
            // Sorti de la zone autour de soi : nouveau calcul des pins les plus proches.
            if event.state == .unsatisfied { await refresh() }
            return
        }
        guard event.state == .satisfied,
              event.identifier.hasPrefix(Self.pinPrefix),
              let pinID = UUID(uuidString: String(event.identifier.dropFirst(Self.pinPrefix.count))) else { return }

        let context = ModelContext(PinStore.container)
        guard let pin = try? context.fetch(FetchDescriptor<Pin>(predicate: #Predicate { $0.id == pinID })).first,
              let category = pin.category, ReminderStore.isEnabled(category.id) else {
            await refresh()
            return
        }
        guard ReminderStore.canNotify(pinID) else { return }
        ReminderStore.recordNotification(pinID)
        await ReminderNotifications.post(for: pin, in: category)
    }

    // MARK: Données

    private func coveredPins(in enabled: Set<UUID>) -> [Pin] {
        guard !enabled.isEmpty else { return [] }
        let context = ModelContext(PinStore.container)
        let all = (try? context.fetch(FetchDescriptor<Pin>())) ?? []
        return all.filter { pin in pin.hasLocation && pin.category.map { enabled.contains($0.id) } ?? false }
    }

    private func location(of pin: Pin) -> CLLocation {
        CLLocation(latitude: pin.latitude, longitude: pin.longitude)
    }

    /// Position actuelle (au plus 8 secondes d'attente), sinon la dernière connue.
    private func currentLocation() async -> CLLocation? {
        let session = CLServiceSession(authorization: .always)
        defer { session.invalidate() }
        let fresh = await withTaskGroup(of: CLLocation?.self) { group in
            group.addTask {
                do {
                    for try await update in CLLocationUpdate.liveUpdates() {
                        if let location = update.location, location.horizontalAccuracy <= 100 { return location }
                    }
                } catch {}
                return nil
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(8))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        return fresh ?? CLLocationManager().location
    }

    /// Le widget « À 60 mètres » lit les pins couverts les plus proches.
    private func saveSnapshot(sorted: [Pin], here: CLLocation?, hasReminders: Bool) {
        let places = sorted.prefix(ReminderRules.monitoredPins).map {
            NearbySnapshot.Place(id: $0.id, name: $0.displayTitle,
                                 latitude: $0.latitude, longitude: $0.longitude, colorHex: $0.colorHex)
        }
        NearbySnapshot(places: Array(places),
                       latitude: here?.coordinate.latitude, longitude: here?.coordinate.longitude,
                       date: .now, hasReminders: hasReminders).save()
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKinds.nearby)
    }
}
