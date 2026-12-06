import SwiftUI
import UIKit

/// État de navigation partagé entre les onglets (« Voir sur la carte » depuis une Pinlist…).
@MainActor
final class AppNavigation: ObservableObject {
    @Published var tab: AppTab = .pinlists
    /// Pinlist filtrée sur la carte (nil = tous les pins).
    @Published var mapFilterID: UUID?

    /// Nombre d'écrans affichés qui masquent la barre d'onglets (fiche pin…).
    @Published private var tabBarHideRequests = 0

    var isTabBarHidden: Bool { tabBarHideRequests > 0 }

    func hideTabBar() {
        tabBarHideRequests += 1
    }

    func showTabBar() {
        tabBarHideRequests = max(0, tabBarHideRequests - 1)
    }

    func showOnMap(_ category: PinCategory) {
        mapFilterID = category.id
        tab = .map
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
