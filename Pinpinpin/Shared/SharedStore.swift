import Foundation

/// Données partagées entre l'app et le widget (App Group).
/// L'identifiant du groupe est écrit dans l'Info.plist (clé `PinpinAppGroup`) à partir de l'identifiant de l'app.
enum SharedStore {
    static let groupID: String? = Bundle.main.object(forInfoDictionaryKey: "PinpinAppGroup") as? String

    /// Réglages partagés ; sans App Group (signature incomplète), les réglages de l'app seule.
    static let defaults: UserDefaults = groupID.flatMap(UserDefaults.init(suiteName:)) ?? .standard
}

/// Les pins à rappel les plus proches, écrits par l'app pour le widget « À 60 mètres ».
struct NearbySnapshot: Codable {
    struct Place: Codable, Hashable {
        let id: UUID
        let name: String
        let latitude: Double
        let longitude: Double
        let colorHex: String
    }

    /// Pins des Pinlists avec rappel, du plus proche au plus lointain (au moment du calcul).
    var places: [Place]
    /// Position connue de l'app au moment du calcul.
    var latitude: Double?
    var longitude: Double?
    var date: Date
    /// Au moins une Pinlist a sa cloche active.
    var hasReminders: Bool

    static let key = "nearby.snapshot"

    static func load() -> NearbySnapshot? {
        guard let data = SharedStore.defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(NearbySnapshot.self, from: data)
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        SharedStore.defaults.set(data, forKey: Self.key)
    }
}

/// Liens profonds liés aux pins (widget, notifications).
extension PinLinks {
    /// Ouvre la fiche d'un pin : pinpinpin://pin/<id>
    static func pin(_ id: UUID) -> URL {
        URL(string: "\(scheme)://pin/\(id.uuidString)")!
    }
}
