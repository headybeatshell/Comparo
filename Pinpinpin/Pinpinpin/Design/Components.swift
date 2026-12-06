import CoreLocation
import SwiftUI

// MARK: - Glyphe d'épingle (tête ronde + tige, comme le logo)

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

/// Épingle au trait, de la hauteur `size`. Prend la couleur de `foregroundStyle`.
struct PinGlyph: View {
    var size: CGFloat = 20

    var body: some View {
        PinGlyphShape()
            .stroke(style: StrokeStyle(lineWidth: max(1.6, size * 0.1), lineCap: .round))
            .frame(width: size * 0.62, height: size)
            .accessibilityHidden(true)
    }
}

/// Icône d'une Pinlist : SF Symbol au trait régulier, ou l'épingle du logo pour « mappin ».
struct PinlistSymbol: View {
    let symbol: String
    var size: CGFloat = 18

    var body: some View {
        if symbol == "mappin" {
            PinGlyph(size: size * 1.15)
        } else {
            Image(systemName: PinCategory.regularSymbol(symbol))
                .font(.system(size: size, weight: .regular))
        }
    }
}

// MARK: - Boutons ronds

enum RoundStyle {
    case card, ink, red, rose

    var background: Color {
        switch self {
        case .card: .card
        case .ink: .ink
        case .red: .pinRed
        case .rose: .rose
        }
    }

    var foreground: Color {
        switch self {
        case .card, .rose: .ink
        case .ink, .red: .card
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

// MARK: - Pastille au contour

struct OutlinePill: View {
    let text: String

    var body: some View {
        Text(text)
            .pinFont(.subtitle)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .overlay(Capsule().strokeBorder(lineWidth: 1))
    }
}

// MARK: - En-tête de feuille modale

/// « Annuler » (pilule `card`), titre, action principale (pilule `ink`).
struct SheetHeader: View {
    let title: String
    var cancelTitle = "Annuler"
    let onCancel: () -> Void
    var primaryTitle: String?
    var primaryDisabled = false
    var onPrimary: (() -> Void)?

    var body: some View {
        HStack(spacing: Spacing.m) {
            Button(cancelTitle, action: onCancel)
                .buttonStyle(PillButtonStyle(style: .card))
            Spacer(minLength: 0)
            Text(title)
                .pinFont(.sheetTitle)
                .foregroundStyle(.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
            if let primaryTitle, let onPrimary {
                Button(primaryTitle, action: onPrimary)
                    .buttonStyle(PillButtonStyle(style: .ink))
                    .disabled(primaryDisabled)
            } else {
                // Garde le titre centré.
                Button(cancelTitle, action: {})
                    .buttonStyle(PillButtonStyle(style: .card))
                    .hidden()
            }
        }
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

// MARK: - Carte de Pinlist

struct PinlistCard: View {
    let category: PinCategory
    /// Carte dépliée (la dernière de la pile) : pastilles et bouton flèche.
    var isExpanded = false

    static let collapsedHeight: CGFloat = 86
    static let expandedHeight: CGFloat = 132
    /// Partie d'une carte cachée par la suivante dans la pile.
    static let overlap: CGFloat = 26

    var body: some View {
        let foreground = category.foreground
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(category.name)
                    .pinFont(.cardTitle)
                    .lineLimit(1)
                Spacer(minLength: Spacing.m)
                Text(countLabel(category.pinCount, "pin"))
                    .pinFont(.label)
            }
            if isExpanded {
                Spacer(minLength: Spacing.m)
                HStack(spacing: Spacing.s) {
                    OutlinePill(text: category.visibility.label)
                    if let place = category.mainPlace {
                        OutlinePill(text: place)
                    }
                    Spacer(minLength: 0)
                    RoundIcon(systemImage: "arrow.right", style: .ink)
                }
            }
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, Spacing.screen)
        .padding(.top, 20)
        .padding(.bottom, isExpanded ? 18 : 0)
        .frame(maxWidth: .infinity, minHeight: isExpanded ? Self.expandedHeight : Self.collapsedHeight,
               alignment: .top)
        .background(category.color, in: RoundedRectangle(cornerRadius: Radius.pinlistCard, style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 6, y: -2)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Marqueurs de carte

/// Tête d'épingle : rond à la couleur de la Pinlist, bord blanc, icône, petite tige noire.
struct PinMarker: View {
    let colorHex: String
    let symbol: String
    var isSelected = false

    var body: some View {
        let diameter: CGFloat = isSelected ? 56 : 40
        VStack(spacing: 0) {
            PinlistSymbol(symbol: symbol, size: diameter * 0.4)
                .foregroundStyle(PinlistPalette.accent(on: colorHex))
                .frame(width: diameter, height: diameter)
                .background(Color(hex: colorHex), in: Circle())
                .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
            Rectangle()
                .fill(.ink)
                .frame(width: 2, height: isSelected ? 14 : 10)
        }
        .animation(.spring(duration: 0.25), value: isSelected)
    }
}

/// Grappe : plusieurs pins qui se chevauchent.
struct ClusterMarker: View {
    let count: Int

    var body: some View {
        Text("\(count)")
            .pinFont(.label)
            .fontWeight(.bold)
            .foregroundStyle(.card)
            .frame(width: 44, height: 44)
            .background(.ink, in: Circle())
            .overlay(Circle().strokeBorder(.white, lineWidth: 3))
            .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
            .accessibilityLabel(countLabel(count, "pin"))
    }
}

// MARK: - Barre d'onglets flottante

enum AppTab {
    case map, pinlists
}

struct FloatingTabBar: View {
    @Binding var selection: AppTab
    let onPin: () -> Void

    var body: some View {
        HStack(spacing: Spacing.s) {
            tab(.map, title: "Carte", systemImage: "map")
            Button(action: onPin) {
                PinGlyph(size: 26)
                    .foregroundStyle(.card)
                    .frame(width: 56, height: 56)
                    .background(.pinRed, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Nouveau pin")
            tab(.pinlists, title: "Pinlists", systemImage: "list.bullet")
        }
        .padding(.horizontal, Spacing.s)
        .frame(width: 260, height: 64)
        .background(.ink, in: Capsule())
        .shadow(color: .black.opacity(0.2), radius: 16, y: 8)
    }

    private func tab(_ tab: AppTab, title: String, systemImage: String) -> some View {
        let isSelected = selection == tab
        return Button {
            selection = tab
        } label: {
            VStack(spacing: 2) {
                Image(systemName: systemImage)
                    .font(.system(size: 17, weight: .regular))
                Text(title)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(isSelected ? Color.card : Color.mutedOnDark)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(isSelected ? Color.inkRaised : Color.clear, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Vignette de pin

/// Carré arrondi : la photo du pin, sinon l'icône de sa Pinlist.
/// `soft` : fond pâle teinté et icône colorée, au lieu du fond plein.
struct PinTile: View {
    let pin: Pin
    var size: CGFloat = 52
    var soft = false

    var body: some View {
        content
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        if let data = pin.thumbnailData, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            PinlistSymbol(symbol: pin.symbol, size: size * 0.38)
                .foregroundStyle(iconColor)
                .frame(width: size, height: size)
                .background(backgroundColor)
        }
    }

    private var isDark: Bool {
        PinlistPalette.foreground(on: pin.colorHex) == .card
    }

    private var backgroundColor: Color {
        let color = Color(hex: pin.colorHex)
        return soft && isDark ? color.opacity(0.2) : color
    }

    private var iconColor: Color {
        if soft && isDark { return Color(hex: pin.colorHex) }
        return PinlistPalette.accent(on: pin.colorHex)
    }
}

// MARK: - Distances

enum DistanceText {
    /// « 120 m », « 1,2 km » depuis la dernière position connue.
    static func from(_ location: CLLocation?, to pin: Pin) -> String? {
        guard let location else { return nil }
        let meters = location.distance(from: CLLocation(latitude: pin.latitude, longitude: pin.longitude))
        return Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }
}
