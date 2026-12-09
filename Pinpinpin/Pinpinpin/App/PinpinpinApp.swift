import SwiftData
import SwiftUI

@main
struct PinpinpinApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var launch = PinLaunchRequest.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(launch)
        }
        .modelContainer(PinStore.container)
    }
}

/// Base de pins unique, partagée par l'interface et « Pin express » (qui peut
/// s'exécuter sans qu'aucune fenêtre ne soit ouverte).
@MainActor
enum PinStore {
    static let container: ModelContainer = {
        do {
            return try ModelContainer(for: Pin.self, PinCategory.self)
        } catch {
            fatalError("Impossible d'ouvrir la base de pins : \(error)")
        }
    }()
}
