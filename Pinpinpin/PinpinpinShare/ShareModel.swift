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
    /// Lien vidéo ou audio : pas de recherche de lieu, la Pinlist est à choisir (sinon « À trier »).
    @Published private(set) var media: MediaLink?
    @Published private(set) var mediaTitle: String?
    /// Formulaire « Nouvelle Pinlist », à la place de la carte du lieu.
    @Published var creatingPinlist = false
    @Published var newPinlistName = ""
    @Published var newPinlistColor = "#00983A"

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
        // Les Pinlists créées ici et pas encore ajoutées par l'app, en tête.
        let created = ShareInbox.pendingPinlists().map(\.item)
        pinlists = created + (snapshot?.items ?? []).filter { item in !created.contains { $0.id == item.id } }
        pinlistID = snapshot?.lastUsedID.flatMap { id in pinlists.contains { $0.id == id } ? id : nil }
            ?? pinlists.first?.id
    }

    var place: PlaceFinder.Place? { places.indices.contains(placeIndex) ? places[placeIndex] : nil }
    var alternatives: [(index: Int, place: PlaceFinder.Place)] {
        places.enumerated().filter { $0.offset != placeIndex }.map { ($0.offset, $0.element) }
    }

    /// `nil` : le pin ira dans « À trier » (lieu introuvable, ou vidéo et titre sans Pinlist choisie).
    var pinlist: PinlistSnapshot.Item? {
        guard place != nil || media != nil else { return nil }
        return pinlists.first { $0.id == pinlistID }
    }

    var colorHex: String { pinlist?.colorHex ?? media?.kind.colorHex ?? "#292B2D" }

    /// L'app d'où vient le partage (« Instagram »), d'après le lien.
    var sourceApp: String? {
        guard let host = sourceURL?.host()?.lowercased() else { return nil }
        let apps = ["instagram": "Instagram", "tiktok": "TikTok", "youtube": "YouTube", "youtu.be": "YouTube",
                    "facebook": "Facebook", "threads": "Threads", "pinterest": "Pinterest",
                    "google": "Google Maps", "goo.gl": "Google Maps", "apple": "Plans"]
        return apps.first { host.contains($0.key) }?.value
    }

    /// Nom du pin : le titre de la vidéo ou du morceau, le lieu, sinon « Post Instagram ».
    var title: String {
        if let media { return mediaTitle ?? media.origin }
        return place?.name ?? sourceApp.map { "Post \($0)" } ?? "Post partagé"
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

        // Vidéo ou audio, reconnu d'après le domaine : jamais de recherche de lieu.
        if let found = MediaLink.classify(sourceURL), let sourceURL {
            media = found
            pinlistID = nil
            let preview = await PlaceFinder.mediaPreview(of: sourceURL)
            mediaTitle = Self.mediaTitle(preview, kind: found.kind)
            if image == nil, let imageURL = preview.imageURL,
               let reply = try? await URLSession.shared.data(from: imageURL), reply.0.count < 15_000_000 {
                image = UIImage(data: reply.0)
            }
            step = .ready
            return
        }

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

    /// Toucher une Pinlist la choisit. Pour une vidéo ou un titre, la retoucher la retire (« À trier »).
    func select(_ id: UUID) {
        if media != nil, pinlistID == id {
            pinlistID = nil
        } else {
            pinlistID = id
        }
    }

    // MARK: Nouvelle Pinlist

    var canCreatePinlist: Bool { !newPinlistName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func startPinlist() {
        newPinlistName = ""
        newPinlistColor = "#00983A"
        creatingPinlist = true
    }

    /// Dépose la Pinlist pour l'app (privée, l'oiseau par défaut), la met en tête de la rangée et la choisit.
    func createPinlist() {
        let name = newPinlistName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let pinlist = InboxPinlist(id: UUID(), name: name, colorHex: newPinlistColor, createdAt: .now)
        guard ShareInbox.drop(pinlist) else { return }
        pinlists.insert(pinlist.item, at: 0)
        pinlistID = pinlist.id
        suggestedFromKind = false
        creatingPinlist = false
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
                             sourceURL: sourceURL?.absoluteString, createdAt: .now, hasImage: false,
                             mediaKind: media?.kind.rawValue)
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

    /// « Trois jours dans les Alpes », « Soleil d'hiver · Lou Dalia » : sans le nom de l'app ajouté par la page.
    private static func mediaTitle(_ preview: PlaceFinder.MediaPreview, kind: MediaLink.Kind) -> String? {
        guard var title = preview.title?.replacingOccurrences(of: "\u{200E}", with: "") else { return nil }
        for suffix in [" - YouTube", " on Apple Music", " sur Apple Music", " – Apple Music", " - Apple Music",
                       " | Deezer", " - Deezer", " | Spotify", " - Spotify", " on Vimeo", " sur Vimeo",
                       " - Vidéo Dailymotion", " | SoundCloud"] where title.hasSuffix(suffix) {
            title = String(title.dropLast(suffix.count))
        }
        title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        if kind == .audio, let author = preview.author, !title.localizedCaseInsensitiveContains(author) {
            return "\(title) · \(author)"
        }
        return title
    }

    private static func firstLink(in text: String) -> URL? {
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        return detector?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))?.url
    }
}
