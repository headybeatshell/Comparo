import SwiftUI

/// Picto Pinpin : un rond suivi d'une pointe (comme le logo). Partagé entre l'app et le widget.
/// Dessiné d'après « Picto noir.svg » (viewBox 12.24 × 7.33), étiré pour remplir le cadre.
struct PinpinMarkShape: Shape {
    /// Proportion largeur / hauteur du picto.
    static let aspectRatio: CGFloat = 12.24 / 7.33

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 12.24
        let sy = rect.height / 7.33
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        var path = Path()
        // Le rond.
        path.addEllipse(in: CGRect(x: rect.minX, y: rect.minY, width: 7.32 * sx, height: 7.32 * sy))
        // La pointe : sommet à gauche, bord arrondi à droite.
        path.move(to: p(7.33, 3.78))
        path.addLine(to: p(11.63, 1.41))
        path.addCurve(to: p(12.24, 3.65), control1: p(12.01, 2.10), control2: p(12.22, 2.86))
        path.addCurve(to: p(11.75, 5.92), control1: p(12.26, 4.44), control2: p(12.09, 5.21))
        path.closeSubpath()
        return path
    }
}

/// Picto Pinpin découpé dans un disque plein (variante « Pin express »).
struct PinpinBadgeShape: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let disc = CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)
        let markWidth = side * 0.64
        let markHeight = markWidth / PinpinMarkShape.aspectRatio
        let mark = CGRect(x: disc.midX - markWidth / 2, y: disc.midY - markHeight / 2,
                          width: markWidth, height: markHeight)
        var path = Path(ellipseIn: disc)
        path.addPath(PinpinMarkShape().path(in: mark))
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
