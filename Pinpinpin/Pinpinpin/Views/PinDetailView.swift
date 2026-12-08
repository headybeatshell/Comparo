import MapKit
import SwiftData
import SwiftUI

/// Fiche d'un pin : carte en haut, feuille qui remonte par-dessus avec le nom,
/// la Pinlist, les actions, la note et les infos.
struct PinDetailView: View {
    @Bindable var pin: Pin

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var navigation: AppNavigation
    @Query(sort: \PinCategory.name) private var categories: [PinCategory]
    @Query private var allPins: [Pin]

    @State private var confirmDelete = false

    private let mapHeight: CGFloat = 300
    /// Partie de la carte recouverte par la feuille.
    private let sheetOverlap: CGFloat = Radius.sheet

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                headerMap
                sheet
                    .padding(.top, -sheetOverlap)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .ignoresSafeArea(edges: .top)
        .background(.paper)
        .overlay(alignment: .topLeading) {
            RoundButton(systemImage: "chevron.left", accessibilityLabel: "Retour") {
                dismiss()
            }
            .shadow(color: .black.opacity(0.1), radius: 6, y: 2)
            .padding(.leading, Spacing.screen)
            .padding(.top, Spacing.s)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { navigation.hideTabBar() }
        .onDisappear { navigation.showTabBar() }
        .confirmationDialog("Supprimer ce pin ?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                context.delete(pin)
                try? context.save()
                dismiss()
            }
        }
    }

    // MARK: - Carte

    private var headerMap: some View {
        // Le marqueur est centré dans la partie visible (au-dessus de la feuille).
        let region = MKCoordinateRegion(center: pin.coordinate, latitudinalMeters: 400, longitudinalMeters: 400)
        return Map(initialPosition: .region(region), interactionModes: []) {
            Annotation(pin.displayTitle, coordinate: pin.coordinate, anchor: .bottom) {
                PinMarker(colorHex: pin.colorHex, symbol: pin.symbol, isSelected: true)
            }
            .annotationTitles(.hidden)
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .frame(height: mapHeight)
        .onTapGesture { openURL(pin.appleMapsURL) }
        .accessibilityLabel("Carte. Toucher pour ouvrir dans Plans.")
    }

    // MARK: - Feuille

    private var sheet: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            titleRow
            Text(pin.pinnedOnText)
                .pinFont(.label)
                .foregroundStyle(.muted)
            actionTiles
                .padding(.top, Spacing.s)
            photo
            noteField
            TagEditor(tags: $pin.tags, suggestions: PinTags.all(in: allPins))
            infoCard
            Button("Supprimer ce pin", role: .destructive) {
                confirmDelete = true
            }
            .pinFont(.bodyStrong)
            .foregroundStyle(.pinOrange)
            .padding(.top, Spacing.s)
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.top, Spacing.xxl)
        .padding(.bottom, 48)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.paper, in: UnevenRoundedRectangle(topLeadingRadius: Radius.sheet,
                                                         topTrailingRadius: Radius.sheet,
                                                         style: .continuous))
    }

    private var titleRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.m) {
            TextField("Nom du lieu", text: $pin.title, prompt: Text(pin.address ?? "Sans nom"), axis: .vertical)
                .pinFont(.pinTitle)
                .foregroundStyle(.ink)
                .lineLimit(1...3)
                .submitLabel(.done)
            pinlistMenu
        }
    }

    /// Pastille de la Pinlist : un toucher pour changer de Pinlist.
    private var pinlistMenu: some View {
        Menu {
            ForEach(categories) { category in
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
            HStack(spacing: Spacing.s) {
                Circle()
                    .fill(.card)
                    .frame(width: 22, height: 22)
                Text(pin.category?.name ?? "À trier")
                    .pinFont(.bodyStrong)
                    .lineLimit(1)
            }
            .foregroundStyle(PinlistPalette.foreground(on: pin.colorHex))
            .padding(.leading, 6)
            .padding(.trailing, 14)
            .frame(height: 34)
            .background(Color(hex: pin.colorHex), in: Capsule())
            .fixedSize()
        }
        .accessibilityLabel("Pinlist : \(pin.category?.name ?? "À trier"). Changer")
    }

    // MARK: - Actions

    private var actionTiles: some View {
        HStack(spacing: Spacing.m) {
            Button {
                openURL(pin.directionsURL)
            } label: {
                ActionTile(title: "Itinéraire", systemImage: "location", style: .ink)
            }
            .buttonStyle(.plain)

            ShareLink(item: PinPackageFile(name: pin.displayTitle, package: PinPackage(pins: [pin])),
                      preview: SharePreview(pin.displayTitle)) {
                ActionTile(title: "À un Pinpal", systemImage: "person.badge.plus", style: .card)
            }
            .buttonStyle(.plain)

            ShareLink(item: SharedLink(url: pin.appleMapsURL),
                      subject: Text(pin.displayTitle),
                      message: Text("📍 \(pin.displayTitle)"),
                      preview: SharePreview(pin.displayTitle)) {
                ActionTile(title: "Lien", systemImage: "link", style: .card)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Photo, note, infos

    @ViewBuilder
    private var photo: some View {
        if let data = pin.photoData, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(height: 220)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .accessibilityLabel("Photo du lieu")
        }
    }

    private var noteField: some View {
        TextField("Note", text: $pin.note,
                  prompt: Text("Ajouter une note : ce qui vous a plu, à quoi penser…"),
                  axis: .vertical)
            .pinFont(.body)
            .foregroundStyle(.ink)
            .lineLimit(2...10)
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Adresse")
                    .pinFont(.label)
                    .foregroundStyle(.muted)
                Text(pin.address ?? "—")
                    .pinFont(.body)
                    .foregroundStyle(.ink)
                    .textSelection(.enabled)
            }
            .padding(.vertical, 14)
            Rectangle()
                .fill(.rule)
                .frame(height: 1)
            HStack {
                Text("Coordonnées")
                    .pinFont(.label)
                    .foregroundStyle(.muted)
                Spacer()
                Text(pin.coordinateString)
                    .pinFont(.label)
                    .foregroundStyle(.ink)
                    .textSelection(.enabled)
            }
            .padding(.vertical, 14)
        }
        .padding(.horizontal, Spacing.l)
        .background(.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}

// MARK: - Tuile d'action

struct ActionTile: View {
    let title: String
    let systemImage: String
    let style: RoundStyle

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 19, weight: .regular))
            Text(title)
                .pinFont(.subtitle)
                .fontWeight(.medium)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(style.foreground)
        .frame(maxWidth: .infinity)
        .frame(height: 72)
        .background(style.background, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Radius.card))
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
