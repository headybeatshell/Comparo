import SwiftData
import SwiftUI

struct RootView: View {
    @EnvironmentObject private var launch: PinLaunchRequest
    @Environment(\.modelContext) private var context
    @State private var importMessage: String?

    var body: some View {
        TabView {
            PinMapView()
                .tabItem { Label("Carte", systemImage: "map") }
            PinListView()
                .tabItem { Label("Liste", systemImage: "list.bullet") }
        }
        .tint(.accentColor)
        .sheet(isPresented: $launch.showQuickPin) {
            QuickPinView()
        }
        .onOpenURL(perform: handle)
        .alert("Import", isPresented: Binding(
            get: { importMessage != nil },
            set: { if !$0 { importMessage = nil } }
        )) {
            Button("OK") {}
        } message: {
            Text(importMessage ?? "")
        }
        .task {
            DefaultCategories.seedIfNeeded(in: context)
        }
    }

    private func handle(_ url: URL) {
        if url.scheme == PinLinks.scheme {
            // pinpinpin://new — depuis le widget de l'écran verrouillé
            if url.host() == "new" { launch.requestNewPin() }
            return
        }
        guard url.isFileURL else { return }
        do {
            let result = try PinImporter.importFile(at: url, into: context)
            switch (result.newPins, result.newCategories) {
            case (0, 0):
                importMessage = "Tu avais déjà tous ces pins."
            default:
                importMessage = "\(result.newPins) pin(s) et \(result.newCategories) catégorie(s) ajoutés."
            }
        } catch {
            importMessage = "Impossible de lire ce fichier."
        }
    }
}
