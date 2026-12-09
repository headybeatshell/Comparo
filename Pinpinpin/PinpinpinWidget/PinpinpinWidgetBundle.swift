import SwiftUI
import WidgetKit

@main
struct PinpinpinWidgetBundle: WidgetBundle {
    var body: some Widget {
        PinButtonWidget()    // Widget écran verrouillé / écran d'accueil : ouvre « Nouveau pin »
        PinControl()         // Bouton de l'écran verrouillé / Centre de contrôle / bouton Action
        PinExpressWidget()   // Essai : épingle en un toucher, sans ouvrir l'app
        PinExpressControl()  // Essai : idem, en bouton
        NearbyPinWidget()    // « À 60 mètres » : le pin à rappel le plus proche
        SortLiveActivity()   // « C'est pinné » : ranger depuis l'écran verrouillé
    }
}
