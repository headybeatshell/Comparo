import AppIntents
import Foundation
import Combine

/// Liens profonds de l'app, partagés entre l'app et le widget.
enum PinLinks {
    static let scheme = "pinpinpin"
    /// Ouvre directement l'écran « Nouveau pin ».
    static let newPin = URL(string: "pinpinpin://new")!
}

/// Identifiants des widgets, partagés pour que l'app puisse vérifier lesquels sont installés.
enum WidgetKinds {
    static let button = "PinButtonWidget"
    static let control = "com.bananapp.pinpinpin.control"
    static let express = "PinExpressWidget"
    static let expressControl = "com.bananapp.pinpinpin.express"
    static let nearby = "NearbyPinWidget"
}

/// Clé du badge « Toujours prêt » : le geste rapide a été utilisé.
enum QuickPinUsage {
    static let key = "badges.event.usedWidget"
}

/// Demande d'ouverture de l'écran « Nouveau pin ».
/// Ce fichier est compilé dans l'app ET dans le widget : quand l'intent tourne
/// dans l'app (openAppWhenRun), il bascule ce drapeau que RootView observe.
@MainActor
final class PinLaunchRequest: ObservableObject {
    static let shared = PinLaunchRequest()
    @Published var showQuickPin = false
    /// Pinlist à présélectionner (« Nouveau pin » ouvert depuis une Pinlist).
    @Published var preselectedCategoryID: UUID?

    func requestNewPin(in categoryID: UUID? = nil) {
        preselectedCategoryID = categoryID
        showQuickPin = true
    }
}

/// Intent « Nouveau pin » : utilisé par le contrôle de l'écran verrouillé /
/// Centre de contrôle (iOS 18), le bouton Action, Siri et Raccourcis.
struct NewPinIntent: AppIntent {
    static let title: LocalizedStringResource = "Nouveau pin"
    static let description = IntentDescription("Épinglez l'endroit où vous vous trouvez.")
    static let openAppWhenRun = true

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        if !UserDefaults.standard.bool(forKey: QuickPinUsage.key) {
            UserDefaults.standard.set(true, forKey: QuickPinUsage.key)
        }
        PinLaunchRequest.shared.requestNewPin()
        return .result()
    }
}
