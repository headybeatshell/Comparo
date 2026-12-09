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
///
/// L'emplacement est fixé à celui d'origine (Application Support/default.store) : sans cela,
/// SwiftData irait chercher la base dans le dossier de l'App Group dès que l'app en a un,
/// et ne trouverait pas les pins existants.
enum PinStore {
    static let url = URL.applicationSupportDirectory.appending(path: "default.store")

    static let container: ModelContainer = {
        do {
            try? FileManager.default.createDirectory(at: .applicationSupportDirectory,
                                                     withIntermediateDirectories: true)
            let configuration = ModelConfiguration(url: url, cloudKitDatabase: .none)
            return try ModelContainer(for: Pin.self, PinCategory.self, configurations: configuration)
        } catch {
            fatalError("Impossible d'ouvrir la base de pins : \(error)")
        }
    }()
}
