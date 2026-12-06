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
                    LinearGradient(colors: [Color(red: 1, green: 0.30, blue: 0.27),
                                            Color(red: 0.85, green: 0.10, blue: 0.20)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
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
                Image(systemName: "mappin")
                    .font(.system(size: 26, weight: .bold))
                    .widgetAccentable()
            }
            .accessibilityLabel("Nouveau pin")
        case .accessoryRectangular:
            HStack(spacing: 8) {
                Image(systemName: "mappin.circle.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .widgetAccentable()
                VStack(alignment: .leading, spacing: 0) {
                    Text("Pinpinpin").font(.headline)
                    Text("Épingler ici").font(.caption)
                }
                Spacer(minLength: 0)
            }
        case .accessoryInline:
            Label("Épingler ici", systemImage: "mappin")
        default:
            VStack(spacing: 6) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 44, weight: .bold))
                Text("Pin !")
                    .font(.headline)
            }
            .foregroundStyle(.white)
        }
    }
}

#Preview(as: .accessoryCircular) {
    PinButtonWidget()
} timeline: {
    PinEntry(date: .now)
}
