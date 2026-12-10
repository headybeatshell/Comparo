import Foundation
import SwiftData
import SwiftUI

/// Une Pinlist (une collection de pins, comme une playlist).
/// Le type garde son nom d'origine pour ne pas migrer la base de données.
@Model
final class PinCategory {
    var id: UUID = UUID()
    var name: String = ""
    var symbol: String = "mappin"
    var colorHex: String = "#FFDE00"
    var createdAt: Date = Date()
    /// Valeur brute de `PinlistVisibility` (« private », « shared », « public »).
    var visibilityRaw: String = PinlistVisibility.private.rawValue
    /// Clé des cinq Pinlists d'origine (« restos », « bars », « nature », « a_voir », « shopping »),
    /// `nil` pour une Pinlist créée par l'utilisateur. Ne change pas si la Pinlist est renommée.
    var originKey: String?
    /// Image par défaut des pins d'une Pinlist créée (voir `PinImageChoice`). `nil` : l'oiseau.
    var defaultImageRaw: String?
    /// Pinlist à plusieurs : la zone iCloud qui la porte (« pinlist-<id> ») et son propriétaire
    /// (`CKCurrentUserDefaultName` quand c'est moi). `nil` : Pinlist sur cet iPhone seulement.
    var cloudZoneName: String?
    var cloudZoneOwner: String?
    /// Pinlist à plusieurs : chacun peut ajouter des pins (sinon, seul le créateur).
    var everyoneCanAdd: Bool = true
    /// Pinlist à plusieurs : les membres (`PinlistMember`, en JSON), gardés pour l'affichage hors ligne.
    var membersData: Data?

    /// Supprimer une Pinlist ne supprime pas ses pins (ils passent dans « À trier »).
    @Relationship(deleteRule: .nullify, inverse: \Pin.category)
    var pins: [Pin]? = []

    init(name: String, symbol: String = "mappin", colorHex: String = PinlistPalette.defaultColor) {
        self.name = name
        self.symbol = symbol
        self.colorHex = colorHex
    }

    var visibility: PinlistVisibility {
        get { PinlistVisibility(rawValue: visibilityRaw) ?? .private }
        set { visibilityRaw = newValue.rawValue }
    }

    var color: Color { Color(hex: colorHex) }
    /// Couleur du texte et des icônes posés sur `color`.
    var foreground: Color { PinlistPalette.foreground(on: colorHex) }
    var pinCount: Int { pins?.count ?? 0 }

    /// Date du dernier pin ajouté (ou de création de la Pinlist).
    var lastActivity: Date {
        pins?.map(\.createdAt).max() ?? createdAt
    }

    /// Ville la plus fréquente parmi les pins (« Asnières-sur-Seine »).
    var mainPlace: String? {
        let cities = (pins ?? []).compactMap(\.city)
        let counts = Dictionary(cities.map { ($0, 1) }, uniquingKeysWith: +)
        return counts.max { $0.value < $1.value }?.key
    }

    /// Icône au trait régulier (les anciennes données utilisaient des « .fill »).
    static func regularSymbol(_ symbol: String) -> String {
        symbol.hasSuffix(".fill") ? String(symbol.dropLast(5)) : symbol
    }
}

/// Qui peut voir une Pinlist. Pour l'instant, seule l'étiquette change :
/// le partage en direct et les Pinlists publiques demandent un serveur.
enum PinlistVisibility: String, CaseIterable, Identifiable {
    case `private`, shared, `public`

    var id: String { rawValue }

    var label: String {
        switch self {
        case .private: "Privée"
        case .shared: "À plusieurs"
        case .public: "Publique"
        }
    }

    var help: String {
        switch self {
        case .private: "Visible par vous seul."
        case .shared: "Les personnes invitées la voient et y ajoutent leurs pins."
        case .public: "Visible par tous : d'autres pourront la suivre."
        }
    }
}

enum DefaultCategories {
    /// Les cinq Pinlists d'origine, dans l'ordre du board.
    static let defaults: [(key: String, name: String, symbol: String, color: String)] = [
        ("restos", "Restos", "fork.knife", "#EE5E37"),
        ("bars", "Bars", "wineglass", "#D9B8F3"),
        ("nature", "Nature", "leaf", "#DFF37D"),
        ("a_voir", "À voir", "binoculars", "#4558C8"),
        ("shopping", "Shopping", "bag", "#FFDE00"),
    ]

    /// Rang d'une Pinlist d'origine dans le board (nil pour une Pinlist créée).
    static func order(of key: String?) -> Int? {
        guard let key else { return nil }
        return defaults.firstIndex { $0.key == key }
    }

    /// Couleurs des Pinlists par défaut dans la charte précédente (Pinpinpin).
    private static let legacyDefaults: [String: String] = [
        "Restos": "#F7CFCB", "Bars": "#CBD0EE", "Nature": "#C4E6CF",
        "À voir": "#27348B", "Shopping": "#E30613",
    ]

    /// Crée quelques Pinlists au tout premier lancement.
    @MainActor
    static func seedIfNeeded(in context: ModelContext) {
        let key = "didSeedDefaultCategories"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        UserDefaults.standard.set(true, forKey: paletteKey)
        UserDefaults.standard.set(true, forKey: pinpinPaletteKey)
        UserDefaults.standard.set(true, forKey: originsKey)
        guard (try? context.fetchCount(FetchDescriptor<PinCategory>())) == 0 else { return }

        for item in defaults {
            let category = PinCategory(name: item.name, symbol: item.symbol, colorHex: item.color)
            category.originKey = item.key
            context.insert(category)
        }
        try? context.save()
    }

    private static let paletteKey = "didMigrateToBrandPalette"

    /// Une seule fois : passe les Pinlists existantes sur la nouvelle palette
    /// (couleurs de la charte, icônes au trait régulier).
    @MainActor
    static func migrateToBrandPaletteIfNeeded(in context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: paletteKey) else { return }
        UserDefaults.standard.set(true, forKey: paletteKey)
        guard let categories = try? context.fetch(FetchDescriptor<PinCategory>()) else { return }

        for category in categories {
            if let preset = defaults.first(where: { $0.name == category.name }) {
                category.colorHex = preset.color
            } else if !PinlistPalette.colors.contains(category.colorHex.uppercased()) {
                category.colorHex = PinlistPalette.nearest(to: category.colorHex)
            }
            category.symbol = PinCategory.regularSymbol(category.symbol)
        }
        try? context.save()
    }

    private static let pinpinPaletteKey = "didMigrateToPinpinPalette"

    /// Une seule fois : passe les Pinlists sur la palette Pinpin (le jaune remplace le rouge).
    /// Les Pinlists par défaut restées à leur couleur d'origine prennent leur nouvelle couleur ;
    /// les autres prennent l'équivalent dans la nouvelle palette.
    @MainActor
    static func migrateToPinpinPaletteIfNeeded(in context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: pinpinPaletteKey) else { return }
        UserDefaults.standard.set(true, forKey: pinpinPaletteKey)
        guard let categories = try? context.fetch(FetchDescriptor<PinCategory>()) else { return }

        for category in categories {
            let hex = category.colorHex.uppercased()
            if legacyDefaults[category.name] == hex,
               let preset = defaults.first(where: { $0.name == category.name }) {
                category.colorHex = preset.color
            } else if let mapped = PinlistPalette.legacyMapping[hex] {
                category.colorHex = mapped
            } else if !PinlistPalette.colors.contains(hex) {
                category.colorHex = PinlistPalette.nearest(to: hex)
            }
        }
        try? context.save()
    }

    private static let originsKey = "didMarkOriginalPinlists"

    /// Une seule fois (version « boards ») : reconnaît les cinq Pinlists d'origine à leur nom,
    /// les marque pour de bon (`originKey`) et leur donne les couleurs du board.
    /// Ne supprime rien et ne touche pas aux Pinlists créées par l'utilisateur.
    @MainActor
    static func markOriginalsIfNeeded(in context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: originsKey) else { return }
        guard let categories = try? context.fetch(FetchDescriptor<PinCategory>(sortBy: [SortDescriptor(\.createdAt)]))
        else { return }

        for item in defaults where !categories.contains(where: { $0.originKey == item.key }) {
            // En cas de doublon de nom, la plus ancienne est l'originale.
            guard let match = categories.first(where: {
                $0.originKey == nil && $0.name.compare(item.name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }) else { continue }
            match.originKey = item.key
            match.colorHex = item.color
        }
        try? context.save()
        UserDefaults.standard.set(true, forKey: originsKey)
    }

    private static let sixColorsKey = "didMigrateToSixColors"

    /// Ancienne palette (12 couleurs) → les six couleurs des Pinlists, par famille de couleur
    /// (correspondance validée : les teintes douces gardent leur famille, l'encre passe en bleu).
    static let sixColorMapping: [String: String] = [
        "#FFDE00": "#FFDE00", "#DFF37D": "#DFF37D", "#00983A": "#00983A",
        "#D9B8F3": "#D9B8F3", "#4558C8": "#4558C8", "#EE5E37": "#EE5E37",
        "#292B2D": "#4558C8", "#FFF1A1": "#FFDE00", "#C3E6CE": "#00983A",
        "#EDDDF9": "#D9B8F3", "#C9CFF1": "#4558C8", "#F8C5B6": "#EE5E37",
    ]

    /// Une seule fois (lot 3) : les Pinlists créées passent sur les six couleurs.
    /// Les cinq Pinlists d'origine ne sont pas concernées. Rien n'est supprimé.
    @MainActor
    static func migrateToSixColorsIfNeeded(in context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: sixColorsKey) else { return }
        guard let categories = try? context.fetch(FetchDescriptor<PinCategory>()) else { return }
        for category in categories where category.originKey == nil {
            let hex = category.colorHex.uppercased()
            if let mapped = sixColorMapping[hex] {
                category.colorHex = mapped
            } else {
                let name = Birds.colorName(for: hex)
                category.colorHex = Birds.colors.first { $0.name == name }?.hex ?? "#00983A"
            }
        }
        try? context.save()
        UserDefaults.standard.set(true, forKey: sixColorsKey)
    }
}

