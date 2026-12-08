import AppIntents
import Foundation

/// Réglage « Pin express » (désactivé par défaut, activable dans Mon profil).
enum QuickSaveSettings {
    static let enabledKey = "settings.quickSaveEnabled"
}

/// « Pin express » (essai) : épingle la position actuelle dans « À trier », sans ouvrir l'app.
///
/// Conforme à `LiveActivityIntent` pour qu'iOS l'exécute dans le processus de l'app
/// (lancée en arrière-plan), qui a accès à la base de pins et à la localisation,
/// même quand l'action part du widget ou du contrôle.
struct QuickSaveIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pin express"
    static let description = IntentDescription("Épingle l'endroit où vous êtes dans « À trier », sans ouvrir l'app. À activer dans Pinpin › Mon profil.")
    static let openAppWhenRun = false
    /// Utilisable sans déverrouiller l'iPhone (n'ouvre rien, ne montre aucune donnée).
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    init() {}

    func perform() async throws -> some IntentResult {
        #if PINPINPIN_APP
        try await QuickSave.run()
        #endif
        return .result()
    }
}

enum QuickSaveError: Error, CustomLocalizedStringResourceConvertible {
    case disabled
    case locationNotAuthorized
    case noLocation

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .disabled:
            "Pin express est désactivé. Activez-le dans Pinpin › Mon profil."
        case .locationNotAuthorized:
            "Ouvrez Pinpin une fois et autorisez la localisation."
        case .noLocation:
            "Position introuvable. Réessayez."
        }
    }
}
