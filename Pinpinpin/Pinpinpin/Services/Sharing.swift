import CoreTransferable
import Foundation
import SwiftData
import UIKit
import UniformTypeIdentifiers

extension UTType {
    /// Fichier « .pinpinpin » (JSON) déclaré dans l'Info.plist.
    static let pinpinpin = UTType(exportedAs: "app.pinpin.package")
}

// MARK: - Format d'échange

struct PinPackage: Codable {
    struct CategoryDTO: Codable {
        var id: UUID
        var name: String
        var symbol: String
        var colorHex: String
        /// Image par défaut d'une Pinlist créée (absente des anciens fichiers : l'oiseau).
        var defaultImage: String?
        /// Privée, partagée ou publique (absente des anciens fichiers : privée).
        var visibility: String?
    }

    struct PinDTO: Codable {
        var id: UUID
        var title: String
        var note: String
        var latitude: Double
        var longitude: Double
        var address: String?
        var createdAt: Date
        var categoryID: UUID?
        /// Absent des fichiers créés avant l'arrivée des tags.
        var tags: [String]?
        /// Image choisie à la main (sauf la photo, qui n'est pas partagée) et type de lieu.
        var imageChoice: String?
        var placeKind: String?
        /// Photo du lieu en JPEG (absente des anciens fichiers). Ajoutée au moment de l'envoi.
        var photo: Data?
        /// Lien du post d'origine (absent des anciens fichiers).
        var sourceURL: String?
        /// Vidéo ou titre audio (« video », « audio »), et `false` pour un pin sans lieu.
        /// Absents des anciens fichiers : un lieu.
        var mediaKind: String?
        var hasLocation: Bool?
    }

    var version: Int = 1
    var categories: [CategoryDTO]
    var pins: [PinDTO]

    @MainActor
    init(pins: [Pin], categories extra: [PinCategory] = []) {
        var categoriesByID: [UUID: CategoryDTO] = [:]
        for category in extra + pins.compactMap(\.category) {
            categoriesByID[category.id] = CategoryDTO(id: category.id, name: category.name,
                                                      symbol: category.symbol, colorHex: category.colorHex,
                                                      defaultImage: category.defaultImageRaw,
                                                      visibility: category.visibilityRaw)
        }
        self.categories = Array(categoriesByID.values)
        self.pins = pins.map {
            PinDTO(id: $0.id, title: $0.title, note: $0.note, latitude: $0.latitude,
                   longitude: $0.longitude, address: $0.address, createdAt: $0.createdAt,
                   categoryID: $0.category?.id, tags: $0.tags.isEmpty ? nil : $0.tags,
                   imageChoice: $0.imageChoice == .photo ? nil : $0.imageChoiceRaw,
                   placeKind: $0.placeKind, sourceURL: $0.sourceURL,
                   mediaKind: $0.mediaKindRaw, hasLocation: $0.hasLocation ? nil : false)
        }
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

/// Taille des photos mises dans un fichier Pinpin.
enum PhotoExport {
    /// Partage à un ami : 1 000 px, nette sur la fiche et légère à envoyer.
    case share
    /// Sauvegarde : la photo telle qu'elle est gardée (1 600 px).
    case backup

    static let shareMaxSide: CGFloat = 1000
}

/// Fichier à partager (AirDrop, Messages, Mail…). L'ami qui a Pinpin
/// l'ouvre et les pins / catégories sont ajoutés chez lui.
struct PinPackageFile: Transferable {
    let name: String
    let package: PinPackage
    var photos: PhotoExport = .share

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pinpinpin) { file in
            BadgeEvent.shared.record()
            let safeName = file.name
                .components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>"))
                .joined(separator: "-")
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent(safeName.isEmpty ? "Pins" : safeName)
                .appendingPathExtension("pinpinpin")
            // Les photos ne sont lues qu'ici, au moment de l'envoi (pas à chaque affichage du bouton).
            let package = file.package.withPhotos(file.photos)
            try PinPackage.encoder.encode(package).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

extension PinPackage {
    /// Le paquet avec les photos des pins, lues dans la base (hors du fil principal).
    func withPhotos(_ export: PhotoExport) -> PinPackage {
        let ids = pins.map(\.id)
        let context = ModelContext(PinStore.container)
        let stored = (try? context.fetch(FetchDescriptor<Pin>(predicate: #Predicate { ids.contains($0.id) }))) ?? []
        var photos: [UUID: Data] = [:]
        for pin in stored {
            guard let data = pin.photoData ?? pin.thumbnailData else { continue }
            switch export {
            case .backup:
                photos[pin.id] = data
            case .share:
                // Déjà assez petite : envoyée telle quelle, sinon réduite à 1 000 px.
                guard let image = UIImage(data: data),
                      max(image.size.width, image.size.height) > PhotoExport.shareMaxSide else {
                    photos[pin.id] = data
                    continue
                }
                photos[pin.id] = image.resized(maxSide: PhotoExport.shareMaxSide)
                    .jpegData(compressionQuality: 0.7) ?? data
            }
        }
        var copy = self
        for index in copy.pins.indices {
            copy.pins[index].photo = photos[copy.pins[index].id]
        }
        return copy
    }
}

/// Texte à partager (liens Plans), compté pour le badge « Passeur ».
struct SharedText: Transferable {
    let text: String

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation { (item: SharedText) -> String in
            BadgeEvent.shared.record()
            return item.text
        }
    }
}

/// Lien à partager, compté pour le badge « Passeur ».
struct SharedLink: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation { (item: SharedLink) -> URL in
            BadgeEvent.shared.record()
            return item.url
        }
    }
}

/// Version texte (liens Plans) pour les amis qui n'ont pas l'app.
enum ShareText {
    @MainActor
    static func text(title: String, pins: [Pin]) -> String {
        let lines = pins.map { pin in
            let tags = pin.tags.map { "#\($0)" }.joined(separator: " ")
            return ["📍 \(pin.displayTitle)", tags, pin.appleMapsURL.absoluteString]
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
        }
        return (["\(title) — via Pinpin"] + lines).joined(separator: "\n\n")
    }
}

// MARK: - Import

enum PinImporter {
    struct Result {
        var newPins: Int
        var newCategories: Int
    }

    /// Fusionne un fichier .pinpinpin dans la base : les catégories sont rapprochées
    /// par identifiant puis par nom, les pins déjà présents sont ignorés.
    @MainActor
    static func importFile(at url: URL, into context: ModelContext) throws -> Result {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }

        let data = try Data(contentsOf: url)
        let package = try PinPackage.decoder.decode(PinPackage.self, from: data)

        var knownCategories = try context.fetch(FetchDescriptor<PinCategory>())
        let knownPinIDs = Set(try context.fetch(FetchDescriptor<Pin>()).map(\.id))

        var categoryMap: [UUID: PinCategory] = [:]
        var result = Result(newPins: 0, newCategories: 0)

        for dto in package.categories {
            if let match = knownCategories.first(where: { $0.id == dto.id })
                ?? knownCategories.first(where: { $0.name.localizedCaseInsensitiveCompare(dto.name) == .orderedSame }) {
                categoryMap[dto.id] = match
            } else {
                let category = PinCategory(name: dto.name, symbol: dto.symbol, colorHex: dto.colorHex)
                category.id = dto.id
                // Seulement pour une Pinlist nouvelle : une Pinlist déjà là garde ses réglages.
                category.defaultImageRaw = dto.defaultImage
                if let raw = dto.visibility, let visibility = PinlistVisibility(rawValue: raw) {
                    category.visibility = visibility
                }
                context.insert(category)
                knownCategories.append(category)
                categoryMap[dto.id] = category
                result.newCategories += 1
            }
        }

        for dto in package.pins where !knownPinIDs.contains(dto.id) {
            let pin = Pin(title: dto.title, note: dto.note,
                          coordinate: .init(latitude: dto.latitude, longitude: dto.longitude),
                          address: dto.address,
                          category: dto.categoryID.flatMap { categoryMap[$0] },
                          createdAt: dto.createdAt)
            pin.id = dto.id
            pin.tags = dto.tags ?? []
            pin.imageChoiceRaw = dto.imageChoice
            pin.placeKind = dto.placeKind
            pin.sourceURL = dto.sourceURL
            pin.mediaKindRaw = dto.mediaKind
            pin.hasLocation = dto.hasLocation ?? true
            if let photo = dto.photo, let image = UIImage(data: photo) {
                pin.photoData = photo
                pin.thumbnailData = image.resized(maxSide: 240).jpegData(compressionQuality: 0.7)
            }
            context.insert(pin)
            result.newPins += 1
        }

        try context.save()
        return result
    }
}
