import MapKit
import PhotosUI
import SwiftData
import SwiftUI

/// Feuille « Nouveau pin », ouverte par le widget ou le bouton rouge :
/// position automatique, nom suggéré, photo, choix de la Pinlist, puis « Épingler ».
struct QuickPinView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @Query(sort: \PinCategory.name) private var categories: [PinCategory]
    @Query private var existingPins: [Pin]
    @StateObject private var locator = LocationService()
    @AppStorage("lastCategoryID") private var lastCategoryID = ""

    @State private var selectedID: UUID?
    @State private var title = ""
    @State private var tags: [String] = []
    @State private var suggestion: String?
    /// Lieu suggéré, avec son type (pour choisir l'illustration du pin).
    @State private var suggestedPlace: PlaceSuggestion.Place?
    @State private var photo: PhotoProcessing.Result?
    @State private var photoPreview: UIImage?
    @State private var photoItem: PhotosPickerItem?
    @State private var showPhotoOptions = false
    @State private var showLibrary = false
    @State private var showCamera = false
    @State private var showNewPinlist = false
    @State private var duplicate: DuplicateInfo?
    @State private var camera: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var saved = false

    /// Distance en dessous de laquelle un pin existant est signalé comme doublon.
    private let duplicateRadius: CLLocationDistance = 15

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    private var selectedCategory: PinCategory? {
        categories.first { $0.id == selectedID }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                SheetGrabber()
                    .frame(maxWidth: .infinity)
                    .padding(.top, Spacing.s)
                SheetHeader(title: "Nouveau pin", onCancel: { dismiss() })
                mapPreview
                nameRow
                if let suggestion {
                    suggestionRow(suggestion)
                }
                pinlistSection
                TagEditor(tags: $tags, suggestions: PinTags.all(in: existingPins))
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.l)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.paper)
        .safeAreaInset(edge: .bottom) { pinButton }
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(Radius.sheet)
        .presentationBackground(.paper)
        .sensoryFeedback(.success, trigger: saved)
        .confirmationDialog("Ajouter une photo", isPresented: $showPhotoOptions, titleVisibility: .visible) {
            photoOptions
        }
        .photosPicker(isPresented: $showLibrary, selection: $photoItem, matching: .images)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in setPhoto(image) }
                .ignoresSafeArea()
        }
        .sheet(isPresented: $showNewPinlist) {
            CategoryEditorView(category: nil) { newCategory in
                selectedID = newCategory.id
            }
        }
        .alert("Déjà épinglé ici", isPresented: duplicateAlertShown, presenting: duplicate) { _ in
            Button("Épingler quand même") { save() }
            Button("Annuler", role: .cancel) { dismiss() }
        } message: { info in
            Text("« \(info.name) » est à \(info.meters) m d'ici.")
        }
        .onChange(of: photoItem) { _, item in
            loadPhoto(from: item)
        }
        .onChange(of: locator.status) { _, status in
            if status == .located { findSuggestion() }
        }
        .onAppear {
            locator.start()
            if selectedID == nil { selectedID = UUID(uuidString: lastCategoryID) }
        }
        .onDisappear { locator.stop() }
    }

    // MARK: - Aperçu de carte

    private var mapPreview: some View {
        Map(position: $camera, interactionModes: []) {
            if let location = locator.location {
                Annotation("", coordinate: location.coordinate, anchor: .bottom) {
                    PinMarker(colorHex: selectedCategory?.colorHex ?? PinlistPalette.defaultColor,
                              symbol: selectedCategory?.symbol ?? "mappin")
                }
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .frame(height: 150)
        .clipShape(RoundedRectangle(cornerRadius: Radius.pinlistCard, style: .continuous))
        .overlay(alignment: .bottomLeading) {
            statusPill
                .padding(10)
        }
        .onChange(of: locator.location) { _, location in
            guard let location else { return }
            let region = MKCoordinateRegion(center: location.coordinate,
                                            latitudinalMeters: 300, longitudinalMeters: 300)
            withAnimation { camera = .region(region) }
        }
    }

    @ViewBuilder
    private var statusPill: some View {
        switch locator.status {
        case .denied:
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } label: {
                pill("Localisation refusée · Réglages", systemImage: "location.slash")
            }
            .buttonStyle(.plain)
        case .failed:
            Button { locator.start() } label: {
                pill("Position introuvable · Réessayer", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.plain)
        default:
            if let address = locator.address {
                pill(address, systemImage: nil)
            } else if let location = locator.location {
                pill("Précision ± \(Int(location.horizontalAccuracy.rounded())) m", systemImage: "location")
            } else {
                pill("Localisation…", systemImage: "location")
            }
        }
    }

    private func pill(_ text: String, systemImage: String?) -> some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(text)
                .lineLimit(1)
        }
        .pinFont(.subtitle)
        .fontWeight(.medium)
        .foregroundStyle(.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.card, in: Capsule())
    }

    // MARK: - Nom, photo, suggestion

    private var nameRow: some View {
        HStack(spacing: Spacing.m) {
            TextField("Nom du lieu (facultatif)", text: $title)
                .pinFont(.body)
                .foregroundStyle(.ink)
                .submitLabel(.done)
                .padding(.horizontal, Spacing.l)
                .frame(height: 52)
                .background(.card, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
            photoButton
        }
    }

    private var photoButton: some View {
        Button {
            showPhotoOptions = true
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                    .fill(.card)
                if let photoPreview {
                    Image(uiImage: photoPreview)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "camera")
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(.ink)
                }
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(photoPreview == nil ? "Ajouter une photo" : "Changer la photo")
    }

    @ViewBuilder
    private var photoOptions: some View {
        if CameraPicker.isAvailable {
            Button("Prendre une photo") { showCamera = true }
        }
        Button("Choisir dans la photothèque") { showLibrary = true }
        if photo != nil {
            Button("Retirer la photo", role: .destructive) {
                photo = nil
                photoPreview = nil
                photoItem = nil
            }
        }
    }

    private func suggestionRow(_ name: String) -> some View {
        HStack(spacing: Spacing.m) {
            Text("Suggestion")
                .pinFont(.label)
                .foregroundStyle(.muted)
            Button {
                title = name
            } label: {
                Text(name)
                    .pinFont(.body)
                    .fontWeight(.medium)
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .overlay(Capsule().strokeBorder(.rule, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Utiliser ce nom")
        }
    }

    // MARK: - Pinlists

    private var pinlistSection: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("Pinlist")
                .pinFont(.label)
                .foregroundStyle(.muted)
                .padding(.top, Spacing.s)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(categories) { category in
                    Button {
                        selectedID = (selectedID == category.id) ? nil : category.id
                    } label: {
                        PinlistTile(category: category, isSelected: selectedID == category.id)
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    showNewPinlist = true
                } label: {
                    NewPinlistTile()
                }
                .buttonStyle(.plain)
            }
            Text("Sans choix, le pin va dans « À trier ».")
                .pinFont(.subtitle)
                .foregroundStyle(.muted)
        }
    }

    // MARK: - Bouton Épingler

    private var pinButton: some View {
        Button(action: attemptSave) {
            HStack(spacing: Spacing.m) {
                PinGlyph(size: 22)
                Text("Épingler")
                    .pinFont(.bodyStrong)
            }
            .foregroundStyle(.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background(.pinYellow, in: Capsule())
            .shadow(color: Color.pinYellow.opacity(0.45), radius: 12, y: 6)
        }
        .buttonStyle(.plain)
        .disabled(locator.location == nil)
        .opacity(locator.location == nil ? 0.5 : 1)
        .padding(.horizontal, Spacing.screen)
        .padding(.top, Spacing.s)
        .padding(.bottom, Spacing.s)
        .background(.paper)
    }

    // MARK: - Actions

    private var duplicateAlertShown: Binding<Bool> {
        Binding(
            get: { duplicate != nil },
            set: { if !$0 { duplicate = nil } }
        )
    }

    private func attemptSave() {
        guard let location = locator.location else { return }
        if let found = nearbyDuplicate(of: location) {
            duplicate = found
        } else {
            save()
        }
    }

    /// Le pin existant le plus proche, s'il est à moins de `duplicateRadius`.
    private func nearbyDuplicate(of location: CLLocation) -> DuplicateInfo? {
        var best: (pin: Pin, distance: CLLocationDistance)?
        for pin in existingPins {
            let distance = location.distance(from: CLLocation(latitude: pin.latitude, longitude: pin.longitude))
            guard distance <= duplicateRadius else { continue }
            if best == nil || distance < best!.distance {
                best = (pin, distance)
            }
        }
        guard let best else { return nil }
        return DuplicateInfo(name: best.pin.displayTitle, meters: Int(best.distance.rounded()))
    }

    private func save() {
        guard let location = locator.location else { return }
        locator.stop()

        let pin = Pin(title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                      coordinate: location.coordinate,
                      address: locator.address,
                      category: selectedCategory)
        pin.photoData = photo?.full
        pin.thumbnailData = photo?.thumbnail
        pin.tags = tags
        // Type de lieu : seulement si le pin porte le nom du lieu suggéré (ou pas de nom).
        if let place = suggestedPlace, pin.title.isEmpty || pin.title == place.name {
            pin.placeKind = place.category
        }
        context.insert(pin)
        try? context.save()
        lastCategoryID = selectedCategory?.id.uuidString ?? ""

        // L'adresse arrive parfois après l'enregistrement : on la complète en arrière-plan.
        if pin.address == nil {
            Task {
                pin.address = await LocationService.address(for: location)
                try? context.save()
            }
        }

        saved = true
        dismiss()
    }

    private func findSuggestion() {
        guard let location = locator.location else { return }
        Task {
            suggestedPlace = await PlaceSuggestion.nearest(to: location)
            suggestion = suggestedPlace?.name
        }
    }

    private func loadPhoto(from item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else { return }
            setPhoto(image)
        }
    }

    private func setPhoto(_ image: UIImage) {
        guard let result = PhotoProcessing.process(image) else { return }
        photo = result
        photoPreview = UIImage(data: result.thumbnail)
    }
}

struct DuplicateInfo {
    let name: String
    let meters: Int
}

// MARK: - Tuiles de Pinlist

struct PinlistTile: View {
    let category: PinCategory
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PinlistSymbol(symbol: category.symbol, size: 20)
                .foregroundStyle(PinlistPalette.accent(on: category.colorHex))
            Spacer(minLength: Spacing.s)
            Text(category.name)
                .pinFont(.bodyStrong)
                .fontWeight(.medium)
                .foregroundStyle(category.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .background(category.color, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(isSelected ? Color.ink : Color.clear, lineWidth: 3)
        }
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct NewPinlistTile: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "plus")
                .font(.system(size: 20, weight: .regular))
            Spacer(minLength: Spacing.s)
            Text("Nouvelle")
                .pinFont(.bodyStrong)
                .fontWeight(.medium)
        }
        .foregroundStyle(.muted)
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                .foregroundStyle(Color.muted.opacity(0.6))
        }
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .accessibilityLabel("Nouvelle Pinlist")
    }
}

// MARK: - Icône ronde de Pinlist

struct CategoryIcon: View {
    let symbol: String
    let colorHex: String
    var size: CGFloat = 30

    /// `category` nil = pin « À trier ».
    init(category: PinCategory?, size: CGFloat = 30) {
        self.symbol = category?.symbol ?? "mappin"
        self.colorHex = category?.colorHex ?? "#D2D4DE"
        self.size = size
    }

    init(symbol: String, colorHex: String, size: CGFloat = 30) {
        self.symbol = symbol
        self.colorHex = colorHex
        self.size = size
    }

    var body: some View {
        PinlistSymbol(symbol: symbol, size: size * 0.45)
            .foregroundStyle(PinlistPalette.accent(on: colorHex))
            .frame(width: size, height: size)
            .background(Color(hex: colorHex), in: Circle())
    }
}

#if DEBUG
#Preview("Nouveau pin") {
    Color.paper
        .sheet(isPresented: .constant(true)) {
            QuickPinView()
        }
        .modelContainer(PreviewData.container)
}
#endif
