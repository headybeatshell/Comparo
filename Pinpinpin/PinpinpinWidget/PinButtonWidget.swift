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
                    BrandColors.red
                } else {
                    Color.clear
                }
            }
    }

    /// Monochrome : l'épingle du logo (rond + tige), lisible en petit, sans dépendre des couleurs.
    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                BrandPinMark(height: 26)
                    .widgetAccentable()
            }
            .accessibilityLabel("Épingler ici")
        case .accessoryRectangular:
            HStack(spacing: 10) {
                BrandPinMark(height: 30)
                    .widgetAccentable()
                Text("Épingler ici")
                    .font(.headline)
                    .widgetAccentable()
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
        case .accessoryInline:
            Label {
                Text("Épingler ici")
            } icon: {
                BrandSymbol.image()
            }
        default:
            VStack(spacing: 10) {
                BrandPinMark(height: 46)
                Text("Épingler ici")
                    .font(.headline)
            }
            .foregroundStyle(.white)
            .accessibilityElement(children: .combine)
        }
    }
}

/// Couleurs de la charte utilisables dans le widget (l'extension n'a pas accès au Theme de l'app).
enum BrandColors {
    static let red = Color(red: 0xE3 / 255, green: 0x06 / 255, blue: 0x13 / 255)
    static let ink = Color(red: 0x23 / 255, green: 0x23 / 255, blue: 0x23 / 255)
}

/// Symbole iOS de l'épingle Pinpinpin (dans Assets.xcassets du widget),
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
