import MapKit
import SwiftData
import SwiftUI

/// Fiche d'un pin : une grande carte qui se retourne (l'image d'un côté, le plan de l'autre),
/// puis le nom, la Pinlist, la distance, l'adresse et la note. En bas : « Y aller » et « Partager ».
struct PinDetailView: View {
    @Bindable var pin: Pin

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var navigation: AppNavigation
    @Query(sort: \PinCategory.name) private var categories: [PinCategory]
    @Query private var allPins: [Pin]
    @StateObject private var location = BoardLocation()

    /// 0 : l'image ; 180 : le plan.
    @State private var flipAngle: Double = 0
    @State private var confirmDelete = false
    @State private var addingPlace = false

    private let cardHeight: CGFloat = 460

    private var showsPlan: Bool { flipAngle >= 90 }

    private var orderedLists: [PinCategory] {
        let created = categories.filter { $0.originKey == nil }
        let originals = categories
            .filter { $0.originKey != nil }
            .sorted { (DefaultCategories.order(of: $0.originKey) ?? 0) < (DefaultCategories.order(of: $1.originKey) ?? 0) }
        return created + originals
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                flipCard
                details
                    .padding(.horizontal, Spacing.xs)
                    .padding(.top, Spacing.xl)
            }
            .padding(.horizontal, Board.margin)
            .padding(.top, Spacing.s)
            .padding(.bottom, Spacing.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.paper)
        .safeAreaInset(edge: .bottom) { bottomBar }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { navigation.hideTabBar() }
        .onDisappear { navigation.showTabBar() }
        .task { location.start() }
        .sheet(isPresented: $addingPlace) {
            AddPlaceSheet(pin: pin) {
                try? context.save()
                Task { await ProximityReminders.shared.refresh() }
            }
            .presentationDetents([.large])
        }
        .confirmationDialog("Supprimer ce pin ?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                context.delete(pin)
                try? context.save()
                dismiss()
            }
        }
    }

    // MARK: - Carte qui se retourne

    private var flipCard: some View {
        ZStack {
            // Sans lieu (vidéo, titre) : pas de plan au dos.
            PinImageCard(pin: pin, height: cardHeight,
                         trailingTitle: pin.hasLocation ? "Le plan" : nil,
                         onTrailing: pin.hasLocation ? flipToPlan : nil)
                .modifier(FlipSide(angle: flipAngle, isBack: false, reduceMotion: reduceMotion))
                .accessibilityHidden(showsPlan)

            if pin.hasLocation {
                planSide
                    .modifier(FlipSide(angle: flipAngle, isBack: true, reduceMotion: reduceMotion))
                    .accessibilityHidden(!showsPlan)
            }
        }
        .frame(height: cardHeight)
        .overlay(alignment: .topTrailing) {
            RoundButton(systemImage: "xmark", size: 50, accessibilityLabel: "Fermer") {
                dismiss()
            }
            .padding(14)
        }
    }

    private var planSide: some View {
        let region = MKCoordinateRegion(center: pin.coordinate, latitudinalMeters: 500, longitudinalMeters: 500)
        return Map(initialPosition: .region(region)) {
            UserAnnotation()
            Annotation(pin.displayTitle, coordinate: pin.coordinate, anchor: .center) {
                MapPinSquare(pin: pin, size: 64)
            }
            .annotationTitles(.hidden)
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControlVisibility(.hidden)
        .frame(maxWidth: .infinity)
        .frame(height: cardHeight)
        .clipShape(RoundedRectangle(cornerRadius: Board.radius, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            CardActionButton(title: "L'image", systemImage: "arrow.triangle.2.circlepath") {
                flip(toPlan: false)
            }
            .padding(14)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Plan")
    }

    private func flipToPlan() { flip(toPlan: true) }

    private func flip(toPlan: Bool) {
        let target: Double = toPlan ? 180 : 0
        if reduceMotion {
            withAnimation(.easeInOut(duration: 0.25)) { flipAngle = target }
        } else {
            withAnimation(.spring(duration: 0.6, bounce: 0.15)) { flipAngle = target }
        }
    }

    // MARK: - Nom, Pinlist, distance, adresse, note

    /// Le post d'où vient le pin, et le nom de son app (« Instagram »).
    private var sourceLink: (url: URL, app: String)? {
        guard let raw = pin.sourceURL, let url = URL(string: raw), let host = url.host()?.lowercased() else { return nil }
        let apps = ["instagram": "Instagram", "tiktok": "TikTok", "youtube": "YouTube", "youtu.be": "YouTube",
                    "facebook": "Facebook", "threads": "Threads", "pinterest": "Pinterest", "x.com": "X",
                    "twitter": "X", "google": "Google Maps", "goo.gl": "Google Maps", "apple": "Plans"]
        let app = MediaLink.classify(url)?.origin ?? apps.first { host.contains($0.key) }?.value ?? host.replacingOccurrences(of: "www.", with: "")
        return (url, app)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            TextField("Nom du lieu", text: $pin.title, prompt: Text(pin.address ?? "Sans nom"), axis: .vertical)
                .pinFont(.boardTitle)
                .foregroundStyle(.ink)
                .lineLimit(1...3)
                .submitLabel(.done)

            HStack(spacing: Spacing.m) {
                pinlistMenu
                if let distance = distanceText {
                    Text(distance)
                        .pinFont(.boardBody)
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }

            if !pin.hasLocation {
                Button {
                    addingPlace = true
                } label: {
                    Label("Ajouter un lieu", systemImage: "mappin.and.ellipse")
                        .pinFont(.bodyStrong)
                        .foregroundStyle(.ink)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Color.card, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: Spacing.xs) {
                if let address = pin.address {
                    Text(address)
                        .pinFont(.boardBody)
                        .foregroundStyle(.muted)
                        .textSelection(.enabled)
                }
                TextField("Note", text: $pin.note, prompt: Text("Ajouter une note"), axis: .vertical)
                    .pinFont(.boardBody)
                    .foregroundStyle(.ink)
                    .lineLimit(1...10)
                // Pin sans lieu : le lien s'ouvre par le bouton du bas.
                if pin.hasLocation, let link = sourceLink {
                    Button {
                        openURL(link.url)
                    } label: {
                        Label("Voir le post sur \(link.app)", systemImage: "arrow.up.right.square")
                            .pinFont(.boardBody)
                            .foregroundStyle(.pinBlue)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, Spacing.xs)
                }
            }
            .padding(.top, Spacing.xs)

            TagEditor(tags: $pin.tags, suggestions: PinTags.all(in: allPins))
                .padding(.top, Spacing.s)

            Text([pin.pinnedOnText, pin.author.map { "ajouté par \($0.name)" }].compactMap { $0 }.joined(separator: " · "))
                .pinFont(.secondary)
                .foregroundStyle(.muted)
                .padding(.top, Spacing.s)

            Button("Supprimer ce pin", role: .destructive) {
                confirmDelete = true
            }
            .pinFont(.subtitle)
            .foregroundStyle(.pinOrange)
            .frame(minHeight: Spacing.tapTarget)
        }
    }

    /// « 120 m · 2 min à pied » (marche à 80 m par minute).
    private var distanceText: String? {
        if let origin = pin.originText { return "\(origin) · pas de lieu" }
        guard let meters = location.distance(to: pin),
              let text = DistanceText.from(location.location, to: pin) else { return nil }
        let minutes = max(1, Int((meters / 80).rounded(.up)))
        return minutes <= 60 ? "\(text) · \(minutes) min à pied" : text
    }

    /// Pastille de la Pinlist : un toucher pour changer de Pinlist.
    private var pinlistMenu: some View {
        Menu {
            // Pas de déplacement vers une Pinlist rejointe où seul le créateur ajoute des pins.
            ForEach(orderedLists.filter { $0.canAddPins || $0.id == pin.category?.id }) { category in
                Button {
                    pin.category = category
                    try? context.save()
                } label: {
                    if category.id == pin.category?.id {
                        Label(category.name, systemImage: "checkmark")
                    } else {
                        Text(category.name)
                    }
                }
            }
            Button {
                pin.category = nil
                try? context.save()
            } label: {
                if pin.category == nil {
                    Label("À trier", systemImage: "checkmark")
                } else {
                    Text("À trier")
                }
            }
        } label: {
            Text(pin.category?.name ?? "À trier")
                .pinFont(.bodyStrong)
                .lineLimit(1)
                .foregroundStyle(PinlistPalette.foreground(on: pin.colorHex))
                .padding(.horizontal, 16)
                .frame(minHeight: 36)
                .background(Color(hex: pin.colorHex), in: Capsule())
                .frame(minHeight: Spacing.tapTarget)
                .fixedSize()
        }
        .accessibilityLabel("Pinlist : \(pin.category?.name ?? "À trier"). Changer")
    }

    // MARK: - Y aller, Partager

    private var bottomBar: some View {
        HStack(spacing: Spacing.m) {
            Button {
                if !pin.hasLocation, let link = sourceLink {
                    // Pin sans lieu : la vidéo ou le titre, dans son app.
                    openURL(link.url)
                } else {
                    // Même itinéraire qu'avant : Plans, à partir de la position actuelle.
                    openURL(pin.directionsURL)
                }
            } label: {
                Text(pin.hasLocation ? "Y aller" : "Ouvrir le lien")
                    .pinFont(.bodyStrong)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 60)
                    .background(.ink, in: Capsule())
            }
            .buttonStyle(.plain)

            Menu {
                ShareLink(item: PinPackageFile(name: pin.displayTitle, package: PinPackage(pins: [pin])),
                          preview: SharePreview(pin.displayTitle)) {
                    Label("À un Pinpal", systemImage: "person.badge.plus")
                }
                if pin.hasLocation {
                    ShareLink(item: SharedLink(url: pin.appleMapsURL),
                              subject: Text(pin.displayTitle),
                              message: Text("📍 \(pin.displayTitle)"),
                              preview: SharePreview(pin.displayTitle)) {
                        Label("Lien Plans", systemImage: "link")
                    }
                } else if let link = sourceLink {
                    ShareLink(item: link.url, subject: Text(pin.displayTitle),
                              preview: SharePreview(pin.displayTitle)) {
                        Label("Le lien \(link.app)", systemImage: "link")
                    }
                }
            } label: {
                Text("Partager")
                    .pinFont(.bodyStrong)
                    .foregroundStyle(.ink)
                    .padding(.horizontal, 26)
                    .frame(height: 60)
                    .background(.white, in: Capsule())
            }
        }
        .padding(.horizontal, Board.margin)
        .padding(.top, Spacing.s)
        .padding(.bottom, Spacing.s)
        .background(.paper)
    }
}

// MARK: - Retournement

/// Un côté de la carte qui se retourne autour de l'axe vertical.
/// Avec « Réduire les animations » : un simple fondu, sans rotation.
private struct FlipSide: ViewModifier, Animatable {
    var angle: Double
    let isBack: Bool
    let reduceMotion: Bool

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        let visible = isBack ? angle >= 90 : angle < 90
        if reduceMotion {
            let progress = angle / 180
            content
                .opacity(isBack ? progress : 1 - progress)
                .allowsHitTesting(visible)
        } else {
            content
                .rotation3DEffect(.degrees(isBack ? angle - 180 : angle), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
                .opacity(visible ? 1 : 0)
                .allowsHitTesting(visible)
        }
    }
}

#if DEBUG
#Preview("Fiche pin") {
    let container = PreviewData.container
    let pin = try! container.mainContext.fetch(FetchDescriptor<Pin>())
        .first { $0.title == "Naturalia" }!
    return NavigationStack {
        PinDetailView(pin: pin)
    }
    .environmentObject(AppNavigation())
    .modelContainer(container)
}
#endif
