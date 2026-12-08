import CoreLocation
import SwiftUI

/// « Près de moi » : le board reclassé par distance, en trois sections.
/// Le plus proche prend toute la largeur, puis deux colonnes, puis trois pour les lointains.
struct NearMeBoard: View {
    let pins: [Pin]
    let location: CLLocation
    let onOpen: (Pin) -> Void

    private struct Section: Identifiable {
        let id: String
        let title: String
        let pins: [Pin]
        /// Deux colonnes, ou trois pour les lointains.
        let columns: Int
    }

    private func distance(to pin: Pin) -> CLLocationDistance {
        location.distance(from: CLLocation(latitude: pin.latitude, longitude: pin.longitude))
    }

    private var sorted: [Pin] {
        pins.sorted { distance(to: $0) < distance(to: $1) }
    }

    private var sections: [Section] {
        let all = sorted
        let close = all.filter { distance(to: $0) < 500 }
        let walk = all.filter { (500..<1500).contains(distance(to: $0)) }
        let far = all.filter { distance(to: $0) >= 1500 }
        return [
            Section(id: "close", title: "À deux pas", pins: close, columns: 2),
            Section(id: "walk", title: "À pied", pins: walk, columns: 2),
            Section(id: "far", title: "Plus loin", pins: far, columns: 3),
        ]
        .filter { !$0.pins.isEmpty }
    }

    var body: some View {
        let sections = sections
        let nearestID = sections.first?.pins.first?.id
        VStack(alignment: .leading, spacing: Spacing.xl) {
            ForEach(sections) { section in
                VStack(alignment: .leading, spacing: Board.gap) {
                    Text(section.title)
                        .pinFont(.bodyStrong)
                        .foregroundStyle(.ink)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.leading, 2)
                    // Le plus proche de tous, en pleine largeur, en tête de la première section.
                    let rest = section.pins.filter { $0.id != nearestID }
                    if let nearest = section.pins.first, nearest.id == nearestID {
                        card(nearest, mode: .hero)
                    }
                    if !rest.isEmpty {
                        MasonryLayout(columns: section.columns, spacing: Board.gap) {
                            ForEach(rest) { pin in
                                card(pin, mode: section.columns == 3 ? .compact : .near)
                            }
                        }
                    }
                }
            }
        }
    }

    private func card(_ pin: Pin, mode: BoardCardMode) -> some View {
        Button {
            onOpen(pin)
        } label: {
            BoardPinCard(pin: pin, distance: DistanceText.from(location, to: pin), mode: mode)
        }
        .buttonStyle(BoardCardButtonStyle())
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }
}

/// Position indisponible pour « Près de moi » : pourquoi, et le chemin vers les Réglages.
struct NearMeLocationOff: View {
    let onOpenSettings: () -> Void
    let onBack: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Image(systemName: "location.slash")
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(.ink)
                .accessibilityHidden(true)
            Text("Pinpin ne connaît pas votre position.")
                .pinFont(.cardName)
                .foregroundStyle(.ink)
            Text("Pour classer vos pins du plus proche au plus lointain, autorisez la position dans Réglages › Pinpin › Position, « Lorsque l'app est active ».")
                .pinFont(.boardBody)
                .foregroundStyle(.muted)
            HStack(spacing: Spacing.s) {
                Button(action: onOpenSettings) {
                    Text("Ouvrir les Réglages")
                        .pinFont(.bodyStrong)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 50)
                        .background(.ink, in: Capsule())
                }
                .buttonStyle(.plain)
                Button(action: onBack) {
                    Text("Revenir au board")
                        .pinFont(.bodyStrong)
                        .foregroundStyle(.ink)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 50)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, Spacing.xs)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: Board.radius, style: .continuous))
    }
}
