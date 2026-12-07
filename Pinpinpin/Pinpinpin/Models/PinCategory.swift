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
        case .shared: "Partagée"
        case .public: "Publique"
        }
    }

    var help: String {
        switch self {
        case .private: "Visible par vous seul."
        case .shared: "Visible par les Pinpals avec qui vous la partagez."
        case .public: "Visible par tous : d'autres pourront la suivre."
        }
    }
}

enum DefaultCategories {
    private static let defaults: [(name: String, symbol: String, color: String)] = [
        ("Restos", "fork.knife", "#F8C5B6"),
        ("Bars", "wineglass", "#D9B8F3"),
        ("Nature", "leaf", "#DFF37D"),
        ("À voir", "binoculars", "#4558C8"),
        ("Shopping", "bag", "#FFDE00"),
    ]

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
        guard (try? context.fetchCount(FetchDescriptor<PinCategory>())) == 0 else { return }

        for item in defaults {
            context.insert(PinCategory(name: item.name, symbol: item.symbol, colorHex: item.color))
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
}
