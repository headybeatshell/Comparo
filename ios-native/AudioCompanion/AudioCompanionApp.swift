import SwiftUI

@main
struct AudioCompanionApp: App {
    @StateObject private var comparo = ComparoModel()

    var body: some Scene {
        WindowGroup {
            ComparoView()
                .environmentObject(comparo)
                .preferredColorScheme(.dark)
                // "Ouvrir dans Audio Companion" from Files, AirDrop, Mail…
                .onOpenURL { url in
                    guard url.isFileURL else { return }
                    comparo.loadNext(url)
                }
        }
    }
}
