import SwiftUI
import UIKit

/// État de navigation partagé (« Voir sur la carte » depuis une Pinlist…).
@MainActor
final class AppNavigation: ObservableObject {
    /// Demande d'affichage de la carte (« Voir sur la carte »), traitée par le board.
    @Published var isMapPresented = false
    /// Pinlist filtrée sur la carte (nil = tous les pins).
    @Published var mapFilterID: UUID?
    /// Demande d'ouverture de la pile « À trier » (activité de l'écran verrouillé), traitée par le board.
    @Published var isSortRequested = false

    /// Nombre d'écrans affichés qui masquent les boutons flottants (fiche pin…).
    @Published private var tabBarHideRequests = 0

    var isTabBarHidden: Bool { tabBarHideRequests > 0 }

    func hideTabBar() {
        tabBarHideRequests += 1
    }

    func showTabBar() {
        tabBarHideRequests = max(0, tabBarHideRequests - 1)
    }

    func showOnMap(_ category: PinCategory?) {
        mapFilterID = category?.id
        isMapPresented = true
    }
}

/// Garde le geste « balayer depuis le bord pour revenir » sur les écrans
/// dont la barre de navigation est masquée (boutons retour ronds de la charte).
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}
