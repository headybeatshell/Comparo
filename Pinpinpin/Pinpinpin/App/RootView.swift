import Combine
import SwiftData
import SwiftUI

struct RootView: View {
    @EnvironmentObject private var launch: PinLaunchRequest
    @Environment(\.modelContext) private var context
    @State private var importMessage: String?
    @StateObject private var navigation = AppNavigation()
    @StateObject private var badges = BadgeCenter()
    @Query private var pins: [Pin]
    @Query private var categories: [PinCategory]
    @Environment(\.scenePhase) private var scenePhase
    /// L'aide des premiers pas a été vue (nouveau repère : montrée une fois à tous, nouveaux et anciens).
    @AppStorage("help.seen.v1") private var helpSeen = false

    var body: some View {
        content
            .environmentObject(navigation)
            .environmentObject(badges)
            .tint(.ink)
            .preferredColorScheme(.light)
            .sheet(isPresented: quickPinShown) {
                QuickPinView(preselectedID: launch.preselectedCategoryID)
            }
            .onOpenURL(perform: handle)
            .alert("Import", isPresented: importAlertShown) {
                Button("OK") {}
            } message: {
                Text(importMessage ?? "")
            }
            .task {
                DefaultCategories.migrateToBrandPaletteIfNeeded(in: context)
                DefaultCategories.migrateToPinpinPaletteIfNeeded(in: context)
                DefaultCategories.seedIfNeeded(in: context)
                DefaultCategories.markOriginalsIfNeeded(in: context)
                DefaultCategories.migrateToSixColorsIfNeeded(in: context)
                ShareInboxImporter.importPending(into: context)
                ShareInboxImporter.savePinlists(categories)
                await refreshBadges()
            }
            // « Ajouter à Pinpin » : les pins partagés depuis une autre app arrivent au retour dans l'app.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { ShareInboxImporter.importPending(into: context) }
                if phase == .background { ShareInboxImporter.savePinlists(categories) }
            }
            .onChange(of: pinlistSignature) { ShareInboxImporter.savePinlists(categories) }
            .modifier(BadgeTriggers(pinCount: pins.count, pinlistCount: categories.count) {
                await refreshBadges()
            })
            // Rappels : nouvelles zones quand un pin arrive, part ou change de Pinlist.
            .onChange(of: reminderSignature) {
                Task { await ProximityReminders.shared.refresh() }
            }
    }

    /// Avant l'aide, rien d'autre : le board (qui demande la position) n'est pas encore créé.
    @ViewBuilder
    private var content: some View {
        if helpSeen {
            tabs
                .transition(.opacity)
        } else {
            HelpView(mode: .firstLaunch) {
                withAnimation(.easeInOut(duration: 0.3)) { helpSeen = true }
            }
            .transition(.opacity)
        }
    }

    /// Pin express demandé pendant l'aide : la feuille s'ouvre juste après.
    private var quickPinShown: Binding<Bool> {
        Binding(get: { launch.showQuickPin && helpSeen },
                set: { launch.showQuickPin = $0 })
    }

    private var importAlertShown: Binding<Bool> {
        Binding(
            get: { importMessage != nil },
            set: { if !$0 { importMessage = nil } }
        )
    }

    /// Change quand une Pinlist est ajoutée, supprimée, renommée ou change de couleur.
    private var pinlistSignature: Int {
        var hasher = Hasher()
        for category in categories {
            hasher.combine(category.id)
            hasher.combine(category.name)
            hasher.combine(category.colorHex)
        }
        return hasher.finalize()
    }

    /// Change dès qu'un pin est ajouté, supprimé, déplacé ou change de Pinlist.
    private var reminderSignature: Int {
        var hasher = Hasher()
        for pin in pins {
            hasher.combine(pin.id)
            hasher.combine(pin.category?.id)
            hasher.combine(pin.latitude)
            hasher.combine(pin.longitude)
        }
        return hasher.finalize()
    }

    private func refreshBadges() async {
        await badges.checkInstalledWidgets()
        badges.refresh(pins: pins)
    }

    /// Le board est l'accueil ; la carte en est un mode (bouton carte, en bas à gauche).
    private var tabs: some View {
        BoardView()
            .overlay { badgeScreen }
            .animation(.easeInOut(duration: 0.3), value: badges.announced)
    }

    /// Un badge débloqué : écran plein dans sa couleur ; « Continuer » passe au suivant.
    @ViewBuilder
    private var badgeScreen: some View {
        if let badge = badges.announced {
            BadgeUnlockedView(badge: badge) {
                badges.dismissAnnouncement()
            }
            .id(badge)
            .transition(.opacity)
            .zIndex(1)
        }
    }

    private func handle(_ url: URL) {
        if url.scheme == PinLinks.scheme {
            // pinpinpin://new — depuis le widget de l'écran verrouillé
            if url.host() == "new" {
                BadgeEvent.usedWidget.record()
                launch.requestNewPin()
            }
            // pinpinpin://pin/<id> — widget « À 60 mètres »
            if url.host() == "pin", let id = UUID(uuidString: url.lastPathComponent) {
                // « Ouvrir Pinpin » depuis l'extension : le pin est peut-être encore dans la boîte.
                if ShareInboxImporter.importPending(into: context).isEmpty {
                    PinRouter.shared.openPin = id
                } else {
                    // Laisse le board voir le nouveau pin avant d'ouvrir sa fiche.
                    Task {
                        try? await Task.sleep(for: .milliseconds(400))
                        PinRouter.shared.openPin = id
                    }
                }
            }
            // pinpinpin://sort — en touchant l'activité « C'est pinné »
            if url.host() == "sort" {
                navigation.isSortRequested = true
            }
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

/// Relance le calcul des badges quand les pins ou Pinlists changent, quand une action
/// est enregistrée (partage, widget…) et au retour dans l'app.
private struct BadgeTriggers: ViewModifier {
    let pinCount: Int
    let pinlistCount: Int
    let refresh: () async -> Void

    @Environment(\.scenePhase) private var scenePhase

    private var defaultsChanged: AnyPublisher<Notification, Never> {
        NotificationCenter.default
            .publisher(for: UserDefaults.didChangeNotification)
            .receive(on: RunLoop.main)
            .eraseToAnyPublisher()
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: pinCount) { Task { await refresh() } }
            .onChange(of: pinlistCount) { Task { await refresh() } }
            .onReceive(defaultsChanged) { _ in Task { await refresh() } }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await refresh() } }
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
