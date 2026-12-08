import MapKit
import SwiftData
import SwiftUI

/// Ce qu'on peut sélectionner sur la carte : un pin ou une grappe de pins.
enum MapItemID: Hashable {
    case pin(UUID)
    case cluster(UUID)
}

/// Onglet « Carte » : tous les pins, filtrables par Pinlist, regroupés quand ils se chevauchent.
struct PinMapView: View {
    @Query(sort: \Pin.createdAt, order: .reverse) private var pins: [Pin]
    @Query(sort: \PinCategory.name) private var categories: [PinCategory]

    @State private var position: MapCameraPosition = .automatic
    @EnvironmentObject private var navigation: AppNavigation
    @State private var selection: MapItemID?
    @State private var visibleRect: MKMapRect?
    @State private var mapWidth: CGFloat = 390
    @State private var openedPin: Pin?
    @State private var locationManager = CLLocationManager()
    /// Ferme la carte plein écran (retour au board).
    var onClose: (() -> Void)?

    private var visiblePins: [Pin] {
        guard let filterID = navigation.mapFilterID else { return pins }
        return pins.filter { $0.category?.id == filterID }
    }

    private var selectedPin: Pin? {
        guard case .pin(let id) = selection else { return nil }
        return pins.first { $0.id == id }
    }

    /// Le pin sélectionné est toujours affiché seul, jamais dans une grappe.
    private var clusters: [PinCluster] {
        let selected = selectedPin
        var result = PinClustering.clusters(for: visiblePins.filter { $0.id != selected?.id },
                                            in: visibleRect, width: mapWidth)
        if let selected {
            result.append(PinCluster(id: selected.id, pins: [selected], coordinate: selected.coordinate))
        }
        return result
    }

    var body: some View {
        NavigationStack {
            map
                .overlay(alignment: .top) { topControls }
                .overlay(alignment: .bottom) { selectedCard }
                .animation(.spring(duration: 0.3), value: selection)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(item: $openedPin) { pin in
                    PinDetailView(pin: pin)
                }
        }
    }

    // MARK: - Carte

    private var map: some View {
        mapContent
            .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
            // Garde la mention « Plans » au-dessus de la carte de pin sélectionné.
            .safeAreaPadding(.bottom, 24)
            .onMapCameraChange(frequency: .onEnd) { context in
                visibleRect = context.rect
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { width in
                mapWidth = width
            }
            .onChange(of: selection) { _, newValue in
                handleSelection(newValue)
            }
            .onChange(of: navigation.mapFilterID) {
                selection = nil
                withAnimation { position = .automatic }
            }
    }

    private var mapContent: some View {
        Map(position: $position, selection: $selection) {
            UserAnnotation()
            ForEach(clusters) { cluster in
                annotation(for: cluster)
            }
        }
    }

    @MapContentBuilder
    private func annotation(for cluster: PinCluster) -> some MapContent {
        Annotation(cluster.title, coordinate: cluster.coordinate, anchor: cluster.anchor) {
            ClusterAnnotationView(cluster: cluster, isSelected: cluster.single?.id == selectedPin?.id)
        }
        .annotationTitles(.hidden)
        .tag(cluster.itemID)
    }

    private func handleSelection(_ item: MapItemID?) {
        guard case .cluster(let id) = item else { return }
        guard let cluster = clusters.first(where: { $0.id == id }) else { return }
        open(cluster)
    }

    /// Zoome sur une grappe ; si ses pins sont au même endroit, ouvre le premier.
    private func open(_ cluster: PinCluster) {
        var rect = MKMapRect.null
        for pin in cluster.pins {
            rect = rect.union(MKMapRect(origin: MKMapPoint(pin.coordinate), size: MKMapSize(width: 0, height: 0)))
        }
        let pointsPerMeter = MKMapPointsPerMeterAtLatitude(cluster.coordinate.latitude)
        if max(rect.size.width, rect.size.height) < pointsPerMeter * 20, let first = cluster.pins.first {
            selection = .pin(first.id)
            return
        }
        let side = max(rect.size.width, rect.size.height, pointsPerMeter * 150) * 1.6
        let target = MKMapRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)
        selection = nil
        withAnimation { position = .rect(target) }
    }

    // MARK: - Filtres et localisation

    private var topControls: some View {
        VStack(alignment: .trailing, spacing: Spacing.m) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.s) {
                    FilterPill(title: "Tous · \(pins.count)", dotHex: nil,
                               isSelected: navigation.mapFilterID == nil) {
                        navigation.mapFilterID = nil
                    }
                    ForEach(categories) { category in
                        FilterPill(title: category.name, dotHex: category.colorHex,
                                   isSelected: navigation.mapFilterID == category.id) {
                            toggleFilter(category)
                        }
                    }
                }
                .padding(.horizontal, Spacing.screen)
                .padding(.vertical, 4)
            }
            HStack {
                if let onClose {
                    RoundButton(systemImage: "xmark", accessibilityLabel: "Fermer la carte", action: onClose)
                        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                }
                Spacer()
                locateButton
            }
            .padding(.horizontal, Spacing.screen)
        }
        .padding(.top, Spacing.s)
        .background(alignment: .top) {
            // Fondu `paper` en haut pour la lisibilité.
            LinearGradient(colors: [Color.paper, Color.paper.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 180)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
    }

    private func toggleFilter(_ category: PinCategory) {
        navigation.mapFilterID = navigation.mapFilterID == category.id ? nil : category.id
    }

    private var locateButton: some View {
        Button {
            if locationManager.authorizationStatus == .notDetermined {
                locationManager.requestWhenInUseAuthorization()
            }
            withAnimation { position = .userLocation(fallback: position) }
        } label: {
            Image(systemName: "location")
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(.pinBlue)
                .frame(width: Spacing.tapTarget, height: Spacing.tapTarget)
                .background(.card, in: Circle())
                .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Me localiser")
    }

    // MARK: - Carte flottante du pin sélectionné

    @ViewBuilder
    private var selectedCard: some View {
        if let pin = selectedPin {
            MapPinCard(pin: pin, distance: DistanceText.from(locationManager.location, to: pin)) {
                openedPin = pin
            }
            .padding(.horizontal, 16)
            // Au-dessus de la barre d'onglets flottante.
            .padding(.bottom, 24)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// MARK: - Carte flottante

struct MapPinCard: View {
    let pin: Pin
    let distance: String?
    let onOpen: () -> Void

    private var details: String {
        var parts: [String] = [pin.category?.name ?? "À trier"]
        if let street = pin.street { parts.append(street) }
        if let distance { parts.append(distance) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 14) {
            PinTile(pin: pin, size: 52, soft: true)
            VStack(alignment: .leading, spacing: 2) {
                Text(pin.displayTitle)
                    .pinFont(.sheetTitle)
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                Text(details)
                    .pinFont(.subtitle)
                    .foregroundStyle(.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button(action: onOpen) {
                RoundIcon(systemImage: "arrow.right", style: .ink)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ouvrir la fiche")
        }
        .padding(14)
        .background(.card, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
        .contentShape(RoundedRectangle(cornerRadius: 26))
        .onTapGesture(perform: onOpen)
    }
}

// MARK: - Pastille de filtre

struct FilterPill: View {
    let title: String
    let dotHex: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.s) {
                if let dotHex {
                    Circle()
                        .fill(Color(hex: dotHex))
                        .frame(width: 22, height: 22)
                }
                Text(title)
                    .pinFont(.body)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color.card : Color.ink)
            .padding(.leading, dotHex == nil ? 16 : 9)
            .padding(.trailing, 16)
            .frame(height: 40)
            .background(isSelected ? Color.ink : Color.card, in: Capsule())
            .shadow(color: .black.opacity(0.06), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Regroupement

struct PinCluster: Identifiable {
    let id: UUID
    let pins: [Pin]
    let coordinate: CLLocationCoordinate2D

    /// Le pin, si la grappe n'en contient qu'un.
    var single: Pin? {
        pins.count == 1 ? pins.first : nil
    }

    var title: String {
        if let single { return single.displayTitle }
        return countLabel(pins.count, "pin")
    }

    /// Un pin est posé par la pointe de sa tige, une grappe par son centre.
    var anchor: UnitPoint {
        single == nil ? .center : .bottom
    }

    var itemID: MapItemID {
        if let single { return .pin(single.id) }
        return .cluster(id)
    }
}

/// Contenu d'une annotation : marqueur de pin (avec son nom s'il est sélectionné) ou grappe.
struct ClusterAnnotationView: View {
    let cluster: PinCluster
    let isSelected: Bool

    var body: some View {
        if let pin = cluster.single {
            PinMarker(colorHex: pin.colorHex, symbol: pin.symbol, isSelected: isSelected)
                .overlay(alignment: .bottom) {
                    if isSelected {
                        nameLabel(pin.displayTitle)
                            .offset(y: 34)
                    }
                }
        } else {
            ClusterMarker(count: cluster.pins.count)
        }
    }

    private func nameLabel(_ text: String) -> some View {
        Text(text)
            .pinFont(.subtitle)
            .fontWeight(.semibold)
            .foregroundStyle(.ink)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.card, in: Capsule())
            .fixedSize()
    }
}

enum PinClustering {
    /// Regroupe les pins dont les marqueurs se toucheraient à l'écran (`threshold` points).
    static func clusters(for pins: [Pin], in rect: MKMapRect?, width: CGFloat,
                         threshold: CGFloat = 44) -> [PinCluster] {
        guard let rect, rect.size.width > 0, width > 0 else {
            return pins.map { PinCluster(id: $0.id, pins: [$0], coordinate: $0.coordinate) }
        }
        // Points d'écran par point de carte.
        let scale = Double(width) / rect.size.width
        var groups: [(center: MKMapPoint, pins: [Pin])] = []

        for pin in pins {
            let point = MKMapPoint(pin.coordinate)
            let index = groups.firstIndex { group in
                let dx: Double = (group.center.x - point.x) * scale
                let dy: Double = (group.center.y - point.y) * scale
                return (dx * dx + dy * dy).squareRoot() < Double(threshold)
            }
            if let index {
                groups[index].pins.append(pin)
            } else {
                groups.append((point, [pin]))
            }
        }

        return groups.map { group in
            PinCluster(id: group.pins[0].id, pins: group.pins, coordinate: center(of: group.pins))
        }
    }

    private static func center(of pins: [Pin]) -> CLLocationCoordinate2D {
        if pins.count == 1 { return pins[0].coordinate }
        var latitude = 0.0
        var longitude = 0.0
        for pin in pins {
            latitude += pin.latitude
            longitude += pin.longitude
        }
        let count = Double(pins.count)
        return CLLocationCoordinate2D(latitude: latitude / count, longitude: longitude / count)
    }
}

#if DEBUG
#Preview("Carte") {
    PinMapView()
        .environmentObject(AppNavigation())
        .modelContainer(PreviewData.container)
}
#endif
