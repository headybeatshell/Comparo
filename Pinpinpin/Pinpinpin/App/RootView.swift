import SwiftData
import SwiftUI

struct RootView: View {
    @EnvironmentObject private var launch: PinLaunchRequest
    @Environment(\.modelContext) private var context
    @State private var importMessage: String?
    @StateObject private var navigation = AppNavigation()

    var body: some View {
        // Les deux onglets restent en mémoire (position de la carte, navigation).
        ZStack {
            PinMapView()
                .opacity(navigation.tab == .map ? 1 : 0)
                .allowsHitTesting(navigation.tab == .map)
                .accessibilityHidden(navigation.tab != .map)
            HomeView()
                .opacity(navigation.tab == .pinlists ? 1 : 0)
                .allowsHitTesting(navigation.tab == .pinlists)
                .accessibilityHidden(navigation.tab != .pinlists)
        }
        .overlay(alignment: .bottom) {
            if !navigation.isTabBarHidden {
                FloatingTabBar(selection: $navigation.tab) {
                    launch.requestNewPin()
                }
                .padding(.bottom, 28)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea(edges: .bottom)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: navigation.isTabBarHidden)
        .environmentObject(navigation)
        .tint(.pinRed)
        .preferredColorScheme(.light)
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
            DefaultCategories.migrateToBrandPaletteIfNeeded(in: context)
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
                importMessage = "Vous aviez déjà tous ces pins."
            default:
                importMessage = "Ajoutés : \(countLabel(result.newPins, "pin")) et \(countLabel(result.newCategories, "Pinlist"))."
            }
        } catch {
            importMessage = "Impossible de lire ce fichier."
        }
    }
}

#if DEBUG
#Preview("App") {
    RootView()
        .environmentObject(PinLaunchRequest.shared)
        .modelContainer(PreviewData.container)
}
#endif
