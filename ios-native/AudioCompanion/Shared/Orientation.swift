import SwiftUI
import UIKit

/// The iPhone stays in portrait, except on the two screens made for landscape:
/// the timeline of a Notes version and Chop's "Découper". The iPad turns freely, as before.
final class AppDelegate: NSObject, UIApplicationDelegate {
    static var landscapeAllowed = false

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        if UIDevice.current.userInterfaceIdiom == .pad { return .all }
        return Self.landscapeAllowed ? .allButUpsideDown : .portrait
    }
}

@MainActor
enum Orientation {
    static var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    /// Allow or forbid landscape. Forbidding it while in landscape turns the screen back to portrait.
    static func allowLandscape(_ on: Bool) {
        guard isPhone, AppDelegate.landscapeAllowed != on else { return }
        AppDelegate.landscapeAllowed = on
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for w in scene.windows { w.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations() }
            if !on { scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) { _ in } }
        }
    }

    /// Turn the screen without waiting for the iPhone to be turned (the rotate button).
    static func turn(toLandscape: Bool) {
        guard isPhone else { return }
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: toLandscape ? .landscapeRight : .portrait)) { _ in }
        }
    }

    /// Close the keyboard (a field of the hidden portrait screen must not keep it).
    static func endEditing() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
