#if DEBUG
import CoreLocation
import SwiftData
import SwiftUI

/// Données fictives pour les aperçus Xcode (canevas), comme sur les maquettes.
@MainActor
enum PreviewData {
    static let container: ModelContainer = {
        let container = try! ModelContainer(for: Pin.self, PinCategory.self,
                                            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let base = CLLocationCoordinate2D(latitude: 48.91647, longitude: 2.27720)

        func pinlist(_ name: String, _ symbol: String, _ color: String, daysAgo: Double,
                     key: String? = nil) -> PinCategory {
            let category = PinCategory(name: name, symbol: symbol, colorHex: color)
            category.originKey = key
            category.createdAt = .now.addingTimeInterval(-daysAgo * 86_400)
            context.insert(category)
            return category
        }

        func pin(_ title: String, _ category: PinCategory?, minutesAgo: Double, dLat: Double, dLon: Double,
                 address: String = "2 Villa Pauline, Asnières-sur-Seine", tags: [String] = []) {
            let pin = Pin(title: title,
                          coordinate: .init(latitude: base.latitude + dLat, longitude: base.longitude + dLon),
                          address: address, category: category,
                          createdAt: .now.addingTimeInterval(-minutesAgo * 60))
            pin.tags = tags
            context.insert(pin)
        }

        let restos = pinlist("Restos", "fork.knife", "#EE5E37", daysAgo: 30, key: "restos")
        let bars = pinlist("Bars", "wineglass", "#D9B8F3", daysAgo: 29, key: "bars")
        let nature = pinlist("Nature", "leaf", "#DFF37D", daysAgo: 28, key: "nature")
        _ = pinlist("À voir", "binoculars", "#4558C8", daysAgo: 27, key: "a_voir")
        let shopping = pinlist("Shopping", "bag", "#FFDE00", daysAgo: 26, key: "shopping")

        pin("Le Petit Bouillon", restos, minutesAgo: 9_000, dLat: 0.002, dLon: -0.003, tags: ["pas cher", "terrasse"])
        pin("Le Comptoir", bars, minutesAgo: 8_000, dLat: 0.003, dLon: -0.004, tags: ["terrasse"])
        pin("Bar des Amis", bars, minutesAgo: 7_000, dLat: -0.001, dLon: 0.001)
        pin("La Cave", bars, minutesAgo: 6_000, dLat: -0.0012, dLon: 0.0013, tags: ["vin nature", "à tester"])
        pin("Le Zinc", bars, minutesAgo: 5_000, dLat: -0.0011, dLon: 0.0009)
        pin("Parc Robinson", nature, minutesAgo: 4_000, dLat: 0.0025, dLon: 0.003)
        pin("Naturalia", shopping, minutesAgo: 32, dLat: 0, dLon: 0, address: "2 Villa Pauline, Asnières-sur-Seine")
        pin("Body mag", shopping, minutesAgo: 0.05, dLat: 0.0004, dLon: 0.0002)
        pin("", nil, minutesAgo: 120, dLat: 0.001, dLon: 0.002, address: "14 Rue de Paris, Asnières-sur-Seine")
        pin("", nil, minutesAgo: 240, dLat: -0.002, dLon: 0.001, address: "3 Quai du Dr Dervaux, Asnières-sur-Seine")
        pin("", nil, minutesAgo: 400, dLat: 0.0015, dLon: -0.001, address: "8 Rue Bapst, Asnières-sur-Seine")

        try? context.save()
        return container
    }()
}
#endif
