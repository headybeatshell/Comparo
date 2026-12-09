import CoreLocation
import SwiftUI
import WidgetKit

/// Widget de l'écran verrouillé « À 60 mètres · Gotham Studio » : le pin à rappel le plus proche.
/// Les pins viennent de l'app (App Group) ; la distance est recalculée avec la position du widget si iOS la donne.
struct NearbyEntry: TimelineEntry {
    let date: Date
    let name: String?
    let pinID: UUID?
    let meters: CLLocationDistance?
    let hasReminders: Bool
}

struct NearbyProvider: TimelineProvider {
    func placeholder(in context: Context) -> NearbyEntry {
        NearbyEntry(date: .now, name: "Gotham Studio", pinID: nil, meters: 60, hasReminders: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (NearbyEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NearbyEntry>) -> Void) {
        completion(Timeline(entries: [entry()], policy: .after(.now.addingTimeInterval(15 * 60))))
    }

    private func entry() -> NearbyEntry {
        guard let snapshot = NearbySnapshot.load() else {
            return NearbyEntry(date: .now, name: nil, pinID: nil, meters: nil, hasReminders: false)
        }
        let manager = CLLocationManager()
        let here = (manager.isAuthorizedForWidgetUpdates ? manager.location : nil)
            ?? both(snapshot.latitude, snapshot.longitude).map { CLLocation(latitude: $0.0, longitude: $0.1) }
        guard let here else {
            let first = snapshot.places.first
            return NearbyEntry(date: .now, name: first?.name, pinID: first?.id, meters: nil,
                               hasReminders: snapshot.hasReminders)
        }
        let nearest = snapshot.places
            .map { ($0, here.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude))) }
            .min { $0.1 < $1.1 }
        return NearbyEntry(date: .now, name: nearest?.0.name, pinID: nearest?.0.id, meters: nearest?.1,
                           hasReminders: snapshot.hasReminders)
    }
}

/// Les deux valeurs, si elles sont là.
private func both<A, B>(_ a: A?, _ b: B?) -> (A, B)? {
    guard let a, let b else { return nil }
    return (a, b)
}

struct NearbyPinWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.nearby, provider: NearbyProvider()) { entry in
            NearbyPinWidgetView(entry: entry)
        }
        .configurationDisplayName("Pin le plus proche")
        .description("Le pin le plus proche parmi vos Pinlists avec rappel.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline])
    }
}

struct NearbyPinWidgetView: View {
    let entry: NearbyEntry
    @Environment(\.widgetFamily) private var family

    private var distanceText: String? {
        guard let meters = entry.meters else { return nil }
        if meters < 1000 {
            let rounded = max(10, Int((meters / 10).rounded()) * 10)
            return "À \(rounded) mètres"
        }
        let km = (meters / 1000).formatted(.number.precision(.fractionLength(1)))
        return "À \(km) km"
    }

    private var lines: (top: String, bottom: String) {
        guard entry.hasReminders else { return ("Rappels", "Active une cloche") }
        guard let name = entry.name else { return ("Rappels", "Aucun pin couvert") }
        return (distanceText ?? "Près d'ici", name)
    }

    var body: some View {
        content
            .widgetURL(entry.pinID.map(PinLinks.pin) ?? URL(string: "\(PinLinks.scheme)://")!)
            .containerBackground(for: .widget) { Color.clear }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryInline:
            Text("\(lines.top) · \(lines.bottom)")
        default:
            ZStack(alignment: .leading) {
                AccessoryWidgetBackground()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 0) {
                    Text(lines.top)
                        .font(.system(size: 14, weight: .medium))
                        .lineLimit(1)
                    Text(lines.bottom)
                        .font(.system(size: 17, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .widgetAccentable()
                }
                .padding(.horizontal, 10)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
