import SwiftUI

/// Épingle du logo : tête ronde + tige. Partagée entre l'app et le widget.
struct PinGlyphShape: Shape {
    func path(in rect: CGRect) -> Path {
        let diameter = min(rect.width, rect.height * 0.62)
        let head = CGRect(x: rect.midX - diameter / 2, y: rect.minY, width: diameter, height: diameter)
        var path = Path()
        path.addEllipse(in: head)
        path.move(to: CGPoint(x: rect.midX, y: head.maxY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return path
    }
}

/// Épingle monochrome lisible en petit (widgets) : trait épais, tête pleine en option.
struct BrandPinMark: View {
    var height: CGFloat = 28
    var filled = false

    var body: some View {
        let width = height * 0.62
        let lineWidth = max(2, height * 0.12)
        ZStack(alignment: .top) {
            PinGlyphShape()
                .stroke(style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            if filled {
                Circle()
                    .frame(width: width, height: width)
            }
        }
        .frame(width: width, height: height)
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
    }
}
