import MapKit
import SwiftUI

/// La carte du board : chaque pin est une petite carte carrée avec son image.
/// En bas, les mêmes lieux défilent du plus proche au plus lointain.
struct BoardMapView: View {
    let pins: [Pin]
    let location: CLLocation?
    /// Incrémenté par le bouton « près de moi » : recentre sur la position.
    let recenterRequest: Int
    /// Pin à sélectionner et centrer à l'ouverture (« Y aller » d'un rappel).
    var focusPinID: UUID? = nil
    let onOpen: (Pin) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position: MapCameraPosition = .automatic
    @State private var selectedID: UUID?
    @State private var visibleRect: MKMapRect?
    @State private var mapWidth: CGFloat = 390

    /// Hauteur réservée en bas : bande des lieux + boutons flottants.
    private let bottomInset: CGFloat = 300

    private var sortedPins: [Pin] {
        guard let location else { return pins }
        return pins.sorted {
            location.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude))
                < location.distance(from: CLLocation(latitude: $1.latitude, longitude: $1.longitude))
        }
    }

    private var selectedPin: Pin? {
        pins.first { $0.id == selectedID }
    }

    /// Les cartes qui se chevaucheraient sont regroupées ; le pin sélectionné reste toujours seul.
    private var clusters: [PinCluster] {
        var result = PinClustering.clusters(for: pins.filter { $0.id != selectedID },
                                            in: visibleRect, width: mapWidth, threshold: 52)
        if let selectedPin {
            result.append(PinCluster(id: selectedPin.id, pins: [selectedPin], coordinate: selectedPin.coordinate))
        }
        return result
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            map
            carousel
                .padding(.bottom, Spacing.tabBarClearance)
        }
        .onChange(of: pins.map(\.id)) {
            if let focused = pins.first(where: { $0.id == focusPinID }) {
                select(focused)
                return
            }
            selectedID = nil
            animate { position = .automatic }
        }
        .task(id: focusPinID) {
            if let focused = pins.first(where: { $0.id == focusPinID }) { select(focused) }
        }
        .onChange(of: recenterRequest) {
            animate { position = .userLocation(fallback: .automatic) }
        }
    }

    // MARK: Carte

    private var map: some View {
        Map(position: $position) {
            UserAnnotation()
            ForEach(clusters) { cluster in
                Annotation(cluster.pins.first?.displayTitle ?? "", coordinate: cluster.coordinate) {
                    annotation(for: cluster)
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        // La mention Plans reste visible, au-dessus de la bande des lieux.
        .safeAreaPadding(.bottom, bottomInset)
        .onMapCameraChange(frequency: .onEnd) { context in
            visibleRect = context.rect
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            mapWidth = width
        }
    }

    @ViewBuilder
    private func annotation(for cluster: PinCluster) -> some View {
        if cluster.pins.count == 1, let pin = cluster.pins.first {
            let isSelected = pin.id == selectedID
            Button {
                select(pin)
            } label: {
                MapPinSquare(pin: pin, size: isSelected ? 76 : 48)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(pin.displayTitle)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        } else {
            Button {
                zoom(to: cluster)
            } label: {
                Text("\(cluster.pins.count)")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(.ink, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(.white, lineWidth: 3)
                    }
                    .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(countLabel(cluster.pins.count, "pin")) ici. Toucher pour zoomer.")
        }
    }

    // MARK: Bande des lieux

    private var carousel: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Board.gap) {
                    ForEach(sortedPins) { pin in
                        Button {
                            if selectedID == pin.id { onOpen(pin) } else { select(pin) }
                        } label: {
                            MapPlaceCard(pin: pin, distance: DistanceText.from(location, to: pin),
                                         isSelected: selectedID == pin.id)
                        }
                        .buttonStyle(BoardCardButtonStyle())
                        .id(pin.id)
                    }
                }
                .padding(.horizontal, Board.margin)
            }
            .onChange(of: selectedID) { _, id in
                guard let id else { return }
                animate { proxy.scrollTo(id, anchor: .leading) }
            }
        }
        .frame(height: 190)
    }

    // MARK: Actions

    private func select(_ pin: Pin) {
        selectedID = pin.id
        let region = MKCoordinateRegion(center: pin.coordinate, latitudinalMeters: 900, longitudinalMeters: 900)
        animate { position = .region(region) }
    }

    private func zoom(to cluster: PinCluster) {
        let points = cluster.pins.map { MKMapPoint($0.coordinate) }
        let rect = points.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: $1, size: MKMapSize(width: 0, height: 0))) }
        let side = max(rect.size.width, rect.size.height, 200) * 1.8
        animate { position = .rect(MKMapRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)) }
    }

    private func animate(_ change: () -> Void) {
        if reduceMotion { change() } else { withAnimation(.spring(duration: 0.45)) { change() } }
    }
}

/// Petite carte carrée d'un pin sur la carte.
struct MapPinSquare: View {
    let pin: Pin
    var size: CGFloat = 48

    var body: some View {
        PinImageView(pin: pin, image: pin.image, small: true)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .strokeBorder(.white, lineWidth: 3)
            }
            .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
            .animation(.spring(duration: 0.3), value: size)
    }
}

/// Carte d'un lieu dans la bande du bas : image, nom, distance.
struct MapPlaceCard: View {
    let pin: Pin
    let distance: String?
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PinImageView(pin: pin, image: pin.image, small: true)
                .frame(width: 138, height: 138)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(isSelected ? Color.ink : Color.clear, lineWidth: 3)
                }
            Text(pin.displayTitle)
                .pinFont(.bodyStrong)
                .foregroundStyle(.ink)
                .lineLimit(1)
                .padding(.top, 4)
            if let distance {
                Text(distance)
                    .pinFont(.secondary)
                    .foregroundStyle(.muted)
            }
        }
        .frame(width: 138, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([pin.displayTitle, distance].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint(isSelected ? "Ouvre la fiche" : "Montre le lieu sur la carte")
        .accessibilityAddTraits(.isButton)
    }
}
