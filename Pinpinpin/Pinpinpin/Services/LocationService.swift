import CoreLocation
import Foundation

/// Récupère une position précise le plus vite possible, puis s'arrête
/// (pas de suivi continu : économie de batterie).
@MainActor
final class LocationService: NSObject, ObservableObject {
    enum Status: Equatable {
        case idle, locating, located, denied, failed
    }

    @Published private(set) var status: Status = .idle
    @Published private(set) var location: CLLocation?
    @Published private(set) var address: String?

    private let manager = CLLocationManager()
    private var timeoutTask: Task<Void, Never>?
    private var isUpdating = false

    /// Précision suffisante pour arrêter le GPS (en mètres).
    private let targetAccuracy: CLLocationAccuracy = 20
    private let timeout: Duration = .seconds(10)

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func start() {
        address = nil
        switch manager.authorizationStatus {
        case .notDetermined:
            status = .locating
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            status = .denied
        default:
            beginUpdates()
        }
    }

    func stop() {
        timeoutTask?.cancel()
        timeoutTask = nil
        if isUpdating {
            manager.stopUpdatingLocation()
            isUpdating = false
        }
    }

    private func beginUpdates() {
        guard !isUpdating else { return }
        status = .locating
        // Position récente déjà connue : on l'affiche tout de suite.
        if let cached = manager.location, cached.timestamp.timeIntervalSinceNow > -60 {
            location = cached
        }
        isUpdating = true
        manager.startUpdatingLocation()
        timeoutTask = Task { [weak self, timeout] in
            try? await Task.sleep(for: timeout)
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    private func handle(_ newLocation: CLLocation) {
        guard newLocation.horizontalAccuracy >= 0 else { return }
        if let current = location,
           current.timestamp.timeIntervalSinceNow > -60,
           current.horizontalAccuracy < newLocation.horizontalAccuracy {
            return // on garde la meilleure
        }
        location = newLocation
        if newLocation.horizontalAccuracy <= targetAccuracy {
            finish()
        }
    }

    private func finish() {
        stop()
        guard let location else {
            status = .failed
            return
        }
        status = .located
        Task {
            let found = await Self.address(for: location)
            if self.location == location { self.address = found }
        }
    }

    /// Adresse lisible (« 12 Rue de la Paix, Paris »).
    static func address(for location: CLLocation) async -> String? {
        guard let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first else {
            return nil
        }
        var parts: [String] = []
        if let name = placemark.name { parts.append(name) }
        if let city = placemark.locality, !parts.contains(city) { parts.append(city) }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

extension LocationService: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                if self.status == .locating { self.beginUpdates() }
            case .denied, .restricted:
                self.status = .denied
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        Task { @MainActor in self.handle(last) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if (error as? CLError)?.code == .locationUnknown { return } // temporaire, on continue
        Task { @MainActor in
            self.stop()
            if self.location == nil { self.status = .failed }
        }
    }
}
