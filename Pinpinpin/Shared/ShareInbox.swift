import Foundation

/// Échanges entre l'app et l'extension « Ajouter à Pinpin », par le dossier de l'App Group.
///
/// - L'app écrit la liste de ses Pinlists (`PinlistSnapshot`) : l'extension les propose.
/// - L'extension dépose chaque pin dans la boîte d'arrivée (`ShareInbox`) : l'app l'ajoute
///   à sa base à la prochaine ouverture. L'extension ne touche jamais la base elle-même.
/// - Une Pinlist créée depuis la feuille est déposée de la même façon (`InboxPinlist`), dans
///   `Inbox/Pinlists/` : l'app la crée, avec le même identifiant, avant d'ajouter les pins.
enum ShareGroup {
    static let id: String? = Bundle.main.object(forInfoDictionaryKey: "PinpinAppGroup") as? String

    static var defaults: UserDefaults? { id.flatMap(UserDefaults.init(suiteName:)) }

    static var folder: URL? {
        id.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
    }
}

/// Les Pinlists de l'app, dans l'ordre du board.
struct PinlistSnapshot: Codable, Equatable {
    struct Item: Codable, Equatable, Identifiable {
        let id: UUID
        let name: String
        let colorHex: String
        /// Clé d'une Pinlist d'origine (« restos »…), `nil` pour une Pinlist créée.
        let originKey: String?
    }

    var items: [Item]
    /// Dernière Pinlist utilisée pour un nouveau pin.
    var lastUsedID: UUID?

    private static let key = "share.pinlists"

    static func load() -> PinlistSnapshot? {
        guard let data = ShareGroup.defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(PinlistSnapshot.self, from: data)
    }

    func save() {
        guard Self.load() != self, let data = try? JSONEncoder().encode(self) else { return }
        ShareGroup.defaults?.set(data, forKey: Self.key)
    }

    /// Pinlist d'origine conseillée pour un type de lieu Apple (`MKPointOfInterestCategory.rawValue`)
    /// ou d'après les mots du nom.
    static func suggestedOriginKey(placeKind: String?, name: String) -> String? {
        let kind = (placeKind ?? "").replacingOccurrences(of: "MKPOICategory", with: "").lowercased()
        let text = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        func has(_ words: String...) -> Bool { words.contains { text.contains($0) } }

        switch kind {
        case "restaurant", "bakery", "cafe", "foodmarket": return "restos"
        case "nightlife", "brewery", "winery", "distillery": return "bars"
        case "park", "nationalpark", "beach", "campground", "hiking": return "nature"
        case "museum", "theater", "movietheater", "stadium", "amusementpark", "aquarium", "zoo",
             "landmark", "nationalmonument", "castle", "musicvenue", "planetarium", "library": return "a_voir"
        case "store", "pharmacy": return "shopping"
        default: break
        }
        if has("bar ", "cocktail", "pub", "cave a vin", "wine") { return "bars" }
        if has("restaurant", "resto", "bistro", "brasserie", "pizz", "burger", "cafe", "boulang", "brunch") {
            return "restos"
        }
        if has("parc", "jardin", "plage", "foret", "lac") { return "nature" }
        if has("musee", "galerie", "fondation", "expo", "theatre", "cinema") { return "a_voir" }
        if has("boutique", "shop", "store", "librairie", "concept") { return "shopping" }
        return nil
    }
}

/// Un pin préparé par l'extension, en attente d'être ajouté par l'app.
struct InboxItem: Codable, Identifiable {
    let id: UUID
    var title: String
    var address: String?
    /// `nil` : lieu non trouvé. Le pin ira dans « À trier », à l'endroit où l'on se trouve.
    var latitude: Double?
    var longitude: Double?
    var placeKind: String?
    /// `nil` : « À trier ».
    var pinlistID: UUID?
    /// Le lien du post partagé.
    var sourceURL: String?
    var createdAt: Date
    /// Une image (photo du post) accompagne le pin : `<id>.jpg` dans la boîte.
    var hasImage: Bool
    /// Lien vidéo ou audio (« video », « audio ») : pin sans lieu. Absent des pins d'avant.
    var mediaKind: String?
}

/// Une Pinlist créée depuis la feuille « Ajouter à Pinpin », en attente d'être créée par l'app.
struct InboxPinlist: Codable, Identifiable {
    let id: UUID
    var name: String
    var colorHex: String
    var createdAt: Date

    var item: PinlistSnapshot.Item {
        PinlistSnapshot.Item(id: id, name: name, colorHex: colorHex, originKey: nil)
    }
}

enum ShareInbox {
    static var folder: URL? {
        guard let base = ShareGroup.folder else { return nil }
        let folder = base.appending(path: "Inbox", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Dépose un pin (et sa photo) dans la boîte. La photo est écrite avant le pin :
    /// l'app ne voit jamais un pin dont la photo manque encore.
    @discardableResult
    static func drop(_ item: InboxItem, image: Data?) -> Bool {
        guard let folder else { return false }
        var item = item
        if let image {
            item.hasImage = (try? image.write(to: imageURL(item.id, in: folder), options: .atomic)) != nil
        }
        guard let data = try? JSONEncoder().encode(item) else { return false }
        return (try? data.write(to: folder.appending(path: "\(item.id.uuidString).json"), options: .atomic)) != nil
    }

    /// Les pins en attente, du plus ancien au plus récent.
    static func pending() -> [InboxItem] {
        guard let folder,
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        else { return [] }
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(InboxItem.self, from: Data(contentsOf: $0)) }
            .sorted { $0.createdAt < $1.createdAt }
    }

    // MARK: Pinlists créées dans la feuille

    private static var pinlistFolder: URL? {
        guard let folder else { return nil }
        let pinlists = folder.appending(path: "Pinlists", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: pinlists, withIntermediateDirectories: true)
        return pinlists
    }

    @discardableResult
    static func drop(_ pinlist: InboxPinlist) -> Bool {
        guard let folder = pinlistFolder, let data = try? JSONEncoder().encode(pinlist) else { return false }
        return (try? data.write(to: folder.appending(path: "\(pinlist.id.uuidString).json"), options: .atomic)) != nil
    }

    /// Les Pinlists en attente, de la plus récente à la plus ancienne.
    static func pendingPinlists() -> [InboxPinlist] {
        guard let folder = pinlistFolder,
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        else { return [] }
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(InboxPinlist.self, from: Data(contentsOf: $0)) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    /// À appeler une fois la Pinlist enregistrée dans la base.
    static func remove(_ pinlist: InboxPinlist) {
        guard let folder = pinlistFolder else { return }
        try? FileManager.default.removeItem(at: folder.appending(path: "\(pinlist.id.uuidString).json"))
    }

    static func image(for item: InboxItem) -> Data? {
        guard item.hasImage, let folder else { return nil }
        return try? Data(contentsOf: imageURL(item.id, in: folder))
    }

    /// À appeler une fois le pin enregistré dans la base.
    static func remove(_ item: InboxItem) {
        guard let folder else { return }
        try? FileManager.default.removeItem(at: folder.appending(path: "\(item.id.uuidString).json"))
        try? FileManager.default.removeItem(at: imageURL(item.id, in: folder))
    }

    private static func imageURL(_ id: UUID, in folder: URL) -> URL {
        folder.appending(path: "\(id.uuidString).jpg")
    }
}
