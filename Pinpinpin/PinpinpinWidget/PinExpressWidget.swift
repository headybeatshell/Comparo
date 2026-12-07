import AppIntents
import SwiftUI
import WidgetKit

/// Widget « Pin express » (essai) : un toucher épingle dans « À trier », sans ouvrir l'app.
struct PinExpressWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.express, provider: PinProvider()) { _ in
            PinExpressWidgetView()
        }
        .configurationDisplayName("Pin express (essai)")
        .description("Un toucher épingle l'endroit où vous êtes dans « À trier », sans ouvrir l'app. À activer dans Pinpin › Mon profil.")
        .supportedFamilies([.accessoryCircular, .systemSmall])
    }
}

struct PinExpressWidgetView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Button(intent: QuickSaveIntent()) {
            content
        }
        .buttonStyle(.plain)
        .containerBackground(for: .widget) {
            if family == .systemSmall {
                BrandColors.ink
            } else {
                Color.clear
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                BrandPinMark(width: 40, knockout: true)
                    .widgetAccentable()
            }
            .accessibilityLabel("Pin express")
        default:
            VStack(spacing: 10) {
                BrandPinMark(width: 64, knockout: true)
                    .foregroundStyle(BrandColors.yellow)
                Text("Pin express")
                    .font(.headline)
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .combine)
        }
    }
}
