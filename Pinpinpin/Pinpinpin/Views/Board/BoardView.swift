import SwiftData
import SwiftUI

/// Accueil : le board. Un pin = une carte, une Pinlist = un board.
/// En haut : logo, profil (badges), recherche, puis les Pinlists qui défilent.
/// En bas : carte, Pin, près de moi.
struct BoardView: View {
    @Query(sort: \Pin.createdAt, order: .reverse) private var pins: [Pin]
    @Query(sort: \PinCategory.createdAt, order: .reverse) private var categories: [PinCategory]

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var launch: PinLaunchRequest
    @EnvironmentObject private var navigation: AppNavigation

    @StateObject private var location = BoardLocation()
    @State private var path: [HomeRoute] = []
    @State private var filter: BoardFilter = .all
    @State private var nearMe = false
    /// La carte remplace la grille (bouton en bas à gauche).
    @State private var showsMap = false
    @State private var recenterRequest = 0
    @State private var showNewPinlist = false
    @State private var editing: PinCategory?
    @State private var deleting: PinCategory?
    @State private var showLocationDenied = false
    /// Carte centrée sur ce pin (« Y aller » d'un rappel).
    @State private var mapFocusID: UUID?
    /// Pinlists dont la cloche est active (rappels, gardés sur l'iPhone).
    @State private var remindersOn: Set<UUID> = ReminderStore.enabledPinlists
    /// Message de 3 secondes au-dessus des boutons du bas.
    @State private var toast: String?
    /// Pinlist dont on demande les accès, après la phrase d'explication.
    @State private var askingReminders: PinCategory?
    @State private var showRemindersBlocked = false
    @State private var permission = ReminderPermission()
    @ObservedObject private var router = PinRouter.shared
    @ObservedObject private var cloud = CloudSharing.shared

    // MARK: Données

    /// Pinlists créées (les plus récentes d'abord), puis les cinq d'origine dans leur ordre.
    private var orderedLists: [PinCategory] {
        let created = categories.filter { $0.originKey == nil }
        let originals = categories
            .filter { $0.originKey != nil }
            .sorted { (DefaultCategories.order(of: $0.originKey) ?? 0) < (DefaultCategories.order(of: $1.originKey) ?? 0) }
        return created + originals
    }

    private var selectedCategory: PinCategory? {
        guard case .pinlist(let id) = filter else { return nil }
        return categories.first { $0.id == id }
    }

    private var toSortCount: Int {
        pins.filter { $0.category == nil }.count
    }

    /// Pins du board : récents d'abord, ou du plus proche au plus lointain en mode « près de moi ».
    private var visiblePins: [Pin] {
        var list = pins
        if let category = selectedCategory {
            list = list.filter { $0.category?.id == category.id }
        }
        if nearMe, location.location != nil {
            list.sort { (location.distance(to: $0) ?? .infinity) < (location.distance(to: $1) ?? .infinity) }
        }
        return list
    }

    /// Les pins qui ont un lieu : la carte et « Près de moi » laissent de côté vidéos et titres.
    private var placedPins: [Pin] {
        visiblePins.filter(\.hasLocation)
    }

    // MARK: Vue

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if showsMap {
                    VStack(alignment: .leading, spacing: 0) {
                        topBar
                        BoardMapView(pins: placedPins, location: location.location,
                                     recenterRequest: recenterRequest, focusPinID: mapFocusID) { pin in
                            path.append(.pin(pin))
                        }
                        .padding(.top, Spacing.m)
                        .ignoresSafeArea(edges: .bottom)
                    }
                    .padding(.top, Spacing.s)
                    .transition(.opacity)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            topBar
                            content
                                .padding(.horizontal, Board.margin)
                                .padding(.top, Spacing.l)
                        }
                        .padding(.top, Spacing.s)
                    }
                    .contentMargins(.bottom, Spacing.tabBarClearance + 20, for: .scrollContent)
                    .transition(.opacity)
                }
            }
            .background(.paper)
            .overlay { bottomFade }
            .overlay(alignment: .bottom) {
                VStack(spacing: Spacing.m) {
                    if let toast {
                        ToastMessage(text: toast)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    floatingButtons
                }
                .animation(reduceMotion ? nil : .spring(duration: 0.35), value: toast)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .pin(let pin):
                    PinDetailView(pin: pin)
                case .pinlist(let category):
                    PinlistDetailView(scope: .category(category))
                case .toSort:
                    SortView()
                case .search:
                    SearchView()
                case .profile:
                    ProfileView()
                }
            }
        }
        .sheet(isPresented: $showNewPinlist) {
            CategoryEditorView(category: nil) { created in
                setFilter(.pinlist(created.id))
            }
        }
        .sheet(item: $editing) { category in
            CategoryEditorView(category: category)
        }
        // Pinlist à plusieurs : « Inviter » (bouton, avatars, ou juste après la création).
        .sheet(isPresented: invitingShown) {
            if let category = categories.first(where: { $0.id == cloud.invitePinlistID }) {
                InviteSheet(category: category)
            }
        }
        .alert("Pinlist à plusieurs", isPresented: cloudAlertShown) {
            Button("OK") {}
        } message: {
            Text(cloud.alert ?? "")
        }
        .confirmationDialog("Supprimer « \(deleting?.name ?? "") » ?",
                            isPresented: deleteDialogShown, titleVisibility: .visible,
                            presenting: deleting) { category in
            Button("Supprimer la Pinlist seulement", role: .destructive) {
                delete(category, includingPins: false)
            }
            Button("Supprimer la Pinlist et ses \(countLabel(category.pinCount, "pin"))", role: .destructive) {
                delete(category, includingPins: true)
            }
        } message: { _ in
            Text("Si vous gardez les pins, ils passeront dans « À trier ».")
        }
        .alert("Position désactivée", isPresented: $showLocationDenied) {
            Button("Ouvrir les Réglages") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Pour vous situer sur la carte, Pinpin a besoin de votre position. Autorisez-la dans Réglages › Pinpin › Position.")
        }
        .task { location.start() }
        .task(id: toast) {
            guard toast != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            toast = nil
        }
        .alert("Te prévenir en passant", isPresented: askingRemindersShown, presenting: askingReminders) { category in
            Button("Continuer") { Task { await askAccessAndEnable(category) } }
            Button("Pas maintenant", role: .cancel) {}
        } message: { _ in
            Text("Quand tu passes à moins de \(Int(ReminderRules.radius)) m d'un pin de cette Pinlist, Pinpin t'envoie une notification. Pour cela, il a besoin de ta position « Toujours », même app fermée. Tout se calcule sur ton iPhone : ta position n'est envoyée nulle part.")
        }
        .alert("Rappels indisponibles", isPresented: $showRemindersBlocked) {
            Button("Ouvrir les Réglages", action: openSettings)
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Les rappels ont besoin de la position « Toujours » et des notifications. Autorise-les dans Réglages › Pinpin.")
        }
        .onReceive(router.$openPin) { id in
            // Notification ou widget : la fiche du pin.
            guard let id else { return }
            router.openPin = nil
            if let pin = pins.first(where: { $0.id == id }) {
                showsMap = false
                path = [.pin(pin)]
            }
        }
        .onReceive(router.$showOnMap) { id in
            // « Y aller » d'un rappel : la carte, centrée sur le pin.
            guard let id else { return }
            router.showOnMap = nil
            path.removeAll()
            setFilter(.all)
            mapFocusID = id
            setShowsMap(true)
        }
        .onChange(of: navigation.isSortRequested) { _, requested in
            // Activité « C'est pinné » touchée : la pile « À trier ».
            guard requested else { return }
            navigation.isSortRequested = false
            showsMap = false
            path = [.toSort]
        }
        .onChange(of: navigation.isMapPresented) { _, requested in
            // « Voir sur la carte » (appui long sur une Pinlist…) : la carte, filtrée.
            guard requested else { return }
            navigation.isMapPresented = false
            path.removeAll()
            setFilter(navigation.mapFilterID.map { .pinlist($0) } ?? .all)
            setShowsMap(true)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { location.start() } else { location.stop() }
        }
        .onChange(of: categories.map(\.id)) { _, ids in
            // Pinlist supprimée : retour à « Tout ».
            if case .pinlist(let id) = filter, !ids.contains(id) { setFilter(.all) }
        }
    }

    // MARK: En-tête

    /// Logo, profil, recherche, puis les Pinlists (communs à la grille et à la carte).
    private var topBar: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, Board.margin)
            BoardTabs(lists: orderedLists, selection: filterBinding,
                      onNew: { showNewPinlist = true },
                      onEdit: { editing = $0 },
                      onShowOnMap: { navigation.showOnMap($0) },
                      onDelete: { deleting = $0 })
                .padding(.top, Spacing.l)
        }
    }

    private var header: some View {
        HStack(spacing: Spacing.m) {
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(height: 34)
                .accessibilityLabel("Pinpin")
                .accessibilityAddTraits(.isHeader)
            Spacer()
            RoundButton(systemImage: "person", size: 50, accessibilityLabel: "Mon profil et mes badges") {
                path.append(.profile)
            }
            RoundButton(systemImage: "magnifyingglass", size: 50, accessibilityLabel: "Rechercher") {
                path.append(.search)
            }
        }
    }

    // MARK: Contenu

    @ViewBuilder
    private var content: some View {
        if let category = selectedCategory {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if visiblePins.isEmpty {
                    emptyPinlist(category)
                } else {
                    PinlistBanner(category: category, pins: placedPins) {
                        navigation.showOnMap(category)
                    }
                    pinlistBar(category)
                    pinsView(showToSort: false)
                }
            }
        } else if pins.isEmpty {
            emptyBoard
        } else {
            pinsView(showToSort: toSortCount > 0)
        }
    }

    /// La grille, ou « Près de moi » : par distance, ou pourquoi ce n'est pas possible.
    @ViewBuilder
    private func pinsView(showToSort: Bool) -> some View {
        if nearMe {
            if location.status == .denied || location.status == .restricted {
                NearMeLocationOff(onOpenSettings: openSettings, onBack: { setNearMe(false) })
                    .transition(.opacity)
            } else if let here = location.location {
                NearMeBoard(pins: placedPins, location: here) { pin in
                    path.append(.pin(pin))
                }
            } else {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    Label("Recherche de votre position…", systemImage: "location")
                        .pinFont(.boardBody)
                        .foregroundStyle(.muted)
                    grid(showToSort: showToSort)
                }
            }
        } else {
            grid(showToSort: showToSort)
        }
    }

    private func grid(showToSort: Bool) -> some View {
        MasonryLayout(columns: 2, spacing: Board.gap) {
            if showToSort {
                Button {
                    path.append(.toSort)
                } label: {
                    ToSortCard(count: toSortCount)
                }
                .buttonStyle(BoardCardButtonStyle())
                .transition(.opacity)
            }
            ForEach(visiblePins) { pin in
                Button {
                    path.append(.pin(pin))
                } label: {
                    BoardPinCard(pin: pin, distance: distanceText(for: pin))
                }
                .buttonStyle(BoardCardButtonStyle())
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
    }

    /// Pinlist vide : son image, et l'endroit où se posera le premier pin.
    private func emptyPinlist(_ category: PinCategory) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            ImageArt(image: category.coverImage, seed: category.id.stableSeed, small: false)
                .frame(maxWidth: .infinity)
                .frame(height: 260)
                .clipShape(RoundedRectangle(cornerRadius: Board.radius, style: .continuous))
                .accessibilityHidden(true)
            Text(category.visibility.label)
                .pinFont(.boardBody)
                .foregroundStyle(.muted)
            Text("Le premier pin se posera ici.")
                .pinFont(.cardName)
                .foregroundStyle(.ink)
        }
    }

    private func pinlistBar(_ category: PinCategory) -> some View {
        HStack {
            if category.visibility == .shared {
                // À plusieurs : les membres à la place du nombre de pins ; un toucher ouvre « Inviter ».
                Button {
                    cloud.invitePinlistID = category.id
                } label: {
                    HStack(spacing: Spacing.s) {
                        MemberStack(members: category.members)
                        Text(countLabel(max(category.members.count, 1), "membre"))
                            .pinFont(.boardBody)
                            .foregroundStyle(.muted)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
            } else {
                Text("\(countLabel(visiblePins.count, "pin")) · \(category.visibility.label)")
                    .pinFont(.boardBody)
                    .foregroundStyle(.muted)
            }
            Spacer()
            reminderBell(category)
            if category.visibility == .shared {
                Button {
                    cloud.invitePinlistID = category.id
                } label: {
                    Label("Inviter", systemImage: "person.badge.plus")
                        .pinFont(.bodyStrong)
                        .foregroundStyle(.ink)
                        .padding(.horizontal, 18)
                        .frame(minHeight: Spacing.tapTarget)
                        .background(.white, in: Capsule())
                }
                .buttonStyle(.plain)
            } else {
                shareMenu(category)
            }
        }
    }

    private func shareMenu(_ category: PinCategory) -> some View {
            Menu {
                ShareLink(item: PinPackageFile(name: category.name,
                                               package: PinPackage(pins: visiblePins, categories: [category])),
                          preview: SharePreview(category.name)) {
                    Label("Avec un ami Pinpin", systemImage: "square.and.arrow.up")
                }
                ShareLink(item: SharedText(text: ShareText.text(title: category.name, pins: visiblePins)),
                          preview: SharePreview(category.name)) {
                    Label("En liens Plans", systemImage: "link")
                }
            } label: {
                Label("Partager", systemImage: "square.and.arrow.up")
                    .pinFont(.bodyStrong)
                    .foregroundStyle(.ink)
                    .padding(.horizontal, 18)
                    .frame(minHeight: Spacing.tapTarget)
                    .background(.white, in: Capsule())
            }
    }

    private var emptyBoard: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("Votre board est vide.")
                .pinFont(.cardName)
                .foregroundStyle(.ink)
            Text("Touchez le bouton jaune pour épingler l'endroit où vous êtes. Chaque pin devient une carte ici.")
                .pinFont(.boardBody)
                .foregroundStyle(.muted)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: Board.radius, style: .continuous))
    }

    // MARK: Boutons flottants

    private var floatingButtons: some View {
        HStack(spacing: 28) {
            Button {
                setShowsMap(!showsMap)
            } label: {
                Group {
                    if showsMap {
                        BoardGlyph().frame(width: 22, height: 22)
                    } else {
                        Image(systemName: "map").font(.system(size: 22, weight: .regular))
                    }
                }
                .foregroundStyle(Color.ink)
                .frame(width: 56, height: 56)
                .background(Color.white, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showsMap ? "Board" : "Carte")
            Button {
                // Depuis une Pinlist, le nouveau pin la présélectionne.
                launch.requestNewPin(in: selectedCategory?.id)
            } label: {
                BrandPinMark(width: 42)
                    .foregroundStyle(Color.ink)
                    .frame(width: 84, height: 84)
                    .background(.pinYellow, in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.8), lineWidth: 4))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Nouveau pin")
            Button(action: toggleNearMe) {
                Image(systemName: "location")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(nearMe && !showsMap ? Color.white : Color.ink)
                    .frame(width: 56, height: 56)
                    .background(nearMe && !showsMap ? Color.ink : Color.white, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showsMap ? "Me localiser" : "Près de moi")
            .accessibilityAddTraits(nearMe && !showsMap ? .isSelected : [])
        }
        .padding(.bottom, Spacing.s)
        .frame(maxWidth: .infinity)
    }

    /// Fondu : les cartes passent doucement sous les boutons, jusqu'au bas de l'écran
    /// (barre d'accueil comprise).
    private var bottomFade: some View {
        LinearGradient(stops: [.init(color: Color.paper.opacity(0), location: 0),
                               .init(color: Color.paper.opacity(0.9), location: 0.55),
                               .init(color: Color.paper, location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .frame(height: 140)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea(edges: .bottom)
            .opacity(showsMap ? 0 : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: Actions

    private var filterBinding: Binding<BoardFilter> {
        Binding(get: { filter }, set: { setFilter($0) })
    }

    /// Change de Pinlist : les cartes se réorganisent en douceur (sans animation si réduite).
    private func setFilter(_ newValue: BoardFilter) {
        guard newValue != filter else { return }
        if reduceMotion {
            filter = newValue
        } else {
            withAnimation(.spring(duration: 0.45, bounce: 0.12)) { filter = newValue }
        }
    }

    private func setShowsMap(_ value: Bool) {
        if !value { mapFocusID = nil }
        if reduceMotion { showsMap = value } else { withAnimation(.easeInOut(duration: 0.25)) { showsMap = value } }
    }

    private func toggleNearMe() {
        // Sur la carte, le bouton recentre sur la position.
        if showsMap {
            switch location.status {
            case .notDetermined: location.requestAccess()
            case .denied, .restricted: showLocationDenied = true
            default: recenterRequest += 1
            }
            return
        }
        if nearMe {
            setNearMe(false)
            return
        }
        // Sans autorisation, « Près de moi » s'ouvre quand même et explique pourquoi.
        if location.status == .notDetermined {
            location.requestAccess()
        } else {
            location.start()
        }
        setNearMe(true)
    }

    private func setNearMe(_ value: Bool) {
        if reduceMotion {
            nearMe = value
        } else {
            withAnimation(.spring(duration: 0.45, bounce: 0.12)) { nearMe = value }
        }
    }

    // MARK: Rappels

    private func reminderBell(_ category: PinCategory) -> some View {
        let isOn = remindersOn.contains(category.id)
        return RoundButton(systemImage: "bell", style: isOn ? .yellow : .card, size: Spacing.tapTarget,
                           accessibilityLabel: isOn ? "Rappels actifs" : "Rappels coupés") {
            Task { await toggleReminders(category) }
        }
        .accessibilityHint(isOn ? "Coupe les rappels de cette Pinlist"
                                : "Te prévient quand tu passes près d'un de ces pins")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var askingRemindersShown: Binding<Bool> {
        Binding(get: { askingReminders != nil }, set: { if !$0 { askingReminders = nil } })
    }

    private func toggleReminders(_ category: PinCategory) async {
        if remindersOn.contains(category.id) {
            setReminders(false, for: category)
            return
        }
        switch await permission.state() {
        case .ready: setReminders(true, for: category)
        case .needsAsking: askingReminders = category
        case .blocked: showRemindersBlocked = true
        }
    }

    private func askAccessAndEnable(_ category: PinCategory) async {
        switch await permission.request() {
        case .ready: setReminders(true, for: category)
        default: showRemindersBlocked = true
        }
    }

    private func setReminders(_ on: Bool, for category: PinCategory) {
        ReminderStore.setEnabled(on, for: category.id)
        remindersOn = ReminderStore.enabledPinlists
        let count = category.pinCount
        if on {
            toast = count == 1
                ? "Tu seras prévenu en passant à moins de \(Int(ReminderRules.radius)) m de ce pin."
                : "Tu seras prévenu en passant à moins de \(Int(ReminderRules.radius)) m de ces \(count) pins."
        } else {
            toast = "Plus de rappels pour \(category.name)."
        }
        Task { await ProximityReminders.shared.refresh() }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }

    private func distanceText(for pin: Pin) -> String? {
        DistanceText.from(location.location, to: pin)
    }

    private var invitingShown: Binding<Bool> {
        Binding(get: { cloud.invitePinlistID != nil && !showNewPinlist && editing == nil },
                set: { if !$0 { cloud.invitePinlistID = nil } })
    }

    private var cloudAlertShown: Binding<Bool> {
        Binding(get: { cloud.alert != nil }, set: { if !$0 { cloud.alert = nil } })
    }

    private var deleteDialogShown: Binding<Bool> {
        Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
    }

    private func delete(_ category: PinCategory, includingPins: Bool) {
        if includingPins { (category.pins ?? []).forEach { context.delete($0) } }
        if selectedCategory?.id == category.id { setFilter(.all) }
        ReminderStore.setEnabled(false, for: category.id)
        remindersOn = ReminderStore.enabledPinlists
        CloudSharing.shared.deleted(zoneName: category.cloudZoneName, owner: category.cloudZoneOwner)
        context.delete(category)
        try? context.save()
    }
}

/// Léger enfoncement au toucher, sans changer de couleur.
struct BoardCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - Onglets de Pinlists

/// Tout, les Pinlists créées, les cinq d'origine, puis « + ». Appui long : modifier, voir sur la carte, supprimer.
struct BoardTabs: View {
    let lists: [PinCategory]
    @Binding var selection: BoardFilter
    let onNew: () -> Void
    let onEdit: (PinCategory) -> Void
    let onShowOnMap: (PinCategory) -> Void
    let onDelete: (PinCategory) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 22) {
                    tab(title: "Tout", filter: .all, circle: .pinGreen, wedge: .pinYellow)
                        .id(BoardFilter.all)
                    ForEach(lists) { category in
                        tab(title: category.name, filter: .pinlist(category.id),
                            circle: Color(hex: category.colorHex), wedge: .ink)
                            .id(BoardFilter.pinlist(category.id))
                            .contextMenu {
                                Button { onEdit(category) } label: {
                                    Label("Modifier la Pinlist", systemImage: "pencil")
                                }
                                Button { onShowOnMap(category) } label: {
                                    Label("Voir sur la carte", systemImage: "map")
                                }
                                Button(role: .destructive) { onDelete(category) } label: {
                                    Label("Supprimer la Pinlist", systemImage: "trash")
                                }
                            }
                    }
                    Button(action: onNew) {
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .regular))
                            .foregroundStyle(.ink)
                            .frame(width: Spacing.tapTarget, height: Spacing.tapTarget)
                            .background(.white, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Nouvelle Pinlist")
                }
                .padding(.horizontal, Board.margin)
            }
            .onChange(of: selection) { _, newValue in
                withAnimation { proxy.scrollTo(newValue, anchor: .center) }
            }
        }
    }

    private func tab(title: String, filter: BoardFilter, circle: Color, wedge: Color) -> some View {
        let isSelected = selection == filter
        return Button {
            selection = filter
        } label: {
            HStack(spacing: Spacing.s) {
                if isSelected {
                    TwoToneMark(circle: circle, wedge: wedge, width: 32)
                        .transition(.scale.combined(with: .opacity))
                }
                Text(title)
                    .pinFont(.tab)
                    .foregroundStyle(isSelected ? Color.ink : Color.muted.opacity(0.75))
                    .lineLimit(1)
            }
            .frame(minHeight: Spacing.tapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#if DEBUG
#Preview("Board") {
    BoardView()
        .environmentObject(AppNavigation())
        .environmentObject(BadgeCenter())
        .environmentObject(PinLaunchRequest.shared)
        .modelContainer(PreviewData.container)
}
#endif
