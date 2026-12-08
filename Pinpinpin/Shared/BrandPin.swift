import SwiftUI

/// Picto Pinpin : un rond suivi d'une pointe (comme le logo). Partagé entre l'app et le widget.
/// Dessiné d'après « Picto noir.svg » (viewBox 12.24 × 7.33), étiré pour remplir le cadre.
struct PinpinMarkShape: Shape {
    /// Proportion largeur / hauteur du picto.
    static let aspectRatio: CGFloat = 12.24 / 7.33

    enum Part { case all, circle, wedge }
    /// Partie à dessiner (le rond et la pointe peuvent avoir deux couleurs).
    var part: Part = .all

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 12.24
        let sy = rect.height / 7.33
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        var path = Path()
        // Le rond.
        if part != .wedge {
            path.addEllipse(in: CGRect(x: rect.minX, y: rect.minY, width: 7.32 * sx, height: 7.32 * sy))
        }
        guard part != .circle else { return path }
        // La pointe : sommet à gauche, bord arrondi à droite.
        path.move(to: p(7.33, 3.78))
        path.addLine(to: p(11.63, 1.41))
        path.addCurve(to: p(12.24, 3.65), control1: p(12.01, 2.10), control2: p(12.22, 2.86))
        path.addCurve(to: p(11.75, 5.92), control1: p(12.26, 4.44), control2: p(12.09, 5.21))
        path.closeSubpath()
        return path
    }
}

/// Bouton de l'écran verrouillé : disque plein où le rond et la pointe sont découpés.
/// Dessiné d'après « Bouton verrouillé.svg » (viewBox 17,19 × 17,19). À remplir en `eoFill`.
struct PinpinBadgeShape: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let scale = side / 17.19
        let origin = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + x * scale, y: origin.y + y * scale)
        }
        var path = Path()
        // Le disque.
        path.addEllipse(in: CGRect(origin: origin, size: CGSize(width: side, height: side)))
        // Le rond, découpé.
        let r = 3.56 * scale
        path.addEllipse(in: CGRect(x: p(6.22, 8.59).x - r, y: p(6.22, 8.59).y - r, width: 2 * r, height: 2 * r))
        // La pointe, découpée.
        path.move(to: p(14.06, 10.78))
        path.addLine(to: p(9.77, 8.71))
        path.addLine(to: p(13.94, 6.41))
        path.addCurve(to: p(14.53, 8.58), control1: p(14.31, 7.08), control2: p(14.51, 7.82))
        path.addCurve(to: p(14.06, 10.78), control1: p(14.55, 9.34), control2: p(14.39, 10.10))
        path.closeSubpath()
        return path
    }
}

/// Picto monochrome lisible en petit (widgets). `knockout` : découpé dans un disque plein.
struct BrandPinMark: View {
    /// Largeur du picto (ou diamètre du disque en mode `knockout`).
    var width: CGFloat = 32
    var knockout = false

    var body: some View {
        Group {
            if knockout {
                PinpinBadgeShape()
                    .fill(style: FillStyle(eoFill: true))
                    .frame(width: width, height: width)
            } else {
                PinpinMarkShape()
                    .frame(width: width, height: width / PinpinMarkShape.aspectRatio)
            }
        }
        .accessibilityHidden(true)
    }
}
