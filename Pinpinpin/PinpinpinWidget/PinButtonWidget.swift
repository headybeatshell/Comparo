import SwiftUI
import WidgetKit

/// Le widget n'affiche rien de dynamique : c'est un simple bouton.
struct PinEntry: TimelineEntry {
    let date: Date
}

struct PinProvider: TimelineProvider {
    func placeholder(in context: Context) -> PinEntry { PinEntry(date: .now) }

    func getSnapshot(in context: Context, completion: @escaping (PinEntry) -> Void) {
        completion(PinEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PinEntry>) -> Void) {
        completion(Timeline(entries: [PinEntry(date: .now)], policy: .never))
    }
}

struct PinButtonWidget: Widget {
    let kind = WidgetKinds.button

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PinProvider()) { _ in
            PinButtonWidgetView()
        }
        .configurationDisplayName("Pin rapide")
        .description("Un bouton pour épingler votre position en un geste.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .systemSmall])
    }
}

struct PinButtonWidgetView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .widgetURL(PinLinks.newPin)
            .containerBackground(for: .widget) {
                if family == .systemSmall {
                    BrandColors.yellow
                } else {
                    Color.clear
                }
            }
    }

    /// Monochrome : le picto Pinpin (rond + pointe), lisible en petit, sans dépendre des couleurs.
    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                BrandPinMark(width: 34)
                    .widgetAccentable()
            }
            .accessibilityLabel("Épingler ici")
        case .accessoryRectangular:
            // Bouton (disque, rond et pointe découpés) + « Pin! ».
            HStack(spacing: 12) {
                BrandPinMark(width: 58, knockout: true)
                Text("Pin!")
                    .font(.system(size: 34, weight: .bold))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .widgetAccentable()
            .accessibilityElement()
            .accessibilityLabel("Épingler ici")
        case .accessoryInline:
            Label {
                Text("Épingler ici")
            } icon: {
                BrandSymbol.image()
            }
        default:
            VStack(spacing: 10) {
                BrandPinMark(width: 64)
                Text("Épingler ici")
                    .font(.headline)
            }
            .foregroundStyle(BrandColors.ink)
            .accessibilityElement(children: .combine)
        }
    }
}

/// Couleurs de la charte utilisables dans le widget (l'extension n'a pas accès au Theme de l'app).
enum BrandColors {
    static let yellow = Color(red: 0xFF / 255, green: 0xDE / 255, blue: 0x00 / 255)
    static let ink = Color(red: 0x29 / 255, green: 0x2B / 255, blue: 0x2D / 255)
}

/// Symbole iOS du picto Pinpin (dans Assets.xcassets du widget),
/// avec repli sur « mappin » si le symbole n'est pas disponible.
enum BrandSymbol {
    static func image(filled: Bool = false) -> Image {
        let name = filled ? "pin.brand.fill" : "pin.brand"
        if UIImage(named: name) != nil {
            return Image(name)
        }
        return Image(systemName: "mappin")
    }
}

#Preview(as: .accessoryCircular) {
    PinButtonWidget()
} timeline: {
    PinEntry(date: .now)
}
