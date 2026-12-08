import ActivityKit
import AppIntents
import SwiftUI

// MARK: - Activité en direct « C'est pinné » (essai)

/// Après un Pin express : l'écran verrouillé montre « C'est pinné » et des pastilles
/// pour ranger le pin sans ouvrir l'app. Compilé dans l'app et dans le widget.
struct SortActivityAttributes: ActivityAttributes {
    struct Pinlist: Codable, Hashable {
        let id: String
        let name: String
        let colorHex: String
    }

    struct ContentState: Codable, Hashable {
        /// Pinlist où le pin a été rangé (nil : encore à trier).
        var filedName: String?
        var filedColorHex: String?
    }

    let pinID: String
    let placeName: String
    /// Les Pinlists proposées (cinq au plus, dans l'ordre du board).
    let pinlists: [Pinlist]
}

/// Réglage de l'essai (désactivé par défaut, dans Mon profil).
enum SortActivitySettings {
    static let enabledKey = "settings.lockScreenSortEnabled"
    /// Lien ouvert en touchant l'activité : la pile « À trier ».
    static let sortURL = URL(string: "pinpinpin://sort")!
}

/// Couleurs de l'activité (le widget n'a pas le thème de l'app).
enum SortActivityColors {
    static func color(_ hex: String) -> Color {
        let cleaned = hex.replacingOccurrences(of: "#", with: "")
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        return Color(red: Double((value >> 16) & 0xFF) / 255,
                     green: Double((value >> 8) & 0xFF) / 255,
                     blue: Double(value & 0xFF) / 255)
    }

    /// Texte blanc sur le bleu et l'encre, encre ailleurs.
    static func foreground(on hex: String) -> Color {
        ["#4558C8", "#292B2D"].contains(hex.uppercased()) ? .white : color("#17181A")
    }

    static let paper = color("#EFF0F6")
    static let ink = color("#292B2D")
    static let yellow = color("#FFDE00")
}

// MARK: - Boutons de l'activité

/// Range le pin dans une Pinlist. Exécuté dans l'app, lancée en arrière-plan.
struct FilePinIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Ranger le pin"
    static let openAppWhenRun = false
    static let isDiscoverable = false
    /// Utilisable sans déverrouiller l'iPhone (range seulement le pin qui vient d'être posé).
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Pin") var pinID: String
    @Parameter(title: "Pinlist") var pinlistID: String

    init() {}

    init(pinID: String, pinlistID: String) {
        self.pinID = pinID
        self.pinlistID = pinlistID
    }

    func perform() async throws -> some IntentResult {
        #if PINPINPIN_APP
        await SortActivityService.file(pinID: pinID, pinlistID: pinlistID)
        #endif
        return .result()
    }
}

/// « Plus tard » : le pin reste dans « À trier », l'activité disparaît.
struct SortLaterIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Ranger plus tard"
    static let openAppWhenRun = false
    static let isDiscoverable = false
    /// Utilisable sans déverrouiller l'iPhone (ferme seulement l'activité).
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Pin") var pinID: String

    init() {}

    init(pinID: String) {
        self.pinID = pinID
    }

    func perform() async throws -> some IntentResult {
        #if PINPINPIN_APP
        await SortActivityService.later(pinID: pinID)
        #endif
        return .result()
    }
}
