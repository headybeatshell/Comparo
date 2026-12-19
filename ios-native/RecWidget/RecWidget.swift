import SwiftUI
import WidgetKit

/// "Rec" widget: one touch opens Studio Buddy on Rec and starts recording (studiobuddy://rec).
/// Home Screen (small) and Lock Screen (round, or one line above the clock).

private let recURL = URL(string: "studiobuddy://rec")!
private let coral = Color(red: 0xe0 / 255, green: 0x60 / 255, blue: 0x4f / 255)
private let ink = Color(red: 0xef / 255, green: 0xeb / 255, blue: 0xe6 / 255)

struct RecEntry: TimelineEntry {
    let date: Date
}

/// Nothing changes over time: a single entry, never refreshed.
struct RecProvider: TimelineProvider {
    func placeholder(in context: Context) -> RecEntry { RecEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (RecEntry) -> Void) { completion(RecEntry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<RecEntry>) -> Void) {
        completion(Timeline(entries: [RecEntry(date: .now)], policy: .never))
    }
}

struct RecWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: RecEntry

    var body: some View {
        content
            .widgetURL(recURL)
            .containerBackground(for: .widget) { Color.black }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Circle().strokeBorder(lineWidth: 2.5).padding(6)
                Circle().padding(15)
            }
            .accessibilityLabel(Text("Enregistrer une idée"))
        case .accessoryInline:
            Label("Rec", systemImage: "record.circle")
        default:
            GeometryReader { g in
                let d = min(g.size.width, g.size.height) * 0.62
                VStack(spacing: 10) {
                    ZStack {
                        Circle().fill(coral)
                            .shadow(color: coral.opacity(0.45), radius: d * 0.16)
                        Text("Rec")
                            .font(.system(size: d * 0.24, weight: .regular))
                            .foregroundStyle(.white)
                    }
                    .frame(width: d, height: d)
                    Text("STUDIO BUDDY")
                        .font(.system(size: 9, weight: .regular, design: .monospaced))
                        .tracking(1.6)
                        .foregroundStyle(ink.opacity(0.55))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Enregistrer une idée"))
        }
    }
}

struct RecWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RecWidget", provider: RecProvider()) { entry in
            RecWidgetView(entry: entry)
        }
        .configurationDisplayName("Rec")
        .description("Enregistrez une idée en un geste.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryInline])
    }
}

@main
struct RecWidgetBundle: WidgetBundle {
    var body: some Widget {
        RecWidget()
    }
}
