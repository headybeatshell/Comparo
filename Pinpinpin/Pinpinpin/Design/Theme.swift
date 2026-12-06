import SwiftUI

// MARK: - Couleurs
//
// Source unique des couleurs de l'app. Utilisation : `.foregroundStyle(.ink)`,
// `.background(.card, in: …)`, `Color.pinRed`.
// (`pinGreen` et `pinMint` sont préfixés pour ne pas masquer Color.green / Color.mint.)

extension ShapeStyle where Self == Color {
    /// Couleur signature : bouton Pin, actions principales.
    static var pinRed: Color { Color(hex: "#E30613") }
    /// Accent secondaire.
    static var nightBlue: Color { Color(hex: "#27348B") }
    /// Succès, progression, badges.
    static var pinGreen: Color { Color(hex: "#00983A") }
    /// Texte principal, barre d'onglets, boutons sombres.
    static var ink: Color { Color(hex: "#232323") }
    /// Onglet actif dans la barre d'onglets.
    static var inkRaised: Color { Color(hex: "#3A3A39") }
    /// Fond des écrans.
    static var paper: Color { Color(hex: "#F2F2F0") }
    /// Fond des cartes, champs et boutons clairs.
    static var card: Color { Color(hex: "#FBFBF9") }
    /// Texte secondaire sur fond clair.
    static var muted: Color { Color(hex: "#5E5E5A") }
    /// Texte secondaire sur fond sombre.
    static var mutedOnDark: Color { Color(hex: "#B5B5B0") }
    /// Filets, poignée des feuilles.
    static var rule: Color { Color(hex: "#CFCFCA") }
    /// Teinte douce, famille rouge.
    static var rose: Color { Color(hex: "#F7CFCB") }
    /// Teinte douce, famille bleue.
    static var sky: Color { Color(hex: "#CBD0EE") }
    /// Teinte douce, famille verte.
    static var pinMint: Color { Color(hex: "#C4E6CF") }
}

enum PinlistPalette {
    /// Les 12 couleurs qu'on peut donner à une Pinlist.
    static let colors = [
        "#E30613", "#F7CFCB", "#F0A23B", "#F2D45C", "#C4E6CF", "#00983A",
        "#5BBFB5", "#CBD0EE", "#27348B", "#7B68B5", "#8C7356", "#232323",
    ]

    /// Couleurs foncées sur lesquelles le texte passe en `card` (clair).
    private static let darkColors: Set<String> = [
        "#E30613", "#00983A", "#27348B", "#7B68B5", "#8C7356", "#232323",
    ]

    /// Les 12 icônes proposées (SF Symbols, trait régulier).
    /// « mappin » est dessiné avec la tête d'épingle du logo (voir `PinlistSymbol`).
    static let symbols = [
        "mappin", "star", "heart", "fork.knife", "cup.and.saucer", "wineglass",
        "bag", "camera", "leaf", "mountain.2", "binoculars", "parkingsign",
    ]

    /// Couleur du texte et des icônes posés sur une couleur de Pinlist.
    static func foreground(on hex: String) -> Color {
        let key = hex.uppercased()
        if darkColors.contains(key) { return .card }
        if colors.contains(key) { return .ink }
        // Couleur hors palette (anciennes données) : on se fie à la luminance.
        let (r, g, b) = Color.components(hex: hex)
        return (0.299 * r + 0.587 * g + 0.114 * b) < 0.6 ? .card : .ink
    }

    /// Couleur d'une icône posée sur une couleur de Pinlist : la teinte forte de la même
    /// famille sur les teintes douces (icône rouge sur rose…), sinon comme le texte.
    static func accent(on hex: String) -> Color {
        switch hex.uppercased() {
        case "#F7CFCB": return .pinRed
        case "#CBD0EE": return .nightBlue
        case "#C4E6CF": return .pinGreen
        default: return foreground(on: hex)
        }
    }

    /// Couleur de la palette la plus proche d'une couleur quelconque.
    static func nearest(to hex: String) -> String {
        let (r, g, b) = Color.components(hex: hex)
        return colors.min { a, b2 in
            let ca = Color.components(hex: a), cb = Color.components(hex: b2)
            let da = pow(ca.0 - r, 2) + pow(ca.1 - g, 2) + pow(ca.2 - b, 2)
            let db = pow(cb.0 - r, 2) + pow(cb.1 - g, 2) + pow(cb.2 - b, 2)
            return da < db
        } ?? colors[0]
    }
}

extension Color {
    init(hex: String) {
        let (r, g, b) = Color.components(hex: hex)
        self.init(red: r, green: g, blue: b)
    }

    static func components(hex: String) -> (Double, Double, Double) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        return (Double((value >> 16) & 0xFF) / 255,
                Double((value >> 8) & 0xFF) / 255,
                Double(value & 0xFF) / 255)
    }
}

// MARK: - Typographie
//
// Titres en SF Pro Display (police système ≥ 20 pt) avec interlettrage serré,
// texte en SF Pro Text, repères en SF Mono. Toutes les tailles suivent Dynamic Type.

enum PinFont {
    /// Grand titre d'écran (« Mes Pinlists »), 40 pt.
    case screenTitle
    /// Titre de couverture de Pinlist, 46 pt.
    case coverTitle
    /// Nom d'un pin sur sa fiche, 38 pt.
    case pinTitle
    /// Titre de l'aperçu de Pinlist (feuille Nouvelle Pinlist), 32 pt.
    case previewTitle
    /// Titre de carte de Pinlist, 26 pt.
    case cardTitle
    /// Titre de feuille modale, 22 pt.
    case sheetTitle
    /// Texte courant, 16 pt.
    case body
    /// Texte courant appuyé (titres de lignes), 17 pt.
    case bodyStrong
    /// Sous-titre de carte, 15 pt.
    case subtitle
    /// Texte secondaire, 13 pt (à poser en `muted`).
    case secondary
    /// Repères et étiquettes en SF Mono, 12 pt (à poser en `muted`).
    case label

    fileprivate var size: CGFloat {
        switch self {
        case .screenTitle: 40
        case .coverTitle: 46
        case .pinTitle: 38
        case .previewTitle: 32
        case .cardTitle: 26
        case .sheetTitle: 22
        case .body: 16
        case .bodyStrong: 17
        case .subtitle: 15
        case .secondary: 13
        case .label: 12
        }
    }

    fileprivate var weight: Font.Weight {
        switch self {
        case .screenTitle, .coverTitle, .pinTitle, .previewTitle, .cardTitle, .sheetTitle,
             .body, .subtitle, .secondary, .label:
            .regular
        case .bodyStrong:
            .semibold
        }
    }

    fileprivate var design: Font.Design {
        self == .label ? .monospaced : .default
    }

    /// Interlettrage en proportion de la taille (−2,5 % pour les titres).
    fileprivate var trackingRatio: CGFloat {
        switch self {
        case .screenTitle, .coverTitle, .pinTitle, .previewTitle, .cardTitle, .sheetTitle: -0.025
        default: 0
        }
    }

    fileprivate var textStyle: Font.TextStyle {
        switch self {
        case .screenTitle, .coverTitle, .pinTitle: .largeTitle
        case .previewTitle, .cardTitle: .title
        case .sheetTitle: .title2
        case .body, .bodyStrong: .body
        case .subtitle: .subheadline
        case .secondary: .footnote
        case .label: .caption
        }
    }
}

private struct PinFontModifier: ViewModifier {
    let role: PinFont
    @ScaledMetric private var size: CGFloat

    init(_ role: PinFont) {
        self.role = role
        _size = ScaledMetric(wrappedValue: role.size, relativeTo: role.textStyle)
    }

    func body(content: Content) -> some View {
        content
            .font(.system(size: size, weight: role.weight, design: role.design))
            .tracking(size * role.trackingRatio)
    }
}

extension View {
    /// Applique un rôle typographique de la charte : `.pinFont(.cardTitle)`.
    func pinFont(_ role: PinFont) -> some View {
        modifier(PinFontModifier(role))
    }
}

// MARK: - Formes et espacements

enum Radius {
    /// Couverture de Pinlist (écran détail).
    static let cover: CGFloat = 32
    /// Cartes de Pinlist.
    static let pinlistCard: CGFloat = 26
    /// Cartes et encarts.
    static let card: CGFloat = 22
    /// Champs de saisie et tuiles.
    static let field: CGFloat = 18
    /// Haut des feuilles modales.
    static let sheet: CGFloat = 34
}

enum Spacing {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    /// Marge latérale des écrans.
    static let screen: CGFloat = 20
    /// Taille minimale d'un bouton rond.
    static let tapTarget: CGFloat = 44
    /// Hauteur réservée en bas des écrans pour la barre d'onglets flottante.
    static let tabBarClearance: CGFloat = 110
}

/// Accord « pin / pins » à la française (0 et 1 au singulier).
func countLabel(_ count: Int, _ singular: String, _ plural: String? = nil) -> String {
    "\(count) \(count > 1 ? (plural ?? singular + "s") : singular)"
}
