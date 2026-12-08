import SwiftUI

// MARK: - Couleurs
//
// Source unique des couleurs de l'app. Utilisation : `.foregroundStyle(.ink)`,
// `.background(.card, in: …)`, `Color.pinYellow`.
// Charte Pinpin : jaune #FFDE00 en couleur principale ; secondaires #EFF0F6, #292B2D,
// #D9B8F3, #4558C8, #DFF37D, #EE5E37, #00983A.
// (Les teintes sont préfixées `pin` quand elles masqueraient Color.yellow, Color.green…)

extension ShapeStyle where Self == Color {
    /// Couleur principale : bouton Pin, actions principales. Texte posé dessus : `ink`.
    static var pinYellow: Color { Color(hex: "#FFDE00") }
    /// Accent secondaire (liens d'action, localisation, badges).
    static var pinBlue: Color { Color(hex: "#4558C8") }
    /// Succès, progression, badges ; rond du logo.
    static var pinGreen: Color { Color(hex: "#00983A") }
    /// Actions destructives, alertes.
    static var pinOrange: Color { Color(hex: "#EE5E37") }
    /// Teinte douce violette.
    static var lilac: Color { Color(hex: "#D9B8F3") }
    /// Teinte douce vert-jaune.
    static var lime: Color { Color(hex: "#DFF37D") }
    /// Texte principal, boutons principaux, carte « à trier ».
    static var ink: Color { Color(hex: "#292B2D") }
    /// Texte posé sur l'orange et le vert.
    static var inkDeep: Color { Color(hex: "#17181A") }
    /// Onglet actif dans la barre d'onglets.
    static var inkRaised: Color { Color(hex: "#3E4145") }
    /// Fond des écrans.
    static var paper: Color { Color(hex: "#EFF0F6") }
    /// Fond des cartes, champs et boutons clairs.
    static var card: Color { Color(hex: "#FFFFFF") }
    /// Texte secondaire sur fond clair.
    static var muted: Color { Color(hex: "#62656D") }
    /// Texte secondaire sur fond sombre.
    static var mutedOnDark: Color { Color(hex: "#B4B7C1") }
    /// Filets, poignée des feuilles.
    static var rule: Color { Color(hex: "#D2D4DE") }
    /// Fond des éléments inactifs (badges verrouillés).
    static var disabledFill: Color { Color(hex: "#E2E4EC") }
}

enum PinlistPalette {
    /// Couleur d'une nouvelle Pinlist.
    static let defaultColor = "#FFDE00"

    /// Les 12 couleurs qu'on peut donner à une Pinlist :
    /// les couleurs de la charte, puis des teintes douces qui en dérivent.
    static let colors = [
        "#FFDE00", "#DFF37D", "#00983A", "#D9B8F3", "#4558C8", "#EE5E37",
        "#292B2D", "#FFF1A1", "#C3E6CE", "#EDDDF9", "#C9CFF1", "#F8C5B6",
    ]

    /// Couleurs foncées sur lesquelles le texte passe en blanc.
    private static let darkColors: Set<String> = ["#4558C8", "#292B2D"]
    /// Couleurs vives sur lesquelles le texte passe en `inkDeep` (#17181A).
    private static let deepInkColors: Set<String> = ["#EE5E37", "#00983A"]

    /// Les 12 icônes proposées (SF Symbols, trait régulier).
    /// « mappin » est dessiné avec le picto Pinpin (voir `PinlistSymbol`).
    static let symbols = [
        "mappin", "star", "heart", "fork.knife", "cup.and.saucer", "wineglass",
        "bag", "camera", "leaf", "mountain.2", "binoculars", "parkingsign",
    ]

    /// Couleur du texte et des icônes posés sur une couleur de Pinlist.
    static func foreground(on hex: String) -> Color {
        let key = hex.uppercased()
        if darkColors.contains(key) { return .card }
        if deepInkColors.contains(key) { return .inkDeep }
        if colors.contains(key) { return .ink }
        // Couleur hors palette (anciennes données) : on se fie à la luminance.
        let (r, g, b) = Color.components(hex: hex)
        return (0.299 * r + 0.587 * g + 0.114 * b) < 0.6 ? .card : .ink
    }

    /// Couleur d'une icône posée sur une couleur de Pinlist : la teinte forte de la même
    /// famille sur les teintes douces (icône verte sur vert tendre…), sinon comme le texte.
    static func accent(on hex: String) -> Color {
        switch hex.uppercased() {
        case "#C3E6CE", "#DFF37D": return .pinGreen
        case "#C9CFF1", "#EDDDF9": return .pinBlue
        case "#F8C5B6": return .pinOrange
        default: return foreground(on: hex)
        }
    }

    /// Ancienne palette (Pinpinpin) → nouvelle palette (Pinpin).
    static let legacyMapping: [String: String] = [
        "#E30613": "#FFDE00", "#F7CFCB": "#F8C5B6", "#F0A23B": "#EE5E37",
        "#F2D45C": "#FFF1A1", "#C4E6CF": "#C3E6CE", "#00983A": "#00983A",
        "#5BBFB5": "#DFF37D", "#CBD0EE": "#C9CFF1", "#27348B": "#4558C8",
        "#7B68B5": "#D9B8F3", "#8C7356": "#292B2D", "#232323": "#292B2D",
    ]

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
    /// Board : onglets de Pinlist, 26 pt medium.
    case tab
    /// Board : nom en grand sur une carte « plan », 24 pt medium.
    case cardName
    /// Board : texte d'une carte « note », 20 pt.
    case noteCard
    /// Board : pastilles des cartes, 12 pt semibold.
    case pill
    /// Board : texte courant, 16 pt.
    case boardBody
    /// Board : titre d'écran et nom d'un pin sur sa fiche, 34 pt medium.
    case boardTitle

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
        case .tab: 26
        case .cardName: 24
        case .noteCard: 20
        case .pill: 12
        case .boardBody: 16
        case .boardTitle: 34
        }
    }

    fileprivate var weight: Font.Weight {
        switch self {
        case .screenTitle, .coverTitle, .pinTitle, .previewTitle, .cardTitle, .sheetTitle,
             .body, .subtitle, .secondary, .label, .noteCard, .boardBody:
            .regular
        case .tab, .cardName, .boardTitle:
            .medium
        case .bodyStrong, .pill:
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
        case .tab, .cardName, .boardTitle: -0.015
        default: 0
        }
    }

    fileprivate var textStyle: Font.TextStyle {
        switch self {
        case .screenTitle, .coverTitle, .pinTitle, .boardTitle: .largeTitle
        case .previewTitle, .cardTitle, .tab: .title
        case .cardName, .noteCard: .title3
        case .pill: .caption
        case .boardBody: .body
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

/// Mesures du board (maquettes « boards », écran de 390 × 844).
enum Board {
    /// Marges latérales.
    static let margin: CGFloat = 16
    /// Espace entre les cartes.
    static let gap: CGFloat = 10
    /// Coins des cartes.
    static let radius: CGFloat = 26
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
    /// Hauteur réservée en bas des écrans pour les boutons flottants du board.
    static let tabBarClearance: CGFloat = 120
}

/// Accord « pin / pins » à la française (0 et 1 au singulier).
func countLabel(_ count: Int, _ singular: String, _ plural: String? = nil) -> String {
    "\(count) \(count > 1 ? (plural ?? singular + "s") : singular)"
}
