import AppIntents
import SwiftUI
import WidgetKit

/// Contrôle iOS 18 : peut remplacer la lampe torche / l'appareil photo en bas
/// de l'écran verrouillé, aller dans le Centre de contrôle ou sur le bouton Action.
struct PinControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.example.pinpinpin.control") {
            ControlWidgetButton(action: NewPinIntent()) {
                Label("Nouveau pin", systemImage: "mappin.and.ellipse")
            }
        }
        .displayName("Nouveau pin")
        .description("Épinglez l'endroit où vous vous trouvez.")
    }
}
