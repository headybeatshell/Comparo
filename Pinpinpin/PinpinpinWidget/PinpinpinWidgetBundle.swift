import SwiftUI
import WidgetKit

@main
struct PinpinpinWidgetBundle: WidgetBundle {
    var body: some Widget {
        PinButtonWidget()   // Widget écran verrouillé / écran d'accueil
        PinControl()        // Bouton de l'écran verrouillé / Centre de contrôle (iOS 18)
    }
}
