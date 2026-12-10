import CoreLocation
import Foundation
import SwiftData

/// Un lieu épinglé. Toutes les propriétés ont une valeur par défaut pour rester
/// compatibles avec une future synchronisation iCloud (CloudKit).
@Model
final class Pin {
    var id: UUID = UUID()
    var title: String = ""
    var note: String = ""
    var latitude: Double = 0
    var longitude: Double = 0
    var address: String?
    var createdAt: Date = Date()
    var category: PinCategory?
    /// Photo du lieu (JPEG compressé, stocké hors de la base).
    @Attribute(.externalStorage) var photoData: Data?
    /// Vignette de la photo, pour les listes.
    var thumbnailData: Data?
    /// Tags libres (« brunch », « terrasse »…), sans « # », dans l'ordre d'ajout.
    var tags: [String] = []
    /// Image choisie à la main (voir `PinImageChoice`). `nil` : image par défaut, qui suit la Pinlist.
    var imageChoiceRaw: String?
    /// Type de lieu Apple Plans quand il est connu (`MKPointOfInterestCategory.rawValue`).
    var placeKind: String?
    /// Lien du post d'où vient le pin (Instagram, TikTok…), ajouté par « Ajouter à Pinpin ».
    var sourceURL: String?
    /// Pinlist à plusieurs : qui a ajouté le pin (identifiant iCloud et prénom).
    /// `nil` : moi (mes pins, et ceux d'avant le partage de la Pinlist).
    var authorID: String?
    var authorName: String?
    /// Lien vidéo ou audio (« video », « audio ») ajouté par « Ajouter à Pinpin ». `nil` : un lieu.
    var mediaKindRaw: String?
    /// `false` : pin sans lieu (vidéo, titre…). Il n'est ni sur la carte, ni dans « Près de moi »,
    /// ni dans les rappels, jusqu'à ce qu'on lui ajoute un lieu.
    var hasLocation: Bool = true

    init(title: String = "",
         note: String = "",
         coordinate: CLLocationCoordinate2D,
         address: String? = nil,
         category: PinCategory? = nil,
         createdAt: Date = .now) {
        self.title = title
        self.note = note
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
        self.address = address
        self.category = category
        self.createdAt = createdAt
    }

    /// Le pin porte-t-il ce tag (sans tenir compte des majuscules ni des accents) ?
    func hasTag(_ tag: String) -> Bool {
        tags.contains { PinTags.same($0, tag) }
    }

    /// Vidéo ou titre audio, d'après le lien d'où vient le pin.
    var media: MediaLink? {
        guard let kind = mediaKindRaw.flatMap(MediaLink.Kind.init(rawValue:)) else { return nil }
        return MediaLink.classify(sourceURL) ?? MediaLink(kind: kind, origin: kind.label)
    }

    /// Ce qu'on affiche à la place de la distance pour un pin sans lieu : « YouTube ».
    var originText: String? {
        hasLocation ? nil : (media?.origin ?? "Sans lieu")
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Nom affiché : le titre, sinon l'adresse, sinon la date.
    var displayTitle: String {
        if !title.isEmpty { return title }
        if let address, !address.isEmpty { return address }
        return "Pin du \(createdAt.formatted(date: .abbreviated, time: .shortened))"
    }

    /// Rue, tirée de l'adresse (« 2 Villa Pauline »).
    var street: String? {
        guard let first = address?.split(separator: ",").first else { return nil }
        let street = first.trimmingCharacters(in: .whitespaces)
        return street.isEmpty ? nil : street
    }

    /// Couleur et icône du pin (celles de sa Pinlist, ou encre pour « À trier »).
    var colorHex: String { category?.colorHex ?? "#292B2D" }
    var symbol: String { category?.symbol ?? "mappin" }

    /// Ville, tirée de l'adresse (« 2 Villa Pauline, Asnières-sur-Seine »).
    var city: String? {
        guard let parts = address?.split(separator: ","), parts.count >= 2, let last = parts.last else {
            return nil
        }
        let city = last.trimmingCharacters(in: .whitespaces)
        return city.isEmpty ? nil : city
    }

    var coordinateString: String {
        String(format: "%.5f, %.5f", latitude, longitude)
    }

    /// Itinéraire vers le pin dans Plans.
    var directionsURL: URL {
        URL(string: "https://maps.apple.com/?daddr=\(latitude),\(longitude)")!
    }

    /// « Pinné le 6 déc. 2026 à 14 h 49 »
    var pinnedOnText: String {
        let day = createdAt.formatted(.dateTime.day().month(.abbreviated).year())
        let parts = Calendar.current.dateComponents([.hour, .minute], from: createdAt)
        let time = String(format: "%d h %02d", parts.hour ?? 0, parts.minute ?? 0)
        return "Pinné le \(day) à \(time)"
    }

    /// Lien Plans, lisible même par des amis qui n'ont pas l'app.
    var appleMapsURL: URL {
        var components = URLComponents(string: "https://maps.apple.com/")!
        components.queryItems = [
            URLQueryItem(name: "ll", value: "\(latitude),\(longitude)"),
            URLQueryItem(name: "q", value: displayTitle),
        ]
        return components.url!
    }
}
