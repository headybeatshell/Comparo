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

    var body: some View {
        tabs
            .environmentObject(navigation)
            .environmentObject(badges)
            .tint(.ink)
            .preferredColorScheme(.light)
            .sheet(isPresented: $launch.showQuickPin) {
                QuickPinView()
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
                await refreshBadges()
            }
            .modifier(BadgeTriggers(pinCount: pins.count, pinlistCount: categories.count) {
                await refreshBadges()
            })
    }

    private var importAlertShown: Binding<Bool> {
        Binding(
            get: { importMessage != nil },
            set: { if !$0 { importMessage = nil } }
        )
    }

    private func refreshBadges() async {
        await badges.checkInstalledWidgets()
        badges.refresh(pins: pins)
    }

    /// Les deux onglets restent en mémoire (position de la carte, navigation).
    private var tabs: some View {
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
        .overlay(alignment: .top) { badgeToast }
        .animation(.spring(duration: 0.35), value: badges.announced)
    }

    @ViewBuilder
    private var badgeToast: some View {
        if let badge = badges.announced {
            BadgeToast(badge: badge)
                .padding(.top, Spacing.s)
                .transition(.move(edge: .top).combined(with: .opacity))
                .onTapGesture { badges.dismissAnnouncement() }
                .task(id: badge) {
                    try? await Task.sleep(for: .seconds(3))
                    badges.dismissAnnouncement()
                }
        }
    }

    private func handle(_ url: URL) {
        if url.scheme == PinLinks.scheme {
            // pinpinpin://new — depuis le widget de l'écran verrouillé
            if url.host() == "new" {
                BadgeEvent.usedWidget.record()
                launch.requestNewPin()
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
