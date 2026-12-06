import AppIntents
import SwiftUI
import WidgetKit

/// Contrôle iOS 18 : peut remplacer la lampe torche / l'appareil photo en bas
/// de l'écran verrouillé, aller dans le Centre de contrôle ou sur le bouton Action.
struct PinControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: WidgetKinds.control) {
            ControlWidgetButton(action: NewPinIntent()) {
                Label {
                    Text("Nouveau pin")
                } icon: {
                    BrandSymbol.image()
                }
            }
        }
        .displayName("Nouveau pin")
        .description("Épinglez l'endroit où vous vous trouvez.")
    }
}

/// Pin express (essai) : épingle tout de suite dans « À trier », sans ouvrir l'app.
struct PinExpressControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: WidgetKinds.expressControl) {
            ControlWidgetButton(action: QuickSaveIntent()) {
                Label {
                    Text("Pin express")
                } icon: {
                    BrandSymbol.image(filled: true)
                }
            }
        }
        .displayName("Pin express")
        .description("Épingle l'endroit où vous êtes dans « À trier », sans ouvrir l'app. À activer dans Pinpinpin › Mon profil.")
    }
}
