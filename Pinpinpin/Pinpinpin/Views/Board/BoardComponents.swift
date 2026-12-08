import CoreLocation
import ImageIO
import MapKit
import SwiftUI

// MARK: - Filtre du board

/// Ce que montre le board : tous les pins, ou ceux d'une Pinlist.
enum BoardFilter: Hashable {
    case all
    case pinlist(UUID)
}

// MARK: - Grille à hauteurs inégales

/// Grille « masonry » : chaque carte va dans la colonne la moins haute, dans l'ordre.
/// Une mise en page SwiftUI (et pas des colonnes séparées) : quand la liste change,
/// les cartes glissent vers leur nouvelle place au lieu de recharger l'écran.
struct MasonryLayout: Layout {
    var columns = 2
    var spacing: CGFloat = Board.gap

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 390
        let (_, height) = frames(width: width, subviews: subviews)
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (frames, _) = frames(width: bounds.width, subviews: subviews)
        for (index, frame) in frames.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                                  proposal: ProposedViewSize(width: frame.width, height: frame.height))
        }
    }

    private func frames(width: CGFloat, subviews: Subviews) -> ([CGRect], CGFloat) {
        let columnWidth = max(0, (width - spacing * CGFloat(columns - 1)) / CGFloat(columns))
        var heights = Array(repeating: CGFloat(0), count: columns)
        var frames: [CGRect] = []
        for subview in subviews {
            let column = heights.indices.min { heights[$0] < heights[$1] } ?? 0
            let size = subview.sizeThatFits(ProposedViewSize(width: columnWidth, height: nil))
            let y = heights[column] == 0 ? 0 : heights[column] + spacing
            frames.append(CGRect(x: CGFloat(column) * (columnWidth + spacing), y: y,
                                 width: columnWidth, height: size.height))
            heights[column] = y + size.height
        }
        return (frames, heights.max() ?? 0)
    }
}

// MARK: - Hasard stable (même pin = même résultat)

extension UUID {
    /// Nombre tiré de l'identifiant : varie d'un pin à l'autre, jamais pour un même pin.
    var stableSeed: UInt64 {
        withUnsafeBytes(of: uuid) { $0.loadUnaligned(as: UInt64.self) }
    }
}

struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: - Plan stylisé

/// Plan dessiné (des rues, pas de vraies données cartographiques), dans la couleur de la Pinlist.
/// Le tracé dépend du pin : il change d'un pin à l'autre mais reste le même pour un pin donné.
struct StylizedPlan: View {
    let colorHex: String
    let seed: UInt64

    var body: some View {
        Canvas { context, size in
            var rng = SeededGenerator(seed: seed)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: colorHex)))

            let diagonal = hypot(size.width, size.height)
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.rotate(by: .degrees(Double.random(in: -32 ... -12, using: &rng)))
            let half = diagonal / 2 + 20

            var streets = Path()
            for vertical in [true, false] {
                var offset = -half + CGFloat.random(in: 0...20, using: &rng)
                while offset < half {
                    if vertical {
                        streets.move(to: CGPoint(x: offset, y: -half))
                        streets.addLine(to: CGPoint(x: offset, y: half))
                    } else {
                        streets.move(to: CGPoint(x: -half, y: offset))
                        streets.addLine(to: CGPoint(x: half, y: offset))
                    }
                    offset += CGFloat.random(in: 22...38, using: &rng)
                }
            }
            context.stroke(streets, with: .color(.white.opacity(0.42)), lineWidth: 2.5)

            // Deux grands axes.
            var avenues = Path()
            let first = CGFloat.random(in: -half / 2 ... half / 2, using: &rng)
            avenues.move(to: CGPoint(x: first, y: -half))
            avenues.addLine(to: CGPoint(x: first, y: half))
            let second = CGFloat.random(in: -half / 2 ... half / 2, using: &rng)
            avenues.move(to: CGPoint(x: -half, y: second))
            avenues.addLine(to: CGPoint(x: half, y: second))
            context.stroke(avenues, with: .color(.white.opacity(0.55)), lineWidth: 9)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Images du board (photos réduites, en mémoire)

/// Les photos sont stockées en 1 600 px : on en tire une version de 600 px pour la grille,
/// une fois, hors du fil principal, gardée en mémoire.
enum BoardImageCache {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 300
        return cache
    }()

    /// Clé tirée de la vignette (légère) : lire `photoData` chargerait la photo entière.
    static func key(for pin: Pin) -> NSString {
        "\(pin.id.uuidString)-\(pin.thumbnailData?.count ?? 0)" as NSString
    }

    static func cached(for pin: Pin) -> UIImage? {
        cache.object(forKey: key(for: pin))
    }

    /// Lit la photo sur le fil principal (SwiftData), la réduit à côté.
    @MainActor
    static func load(for pin: Pin) async -> UIImage? {
        let key = key(for: pin)
        if let image = cache.object(forKey: key) { return image }
        guard let data = pin.photoData else { return nil }
        let image = await Task.detached(priority: .userInitiated) {
            BoardImageCache.downsample(data, maxPixelSize: 600)
        }.value
        if let image { cache.setObject(image, forKey: key) }
        return image
    }

    private static func downsample(_ data: Data, maxPixelSize: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
}

// MARK: - Pastille

/// Pastille blanche des cartes : un point de la couleur de la Pinlist et un texte.
struct BoardPill: View {
    let dotHex: String
    let text: String
    /// Sans fond blanc (carte « note », déjà blanche).
    var plain = false

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Color(hex: dotHex))
                .frame(width: 8, height: 8)
            Text(text)
                .pinFont(.pill)
                .foregroundStyle(.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, plain ? 0 : 10)
        .frame(minHeight: 26)
        .background(plain ? Color.clear : Color.white, in: Capsule())
    }
}

// MARK: - Carte d'un pin

/// Une carte du board. Trois sortes (pour l'instant) :
/// la photo du pin, sa note sur fond blanc, ou un plan stylisé avec le nom en grand.
struct BoardPinCard: View {
    let pin: Pin
    /// « 240 m », si la position est connue.
    let distance: String?

    private enum Kind { case photo, note, plan }

    private var kind: Kind {
        // La vignette suffit à savoir s'il y a une photo (elles sont enregistrées ensemble).
        if pin.thumbnailData != nil { return .photo }
        if !pin.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .note }
        return .plan
    }

    /// Hauteurs variées pour le rythme de la grille, stables pour un même pin.
    private var photoRatio: CGFloat {
        [1.0, 1.18, 1.36][Int(pin.id.stableSeed % 3)]
    }

    var body: some View {
        Group {
            switch kind {
            case .photo: photoCard
            case .note: noteCard
            case .plan: planCard
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Board.radius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Board.radius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(.isButton)
    }

    private var accessibilityText: String {
        var parts = [pin.displayTitle, pin.category?.name ?? "À trier"]
        if let distance { parts.append(distance) }
        if kind == .note { parts.append(pin.note) }
        return parts.joined(separator: ", ")
    }

    // Photo

    private var photoCard: some View {
        Color.clear
            .aspectRatio(1 / photoRatio, contentMode: .fit)
            .overlay { BoardPhoto(pin: pin) }
            .overlay(alignment: .bottomLeading) {
                BoardPill(dotHex: pin.colorHex, text: pin.displayTitle)
                    .padding(10)
            }
    }

    // Note

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            Text(pin.note)
                .pinFont(.noteCard)
                .foregroundStyle(.ink)
                .lineLimit(7)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            BoardPill(dotHex: pin.colorHex, text: pin.displayTitle, plain: true)
        }
        .padding(16)
        .frame(minHeight: 160)
        .background(.white)
    }

    // Plan

    private var planCard: some View {
        let foreground = pin.category == nil ? Color.ink : PinlistPalette.foreground(on: pin.colorHex)
        return Color.clear
            .aspectRatio(1 / 1.12, contentMode: .fit)
            .overlay {
                StylizedPlan(colorHex: pin.category == nil ? "#DCDEE6" : pin.colorHex, seed: pin.id.stableSeed)
            }
            .overlay(alignment: .center) {
                BrandPinMark(width: 46)
                    .foregroundStyle(Color.ink)
                    .offset(y: -28)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text(pin.displayTitle)
                        .pinFont(.cardName)
                        .foregroundStyle(foreground)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    if let pillText = distance ?? pin.city {
                        BoardPill(dotHex: pin.colorHex, text: pillText)
                    }
                }
                .padding(10)
                .padding(.leading, 4)
            }
    }
}

/// Photo d'un pin dans une carte : la vignette tout de suite, la version nette dès qu'elle est prête.
struct BoardPhoto: View {
    let pin: Pin
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image = image ?? BoardImageCache.cached(for: pin) ?? thumbnail {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Color(hex: pin.colorHex)
            }
        }
        .task(id: BoardImageCache.key(for: pin)) {
            image = await BoardImageCache.load(for: pin)
        }
    }

    private var thumbnail: UIImage? {
        pin.thumbnailData.flatMap(UIImage.init(data:))
    }
}

// MARK: - Carte « à trier »

struct ToSortCard: View {
    let count: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.m) {
            Text("\(count)")
                .font(.system(size: 46, weight: .medium))
                .foregroundStyle(.pinYellow)
            Text("à trier")
                .pinFont(.bodyStrong)
                .foregroundStyle(.white)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, minHeight: 108, alignment: .leading)
        .background(.ink, in: RoundedRectangle(cornerRadius: Board.radius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(countLabel(count, "pin")) à trier")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Picto bicolore (onglet sélectionné)

struct TwoToneMark: View {
    let circle: Color
    let wedge: Color
    var width: CGFloat = 30

    var body: some View {
        ZStack {
            PinpinMarkShape(part: .circle).fill(circle)
            PinpinMarkShape(part: .wedge).fill(wedge)
        }
        .frame(width: width, height: width / PinpinMarkShape.aspectRatio)
        .accessibilityHidden(true)
    }
}

// MARK: - Bandeau carte d'une Pinlist

/// Vrai plan (Apple Plans, mention conservée) avec les pins de la Pinlist.
/// Plan stylisé tant que la Pinlist est vide.
struct PinlistBanner: View {
    let category: PinCategory
    let pins: [Pin]
    let onTap: () -> Void

    var body: some View {
        Group {
            if pins.isEmpty {
                StylizedPlan(colorHex: category.colorHex, seed: category.id.stableSeed)
            } else {
                Map(initialPosition: .automatic, interactionModes: []) {
                    ForEach(pins) { pin in
                        Annotation(pin.displayTitle, coordinate: pin.coordinate) {
                            Circle()
                                .fill(Color.ink)
                                .frame(width: 18, height: 18)
                                .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                        }
                        .annotationTitles(.hidden)
                    }
                }
                .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
                .id(pins.map(\.id))
            }
        }
        .frame(height: 140)
        .clipShape(RoundedRectangle(cornerRadius: Board.radius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Board.radius, style: .continuous))
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Carte de la Pinlist \(category.name)")
        .accessibilityHint("Ouvre la carte")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Position pour les distances

/// Position approximative (à 100 m près) pour afficher les distances sur le board.
/// Ne demande jamais l'autorisation toute seule.
@MainActor
final class BoardLocation: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var location: CLLocation?
    @Published private(set) var status: CLAuthorizationStatus

    private let manager: CLLocationManager

    override init() {
        let manager = CLLocationManager()
        self.manager = manager
        status = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.distanceFilter = 50
    }

    var isAuthorized: Bool {
        status == .authorizedWhenInUse || status == .authorizedAlways
    }

    func start() {
        if isAuthorized { manager.startUpdatingLocation() }
    }

    func stop() {
        manager.stopUpdatingLocation()
    }

    func requestAccess() {
        if status == .notDetermined { manager.requestWhenInUseAuthorization() }
    }

    func distance(to pin: Pin) -> CLLocationDistance? {
        location?.distance(from: CLLocation(latitude: pin.latitude, longitude: pin.longitude))
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        Task { @MainActor in self.location = last }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.status = status
            self.start()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
