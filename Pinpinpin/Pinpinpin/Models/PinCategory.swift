import Foundation
import SwiftData
import SwiftUI

@Model
final class PinCategory {
    var id: UUID = UUID()
    var name: String = ""
    var symbol: String = "mappin"
    var colorHex: String = "#FF3B30"
    var createdAt: Date = Date()

    /// Supprimer une catégorie ne supprime pas ses pins (ils deviennent « sans catégorie »).
    @Relationship(deleteRule: .nullify, inverse: \Pin.category)
    var pins: [Pin]? = []

    init(name: String, symbol: String = "mappin", colorHex: String = "#FF3B30") {
        self.name = name
        self.symbol = symbol
        self.colorHex = colorHex
    }

    var color: Color { Color(hex: colorHex) }
    var pinCount: Int { pins?.count ?? 0 }
}

enum CategoryPalette {
    static let colors = [
        "#FF3B30", "#FF9500", "#FFCC00", "#34C759", "#00C7BE", "#30B0C7",
        "#007AFF", "#5856D6", "#AF52DE", "#FF2D55", "#A2845E", "#8E8E93",
    ]

    static let symbols = [
        "mappin", "star.fill", "heart.fill", "flag.fill", "sparkles",
        "fork.knife", "cup.and.saucer.fill", "wineglass.fill", "birthday.cake.fill", "cart.fill",
        "bag.fill", "gift.fill", "house.fill", "building.2.fill", "bed.double.fill",
        "binoculars.fill", "camera.fill", "theatermasks.fill", "music.note", "book.fill",
        "leaf.fill", "tree.fill", "beach.umbrella.fill", "mountain.2.fill", "pawprint.fill",
        "figure.walk", "bicycle", "car.fill", "parkingsign", "dumbbell.fill",
    ]
}

enum DefaultCategories {
    /// Crée quelques catégories au tout premier lancement.
    @MainActor
    static func seedIfNeeded(in context: ModelContext) {
        let key = "didSeedDefaultCategories"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        guard (try? context.fetchCount(FetchDescriptor<PinCategory>())) == 0 else { return }

        let defaults: [(String, String, String)] = [
            ("Restos", "fork.knife", "#FF9500"),
            ("Bars", "wineglass.fill", "#AF52DE"),
            ("À voir", "binoculars.fill", "#007AFF"),
            ("Shopping", "bag.fill", "#FF2D55"),
            ("Nature", "leaf.fill", "#34C759"),
        ]
        for (name, symbol, color) in defaults {
            context.insert(PinCategory(name: name, symbol: symbol, colorHex: color))
        }
        try? context.save()
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        self.init(red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }
}
