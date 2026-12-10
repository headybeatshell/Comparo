import SwiftUI

// Composants de base, partagés entre l'app et l'extension « Ajouter à Pinpin ».
// Ne dépendent que de la charte (Theme.swift) et du picto (BrandPin.swift).

// MARK: - Picto Pinpin

/// Picto plein, à l'échelle d'une icône de taille `size` (il est un peu plus large que haut).
/// Prend la couleur de `foregroundStyle`.
struct PinGlyph: View {
    var size: CGFloat = 20

    var body: some View {
        let width = size * 1.2
        PinpinMarkShape()
            .frame(width: width, height: width / PinpinMarkShape.aspectRatio)
            .frame(height: size)
            .accessibilityHidden(true)
    }
}

// MARK: - Picto du board

/// Picto « board » : quatre cartes arrondies en deux colonnes décalées (picto-board.svg, 24 × 24).
/// Prend la couleur de `foregroundStyle`.
struct BoardGlyph: View {
    var body: some View {
        BoardGlyphShape()
            .aspectRatio(1, contentMode: .fit)
            .accessibilityHidden(true)
    }
}

struct BoardGlyphShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 24
        let origin = CGPoint(x: rect.midX - 12 * s, y: rect.midY - 12 * s)
        var path = Path()
        for (x, y, w, h) in [(3.0, 3.0, 8.0, 11.0), (13, 3, 8, 6), (13, 11, 8, 10), (3, 16, 8, 5)] {
            let card = CGRect(x: origin.x + x * s, y: origin.y + y * s, width: w * s, height: h * s)
            path.addRoundedRect(in: card, cornerSize: CGSize(width: 2.5 * s, height: 2.5 * s), style: .continuous)
        }
        return path
    }
}

// MARK: - Boutons ronds

enum RoundStyle {
    case card, ink, yellow, lilac

    var background: Color {
        switch self {
        case .card: .card
        case .ink: .ink
        case .yellow: .pinYellow
        case .lilac: .lilac
        }
    }

    var foreground: Color {
        switch self {
        case .card, .yellow, .lilac: .ink
        case .ink: .card
        }
    }
}

/// Rond plein avec une icône (visuel seul, à placer dans un bouton ou un lien).
struct RoundIcon: View {
    let systemImage: String
    var style: RoundStyle = .card
    var size: CGFloat = Spacing.tapTarget

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.4, weight: .regular))
            .foregroundStyle(style.foreground)
            .frame(width: size, height: size)
            .background(style.background, in: Circle())
    }
}

struct RoundButton: View {
    let systemImage: String
    var style: RoundStyle = .card
    var size: CGFloat = Spacing.tapTarget
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            RoundIcon(systemImage: systemImage, style: style, size: size)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}

struct PillButtonStyle: ButtonStyle {
    var style: RoundStyle = .card
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .pinFont(.bodyStrong)
            .foregroundStyle(style.foreground)
            .padding(.horizontal, 16)
            .frame(minHeight: Spacing.tapTarget)
            .background(style.background, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
    }
}

/// Poignée des feuilles modales.
struct SheetGrabber: View {
    var body: some View {
        Capsule()
            .fill(.rule)
            .frame(width: 40, height: 5)
            .accessibilityHidden(true)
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

