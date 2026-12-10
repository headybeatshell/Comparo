import CoreLocation
import UIKit
import UniformTypeIdentifiers

/// État de la feuille « Ajouter à Pinpin » : ce qui a été partagé, le lieu trouvé, la Pinlist choisie.
@MainActor
final class ShareModel: ObservableObject {
    enum Step { case searching, ready, saved }

    @Published private(set) var step: Step = .searching
    @Published private(set) var places: [PlaceFinder.Place] = []
    @Published var placeIndex = 0
    @Published private(set) var image: UIImage?
    @Published private(set) var pinlists: [PinlistSnapshot.Item] = []
    @Published var pinlistID: UUID?
    /// La Pinlist a été choisie d'après le type de lieu.
    @Published private(set) var suggestedFromKind = false
    @Published private(set) var savedID: UUID?

    let close: () -> Void
    let openApp: (URL) -> Void
    private(set) var sourceURL: URL?
    private var sharedText: String?
    private var sharedImageData: Data?
    private let here = CLLocationManager().location

    init(close: @escaping () -> Void, openApp: @escaping (URL) -> Void) {
        self.close = close
        self.openApp = openApp
        let snapshot = PinlistSnapshot.load()
        pinlists = snapshot?.items ?? []
        pinlistID = snapshot?.lastUsedID.flatMap { id in pinlists.contains { $0.id == id } ? id : nil }
            ?? pinlists.first?.id
    }

    var place: PlaceFinder.Place? { places.indices.contains(placeIndex) ? places[placeIndex] : nil }
    var alternatives: [(index: Int, place: PlaceFinder.Place)] {
        places.enumerated().filter { $0.offset != placeIndex }.map { ($0.offset, $0.element) }
    }

    /// `nil` sans lieu : le pin ira dans « À trier ».
    var pinlist: PinlistSnapshot.Item? {
        guard place != nil else { return nil }
        return pinlists.first { $0.id == pinlistID }
    }

    var colorHex: String { pinlist?.colorHex ?? "#292B2D" }

    /// L'app d'où vient le partage (« Instagram »), d'après le lien.
    var sourceApp: String? {
        guard let host = sourceURL?.host()?.lowercased() else { return nil }
        let apps = ["instagram": "Instagram", "tiktok": "TikTok", "youtube": "YouTube", "youtu.be": "YouTube",
                    "facebook": "Facebook", "threads": "Threads", "pinterest": "Pinterest",
                    "google": "Google Maps", "goo.gl": "Google Maps", "apple": "Plans"]
        return apps.first { host.contains($0.key) }?.value
    }

    /// Nom du pin : le lieu, sinon « Post Instagram ».
    var title: String {
        place?.name ?? sourceApp.map { "Post \($0)" } ?? "Post partagé"
    }

    var distanceText: String? {
        guard let here, let place else { return nil }
        let meters = here.distance(from: CLLocation(latitude: place.latitude, longitude: place.longitude))
        if meters < 1_000 { return "\(Int((meters / 10).rounded()) * 10) m" }
        if meters < 100_000 { return String(format: "%.1f km", meters / 1_000).replacingOccurrences(of: ".", with: ",") }
        return "\(Int(meters / 1_000)) km"
    }

    // MARK: Lecture du partage

    func load(from items: [NSExtensionItem]) async {
        for provider in items.flatMap({ $0.attachments ?? [] }) {
            if sourceURL == nil, provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
               let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL,
               !url.isFileURL {
                sourceURL = url
            } else if sharedText == nil, provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                      let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
                sharedText = text
            } else if sharedImageData == nil, provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                let item = try? await provider.loadItem(forTypeIdentifier: UTType.image.identifier)
                if let url = item as? URL { sharedImageData = try? Data(contentsOf: url) }
                else if let data = item as? Data { sharedImageData = data }
                else if let picture = item as? UIImage { sharedImageData = picture.jpegData(compressionQuality: 0.8) }
            }
        }
        if sourceURL == nil, let text = sharedText { sourceURL = Self.firstLink(in: text) }
        if let sharedImageData { image = UIImage(data: sharedImageData)?.preparingThumbnail(of: CGSize(width: 1600, height: 1600)) }

        let result = await PlaceFinder.find(url: sourceURL, text: sharedText, near: here)
        if image == nil, let imageURL = result.imageURL,
           let reply = try? await URLSession.shared.data(from: imageURL), reply.0.count < 15_000_000 {
            image = UIImage(data: reply.0)
        }
        places = result.places
        placeIndex = 0
        suggestPinlist()
        step = .ready
    }

    /// Pinlist d'origine qui correspond au type de lieu, sinon la dernière utilisée.
    func suggestPinlist() {
        guard let place,
              let key = PinlistSnapshot.suggestedOriginKey(placeKind: place.category, name: place.name),
              let match = pinlists.first(where: { $0.originKey == key }) else {
            suggestedFromKind = false
            return
        }
        pinlistID = match.id
        suggestedFromKind = true
    }

    func choosePlace(_ index: Int) {
        placeIndex = index
        suggestPinlist()
    }

    // MARK: Épingler

    func pin() {
        let id = UUID()
        let item = InboxItem(id: id, title: title, address: place?.address,
                             latitude: place?.latitude, longitude: place?.longitude,
                             placeKind: place?.category, pinlistID: pinlist?.id,
                             sourceURL: sourceURL?.absoluteString, createdAt: .now, hasImage: false)
        let data = image.flatMap { picture -> Data? in
            let side = max(picture.size.width, picture.size.height)
            let scaled = side > 1600 ? picture.preparingThumbnail(of: CGSize(width: picture.size.width * 1600 / side,
                                                                             height: picture.size.height * 1600 / side)) : picture
            return (scaled ?? picture).jpegData(compressionQuality: 0.8)
        }
        guard ShareInbox.drop(item, image: data) else {
            close()
            return
        }
        savedID = id
        step = .saved
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func openPinpin() {
        guard let savedID, let url = URL(string: "pinpinpin://pin/\(savedID.uuidString)") else {
            close()
            return
        }
        openApp(url)
    }

    private static func firstLink(in text: String) -> URL? {
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        return detector?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))?.url
    }
}
