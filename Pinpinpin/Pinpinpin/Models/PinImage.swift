import Foundation
import MapKit
import SwiftUI

// MARK: - Choix d'image (enregistré dans le pin ou la Pinlist)

/// Image choisie à la main pour un pin, ou image par défaut d'une Pinlist créée.
/// Stockée en texte : « photo », « plan », « bird » ou « illustration:restos-cafe ».
enum PinImageChoice: Hashable {
    case photo
    case plan
    case bird
    case illustration(String)

    init?(raw: String?) {
        switch raw {
        case "photo": self = .photo
        case "plan": self = .plan
        case "bird": self = .bird
        case let raw? where raw.hasPrefix("illustration:"):
            let id = String(raw.dropFirst("illustration:".count))
            guard Illustrations.all.contains(id) else { return nil }
            self = .illustration(id)
        default: return nil
        }
    }

    var raw: String {
        switch self {
        case .photo: "photo"
        case .plan: "plan"
        case .bird: "bird"
        case .illustration(let id): "illustration:\(id)"
        }
    }
}

// MARK: - Image affichée

/// Ce qu'une carte ou une fiche affiche pour un pin.
enum PinImage: Equatable {
    /// La photo du pin.
    case photo
    /// Une illustration (« restos-cafe »).
    case illustration(String)
    /// L'oiseau, dans une couleur et une pose (« jaune », « gauche »).
    case bird(color: String, pose: String)
    /// Le plan stylisé, dans cette couleur.
    case plan(colorHex: String)
    /// Le bouton play (vidéo) ou le CD (audio) : pin d'un lien sans image.
    case media(MediaLink.Kind)

    /// Nom de l'image dans le catalogue (`small` : version légère pour la grille).
    func assetName(small: Bool) -> String? {
        let suffix = small ? "-small" : ""
        switch self {
        case .illustration(let id): return "illu-\(id)\(suffix)"
        case .bird(let color, let pose): return "oiseau-\(color)-\(pose)\(suffix)"
        case .media(let kind): return kind.illustration
        case .photo, .plan: return nil
        }
    }
}

// MARK: - Illustrations

enum Illustrations {
    /// Les 4 illustrations de chaque Pinlist d'origine. La première sert quand le type de lieu est inconnu.
    static let byList: [(key: String, ids: [String])] = [
        ("restos", ["restos-restaurant", "restos-cafe", "restos-pizzeria", "restos-glacier"]),
        ("bars", ["bars-cocktails", "bars-bieres", "bars-bar-a-vin", "bars-club"]),
        ("nature", ["nature-parc", "nature-jardin", "nature-montagne", "nature-riviere"]),
        ("a_voir", ["a_voir-monument", "a_voir-musee", "a_voir-phare", "a_voir-bord-de-mer"]),
        ("shopping", ["shopping-deco", "shopping-commerce", "shopping-librairie", "shopping-epicerie"]),
    ]

    /// Les 20 illustrations, Pinlist par Pinlist.
    static let all: [String] = byList.flatMap(\.ids)

    static func ids(for listKey: String) -> [String] {
        byList.first { $0.key == listKey }?.ids ?? []
    }

    /// Nom lu par VoiceOver (« Pizzeria »).
    static func title(of id: String) -> String {
        let names = [
            "restaurant": "Restaurant", "cafe": "Café", "pizzeria": "Pizzeria", "glacier": "Glacier",
            "cocktails": "Cocktails", "bieres": "Bières", "bar-a-vin": "Bar à vin", "club": "Club",
            "parc": "Parc", "jardin": "Jardin", "montagne": "Montagne", "riviere": "Rivière",
            "monument": "Monument", "musee": "Musée", "phare": "Phare", "bord-de-mer": "Bord de mer",
            "deco": "Déco", "commerce": "Commerce", "librairie": "Librairie", "epicerie": "Épicerie",
        ]
        let short = id.split(separator: "-", maxSplits: 1).last.map(String.init) ?? id
        return names[short] ?? short
    }

    /// Illustration d'un pin dans une Pinlist d'origine : selon le type de lieu (Apple Plans)
    /// ou des mots du nom quand ils sont parlants, sinon la première de la Pinlist.
    static func pick(for listKey: String, placeKind: String?, name: String) -> String {
        let ids = ids(for: listKey)
        guard let fallback = ids.first else { return all[0] }
        let text = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        func has(_ words: String...) -> Bool { words.contains { text.contains($0) } }
        func kind(_ categories: MKPointOfInterestCategory...) -> Bool {
            categories.contains { $0.rawValue == placeKind }
        }

        let short: String?
        switch listKey {
        case "restos":
            if has("pizz") { short = "pizzeria" }
            else if has("glace", "glacier", "gelat", "ice cream") { short = "glacier" }
            else if has("cafe", "coffee", "salon de the") || kind(.cafe, .bakery) { short = "cafe" }
            else { short = nil }
        case "bars":
            if has("cocktail") { short = "cocktails" }
            else if has("biere", "beer", "pub", "brasserie", "brew") || kind(.brewery) { short = "bieres" }
            else if has("vin", "wine", "cave") || kind(.winery) { short = "bar-a-vin" }
            else if has("club", "disco") { short = "club" }
            else { short = nil }
        case "nature":
            if has("jardin", "garden", "square") { short = "jardin" }
            else if has("montagne", "mont ", "sommet", "pic ", "col ") || kind(.nationalPark, .campground) { short = "montagne" }
            else if has("riviere", "lac", "canal", "quai", "seine", "fleuve", "etang", "berge") || kind(.beach) { short = "riviere" }
            else { short = nil }
        case "a_voir":
            if has("musee", "museum", "galerie", "expo") || kind(.museum) { short = "musee" }
            else if has("phare", "lighthouse") { short = "phare" }
            else if has("plage", "mer", "port", "ocean", "beach") || kind(.beach, .marina) { short = "bord-de-mer" }
            else { short = nil }
        case "shopping":
            if has("librairie", "livre", "book", "bd") { short = "librairie" }
            else if has("epicerie", "primeur", "fromag", "boulang", "marche", "traiteur", "grocery", "bio")
                        || kind(.foodMarket, .bakery) { short = "epicerie" }
            else if has("deco", "maison", "home", "design", "meuble") { short = "deco" }
            else if kind(.store) { short = "commerce" }
            else { short = nil }
        default:
            short = nil
        }
        guard let short else { return fallback }
        return ids.first { $0.hasSuffix("-\(short)") } ?? fallback
    }
}

// MARK: - L'oiseau

enum Birds {
    /// Les six couleurs de l'oiseau (celles des Pinlists).
    static let colors: [(hex: String, name: String)] = [
        ("#FFDE00", "jaune"), ("#D9B8F3", "lilas"), ("#DFF37D", "citron"),
        ("#4558C8", "bleu"), ("#EE5E37", "orange"), ("#00983A", "vert"),
    ]
    static let poses = ["gauche", "droite", "ciel"]

    /// Couleur de l'oiseau la plus proche de celle de la Pinlist.
    static func colorName(for hex: String) -> String {
        let (r, g, b) = Color.components(hex: hex)
        return colors.min { a, b2 in
            let ca = Color.components(hex: a.hex), cb = Color.components(hex: b2.hex)
            return pow(ca.0 - r, 2) + pow(ca.1 - g, 2) + pow(ca.2 - b, 2)
                < pow(cb.0 - r, 2) + pow(cb.1 - g, 2) + pow(cb.2 - b, 2)
        }?.name ?? "jaune"
    }

    /// Pose tirée de l'identifiant du pin : varie d'un pin à l'autre, jamais pour un même pin.
    static func pose(for id: UUID) -> String {
        poses[Int((id.stableSeed >> 8) % UInt64(poses.count))]
    }
}

// MARK: - Image d'un pin

extension Pin {
    /// Gris clair du plan des pins à trier.
    static let toSortPlanHex = "#DCDEE6"

    var imageChoice: PinImageChoice? {
        get { PinImageChoice(raw: imageChoiceRaw) }
        set { imageChoiceRaw = newValue?.raw }
    }

    var hasPhoto: Bool { thumbnailData != nil }

    /// Image affichée : le choix fait à la main, sinon la photo, sinon l'image par défaut.
    var image: PinImage {
        if let choice = imageChoice { return image(for: choice) }
        if hasPhoto { return .photo }
        return defaultImage
    }

    /// Image par défaut : elle suit la Pinlist (si le pin change de Pinlist, elle change aussi).
    var defaultImage: PinImage {
        // Vidéo ou titre : le play ou le CD, quelle que soit la Pinlist.
        if let media { return .media(media.kind) }
        return Self.defaultImage(category: category, placeKind: placeKind, name: title, id: id)
    }

    /// Image par défaut d'un pin, même avant sa création (aperçu de « Nouveau pin »).
    static func defaultImage(category: PinCategory?, placeKind: String?, name: String, id: UUID) -> PinImage {
        guard let category else { return .plan(colorHex: toSortPlanHex) }
        if let key = category.originKey {
            return .illustration(Illustrations.pick(for: key, placeKind: placeKind, name: name))
        }
        switch PinImageChoice(raw: category.defaultImageRaw) {
        case .illustration(let illustration)?: return .illustration(illustration)
        case .plan?: return .plan(colorHex: category.colorHex)
        default: return .bird(color: Birds.colorName(for: category.colorHex), pose: Birds.pose(for: id))
        }
    }

    /// Image choisie, même avant la création du pin.
    static func image(for choice: PinImageChoice, category: PinCategory?, hasPhoto: Bool,
                      placeKind: String?, name: String, id: UUID) -> PinImage {
        switch choice {
        case .photo:
            return hasPhoto ? .photo : defaultImage(category: category, placeKind: placeKind, name: name, id: id)
        case .plan: return .plan(colorHex: category?.colorHex ?? toSortPlanHex)
        case .bird: return .bird(color: Birds.colorName(for: category?.colorHex ?? "#FFDE00"), pose: Birds.pose(for: id))
        case .illustration(let illustration): return .illustration(illustration)
        }
    }

    /// Images proposées pour un pin de cette Pinlist (voir `imageOptions`).
    static func imageOptions(category: PinCategory?, hasPhoto: Bool) -> [PinImageChoice] {
        var options: [PinImageChoice] = hasPhoto ? [.photo] : []
        if let key = category?.originKey {
            options += Illustrations.ids(for: key).map { .illustration($0) } + [.plan]
        } else if category != nil {
            options += [.bird, .plan] + Illustrations.all.map { .illustration($0) }
        } else {
            options += [.plan] + Illustrations.all.map { .illustration($0) }
        }
        return options
    }

    /// L'oiseau dans la couleur de la Pinlist, dans la pose propre à ce pin.
    var bird: PinImage {
        .bird(color: Birds.colorName(for: category?.colorHex ?? "#FFDE00"), pose: Birds.pose(for: id))
    }

    func image(for choice: PinImageChoice) -> PinImage {
        switch choice {
        case .photo: return hasPhoto ? .photo : defaultImage
        case .plan: return .plan(colorHex: category?.colorHex ?? Self.toSortPlanHex)
        case .bird: return bird
        case .illustration(let id): return .illustration(id)
        }
    }

    /// Ce que propose le bouton « Image » de la fiche.
    /// Pinlist d'origine : ses 4 illustrations et le plan. Pinlist créée : l'oiseau, le plan et les 20 illustrations.
    /// À trier : le plan et les 20 illustrations. La photo en tête, s'il y en a une.
    var imageOptions: [PinImageChoice] {
        Self.imageOptions(category: category, hasPhoto: hasPhoto)
    }

    /// Le choix correspondant à l'image affichée (pour la cocher dans la liste).
    var currentChoice: PinImageChoice {
        switch image {
        case .photo: .photo
        case .plan: .plan
        case .bird: .bird
        case .illustration(let id): .illustration(id)
        // Pas de choix équivalent : rien n'est coché dans la liste.
        case .media: .photo
        }
    }
}

// MARK: - Image d'une Pinlist

extension PinCategory {
    /// Image par défaut choisie pour une Pinlist créée (l'oiseau si rien n'est choisi).
    var defaultImageChoice: PinImageChoice {
        PinImageChoice(raw: defaultImageRaw) ?? .bird
    }

    /// Image de la Pinlist (aperçu, Pinlist vide) : la première illustration pour une Pinlist d'origine,
    /// sinon son image par défaut.
    var coverImage: PinImage {
        if let key = originKey, let first = Illustrations.ids(for: key).first {
            return .illustration(first)
        }
        return Self.image(for: defaultImageChoice, colorHex: colorHex)
    }

    /// Ce que donne un choix d'image par défaut dans une couleur (aperçu de la feuille de création).
    static func image(for choice: PinImageChoice, colorHex: String) -> PinImage {
        switch choice {
        case .bird, .photo: .bird(color: Birds.colorName(for: colorHex), pose: "gauche")
        case .plan: .plan(colorHex: colorHex)
        case .illustration(let id): .illustration(id)
        }
    }

    /// Images par défaut proposées à la création : l'oiseau, le plan et les 20 illustrations.
    static let defaultImageOptions: [PinImageChoice] = [.bird, .plan] + Illustrations.all.map { .illustration($0) }
}
