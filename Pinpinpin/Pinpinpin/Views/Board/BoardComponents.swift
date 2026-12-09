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

/// Plan dessiné (des rues, pas de vraies données cartographiques), dans la couleur de la Pinlist,
/// comme sur la maquette : rues claires en pâtés irréguliers, quelques pâtés plus foncés autour
/// du picto, et un dégradé qui efface le plan en bas (sous le nom).
/// Le tracé dépend du pin : il change d'un pin à l'autre mais reste le même pour un pin donné.
struct StylizedPlan: View {
    let colorHex: String
    let seed: UInt64
    /// Position du picto (les pâtés foncés l'entourent).
    var focus = UnitPoint(x: 0.5, y: 0.38)
    /// Dégradé vers la couleur unie en bas, pour poser le nom et la pastille.
    var fadesBottom = true

    var body: some View {
        let base = Color(hex: colorHex)
        Canvas { context, size in
            Self.draw(in: &context, size: size, hex: colorHex, seed: seed, focus: focus)
        }
        .overlay {
            if fadesBottom {
                LinearGradient(stops: [
                    .init(color: base.opacity(0), location: 0.45),
                    .init(color: base, location: 0.8),
                ], startPoint: .top, endPoint: .bottom)
            }
        }
        .accessibilityHidden(true)
    }

    /// Couleur de base mélangée vers le blanc (`toward` 1) ou le noir (`toward` 0).
    private static func shade(_ hex: String, toward target: Double, amount: Double) -> Color {
        let (r, g, b) = Color.components(hex: hex)
        func mix(_ value: Double) -> Double { value + (target - value) * amount }
        return Color(red: mix(r), green: mix(g), blue: mix(b))
    }

    private static func draw(in context: inout GraphicsContext, size: CGSize, hex: String,
                             seed: UInt64, focus: UnitPoint) {
        var rng = SeededGenerator(seed: seed)
        func random(_ range: ClosedRange<CGFloat>) -> CGFloat { CGFloat.random(in: range, using: &rng) }

        let w = size.width, h = size.height
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: hex)))

        // Quadrillage de rues autour du picto : tourné et cisaillé, écarts irréguliers.
        var grid = context
        grid.translateBy(x: w * focus.x, y: h * focus.y)
        grid.rotate(by: .radians(Double(random(-0.45 ... -0.2))))
        grid.concatenate(CGAffineTransform(a: 1, b: 0, c: random(-0.3 ... 0.3), d: 1, tx: 0, ty: 0))
        let reach = hypot(w, h) * 1.2

        func lines() -> [CGFloat] {
            var after: [CGFloat] = []
            var p = random(8 ... 18)
            while p < reach { after.append(p); p += random(24 ... 40) }
            var before: [CGFloat] = []
            var n = -random(10 ... 20)
            while n > -reach { before.append(n); n -= random(24 ... 40) }
            return before.reversed() + after
        }
        let xs = lines(), ys = lines()
        // Le picto est au point (0, 0) : il tombe dans la case (ix, iy).
        let ix = (xs.firstIndex { $0 > 0 } ?? 1) - 1
        let iy = (ys.firstIndex { $0 > 0 } ?? 1) - 1

        // Pâtés plus foncés autour du picto.
        var blocks = Path()
        for (dx, dy) in [(0, -1), (1, -1), (1, 0), (0, -2), (1, -2), (2, -1)] where random(0 ... 1) < 0.7 {
            let i = ix + dx, j = iy + dy
            guard xs.indices.contains(i), xs.indices.contains(i + 1),
                  ys.indices.contains(j), ys.indices.contains(j + 1) else { continue }
            blocks.addRect(CGRect(x: xs[i], y: ys[j], width: xs[i + 1] - xs[i], height: ys[j + 1] - ys[j]))
        }
        grid.fill(blocks, with: .color(shade(hex, toward: 0, amount: 0.075)))

        // Rues, et petites rues qui coupent certains pâtés.
        var streets = Path()
        for x in xs { streets.move(to: CGPoint(x: x, y: -reach)); streets.addLine(to: CGPoint(x: x, y: reach)) }
        for y in ys { streets.move(to: CGPoint(x: -reach, y: y)); streets.addLine(to: CGPoint(x: reach, y: y)) }
        var lanes = Path()
        for i in 0 ..< max(xs.count - 1, 0) {
            for j in 0 ..< max(ys.count - 1, 0) where random(0 ... 1) < 0.22 {
                if random(0 ... 1) < 0.5 {
                    let x = random(xs[i] ... xs[i + 1])
                    lanes.move(to: CGPoint(x: x, y: ys[j])); lanes.addLine(to: CGPoint(x: x, y: ys[j + 1]))
                } else {
                    let y = random(ys[j] ... ys[j + 1])
                    lanes.move(to: CGPoint(x: xs[i], y: y)); lanes.addLine(to: CGPoint(x: xs[i + 1], y: y))
                }
            }
        }
        let streetColor = shade(hex, toward: 1, amount: 0.45)
        grid.stroke(streets, with: .color(streetColor), lineWidth: 2.5)
        grid.stroke(lanes, with: .color(streetColor), lineWidth: 1.5)

        // Deux grands axes.
        var avenues = Path()
        let ax = ix + 2 + Int(random(0 ... 1.99)), ay = iy + 2 + Int(random(0 ... 1.99))
        if xs.indices.contains(ax) {
            avenues.move(to: CGPoint(x: xs[ax], y: -reach)); avenues.addLine(to: CGPoint(x: xs[ax], y: reach))
        }
        if ys.indices.contains(ay) {
            avenues.move(to: CGPoint(x: -reach, y: ys[ay])); avenues.addLine(to: CGPoint(x: reach, y: ys[ay]))
        }
        grid.stroke(avenues, with: .color(shade(hex, toward: 1, amount: 0.4)), lineWidth: 7)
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
    /// Précision après le nom, en maigre (« 60 m »).
    var detail: String?

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Color(hex: dotHex))
                .frame(width: 8, height: 8)
            Text(text)
                .pinFont(.pill)
                .foregroundStyle(.ink)
                .lineLimit(1)
            if let detail {
                Text(detail)
                    .pinFont(.pill)
                    .fontWeight(.regular)
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
        }
        .padding(.horizontal, plain ? 0 : 10)
        .frame(minHeight: 26)
        .background(plain ? Color.clear : Color.white, in: Capsule())
    }
}

// MARK: - Carte d'un pin

/// Une carte du board : l'image du pin (photo, illustration ou oiseau) avec la pastille,
/// sa note sur fond blanc, ou un plan stylisé avec le nom en grand.
/// Présentation d'une carte : board habituel, ou « Près de moi » (la pastille donne la distance).
enum BoardCardMode {
    /// Board : la pastille porte le nom.
    case board
    /// Près de moi, deux colonnes : la pastille porte la distance.
    case near
    /// Près de moi, le plus proche en pleine largeur : nom et distance.
    case hero
    /// Près de moi, trois colonnes pour les lointains : image carrée et distance.
    case compact
}

struct BoardPinCard: View {
    let pin: Pin
    /// « 240 m », si la position est connue.
    let distance: String?
    var mode: BoardCardMode = .board

    private enum Kind: Equatable { case picture, note, plan(String) }

    /// Une note s'affiche en carte « note » tant que le pin n'a ni photo ni image choisie à la main.
    /// En grand (le plus proche) et en petit (les lointains), toujours l'image.
    private var kind: Kind {
        if mode == .hero || mode == .compact { return .picture }
        if !pin.hasPhoto, pin.imageChoice == nil,
           !pin.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .note
        }
        if case .plan(let hex) = pin.image { return .plan(hex) }
        return .picture
    }

    /// Hauteurs variées pour le rythme de la grille, stables pour un même pin.
    private var photoRatio: CGFloat {
        switch mode {
        case .hero: 0.7
        case .compact: 1.0
        case .board, .near: [1.0, 1.18, 1.36][Int(pin.id.stableSeed % 3)]
        }
    }

    var body: some View {
        Group {
            switch kind {
            case .picture: photoCard
            case .note: noteCard
            case .plan(let hex): planCard(hex)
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
            .overlay { PinImageView(pin: pin, image: pin.image, small: mode != .hero) }
            .overlay(alignment: .bottomLeading) {
                photoPill
                    .padding(mode == .compact ? 8 : 10)
            }
    }

    @ViewBuilder
    private var photoPill: some View {
        switch mode {
        case .board:
            BoardPill(dotHex: pin.colorHex, text: pin.displayTitle)
        case .hero:
            BoardPill(dotHex: pin.colorHex, text: pin.displayTitle, detail: distance)
        case .near, .compact:
            BoardPill(dotHex: pin.colorHex, text: distance ?? pin.displayTitle)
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
            BoardPill(dotHex: pin.colorHex, text: pin.displayTitle, plain: true,
                      detail: mode == .board ? nil : distance)
        }
        .padding(16)
        .frame(minHeight: 160)
        .background(.white)
    }

    // Plan

    private static let planFocus = UnitPoint(x: 0.5, y: 0.36)

    private func planCard(_ hex: String) -> some View {
        let foreground = pin.category == nil ? Color.ink : PinlistPalette.foreground(on: hex)
        return Color.clear
            .aspectRatio(1 / 1.12, contentMode: .fit)
            .overlay {
                StylizedPlan(colorHex: hex, seed: pin.id.stableSeed, focus: Self.planFocus)
            }
            .overlay {
                // Le picto, posé au même point que le centre du quadrillage.
                GeometryReader { proxy in
                    BrandPinMark(width: 50)
                        .foregroundStyle(Color.ink)
                        .position(x: proxy.size.width * Self.planFocus.x,
                                  y: proxy.size.height * Self.planFocus.y)
                }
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

/// L'image d'un pin, remplissant son cadre : photo, illustration, oiseau ou plan stylisé.
/// `small` : version légère (grille). Sinon la grande (fiche).
struct PinImageView: View {
    let pin: Pin
    let image: PinImage
    var small = true

    var body: some View {
        switch image {
        case .photo:
            if small {
                BoardPhoto(pin: pin)
            } else {
                FullPhoto(pin: pin)
            }
        case .illustration, .bird, .plan:
            ImageArt(image: image, seed: pin.id.stableSeed, small: small)
        }
    }
}

/// Illustration, oiseau ou plan stylisé (avec le picto), sans pin : sert aussi aux aperçus de Pinlist.
struct ImageArt: View {
    let image: PinImage
    var seed: UInt64 = 0
    var small = true

    var body: some View {
        switch image {
        case .illustration, .bird:
            if let name = image.assetName(small: small) {
                Image(name)
                    .resizable()
                    .scaledToFill()
                    .accessibilityHidden(true)
            }
        case .plan(let hex):
            StylizedPlan(colorHex: hex, seed: seed, focus: UnitPoint(x: 0.5, y: 0.45), fadesBottom: false)
                .overlay {
                    GeometryReader { proxy in
                        BrandPinMark(width: min(proxy.size.width * 0.28, 90))
                            .foregroundStyle(Color.ink)
                            .position(x: proxy.size.width * 0.5, y: proxy.size.height * 0.45)
                    }
                }
        case .photo:
            Color.paper
        }
    }
}

/// Photo en grande taille (fiche).
struct FullPhoto: View {
    let pin: Pin

    var body: some View {
        if let data = pin.photoData ?? pin.thumbnailData, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .accessibilityLabel("Photo du lieu")
        } else {
            Color(hex: pin.colorHex)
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
                StylizedPlan(colorHex: category.colorHex, seed: category.id.stableSeed,
                             focus: UnitPoint(x: 0.5, y: 0.5), fadesBottom: false)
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

// MARK: - Message passager

/// Message de 3 secondes au-dessus des boutons du bas (« Tu seras prévenu… »), sur fond encre.
struct ToastMessage: View {
    let text: String
    var systemImage = "bell"

    var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(.ink)
                .frame(width: 32, height: 32)
                .background(.pinYellow, in: Circle())
                .accessibilityHidden(true)
            Text(text)
                .pinFont(.boardBody)
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(.ink, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, Board.margin)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
        .onAppear {
            UIAccessibility.post(notification: .announcement, argument: text)
        }
    }
}
