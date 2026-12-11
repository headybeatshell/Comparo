import MapKit
import PhotosUI
import SwiftData
import SwiftUI

/// Feuille « Nouveau pin », ouverte par le widget ou le bouton jaune :
/// aperçu de la carte du pin (il change avec la Pinlist et l'image), bande d'images, nom suggéré,
/// pastilles de Pinlist, tags, puis « Épingler ».
struct QuickPinView: View {
    /// Pinlist présélectionnée (« Nouveau pin » ouvert depuis une Pinlist).
    var preselectedID: UUID?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @Query(sort: \PinCategory.name) private var categories: [PinCategory]
    @Query private var existingPins: [Pin]
    @StateObject private var locator = LocationService()
    @AppStorage("lastCategoryID") private var lastCategoryID = ""

    /// Identifiant du futur pin, fixé dès l'ouverture : la pose de l'oiseau ne bouge plus.
    @State private var pinID = UUID()
    @State private var selectedID: UUID?
    @State private var didPreselect = false
    /// Image choisie à la main ; nil = l'image automatique (la photo, sinon celle de la Pinlist).
    @State private var imageChoice: PinImageChoice?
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
    @State private var saved = false

    /// Distance en dessous de laquelle un pin existant est signalé comme doublon.
    private let duplicateRadius: CLLocationDistance = 15

    init(preselectedID: UUID? = nil) {
        self.preselectedID = preselectedID
    }

    private var selectedCategory: PinCategory? {
        categories.first { $0.id == selectedID }
    }

    private var orderedLists: [PinCategory] {
        // Une Pinlist rejointe où seul le créateur ajoute des pins n'est pas proposée.
        let created = categories.filter { $0.originKey == nil && $0.canAddPins }
        let originals = categories
            .filter { $0.originKey != nil }
            .sorted { (DefaultCategories.order(of: $0.originKey) ?? 0) < (DefaultCategories.order(of: $1.originKey) ?? 0) }
        return originals + created
    }

    /// Type de lieu retenu : seulement si le pin porte le nom du lieu suggéré (ou pas de nom).
    private var placeKind: String? {
        guard let place = suggestedPlace else { return nil }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty || name == place.name ? place.category : nil
    }

    private var nameForImage: String {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? (suggestion ?? "") : name
    }

    private var automaticImage: PinImage {
        photo != nil ? .photo
            : Pin.defaultImage(category: selectedCategory, placeKind: placeKind, name: nameForImage, id: pinID)
    }

    private func image(for choice: PinImageChoice) -> PinImage {
        Pin.image(for: choice, category: selectedCategory, hasPhoto: photo != nil,
                  placeKind: placeKind, name: nameForImage, id: pinID)
    }

    private var shownImage: PinImage {
        imageChoice.map(image(for:)) ?? automaticImage
    }

    private var imageOptions: [PinImageChoice] {
        Pin.imageOptions(category: selectedCategory, hasPhoto: photo != nil)
    }

    /// Le choix correspondant à l'image affichée (cerclé dans la bande).
    private var shownChoice: PinImageChoice {
        if let imageChoice { return imageChoice }
        switch automaticImage {
        case .photo: return .photo
        case .plan: return .plan
        case .bird: return .bird
        case .illustration(let id): return .illustration(id)
        case .media: return .photo
        }
    }

    private var colorHex: String {
        selectedCategory?.colorHex ?? Pin.toSortPlanHex
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.l) {
                SheetGrabber()
                    .padding(.top, Spacing.s)
                previewCard
                imageStrip
                nameRow
                pinlistRow
                Text(selectedCategory.map { "Rangé dans \($0.name)" } ?? "Sans choix, le pin va dans « À trier ».")
                    .pinFont(.subtitle)
                    .foregroundStyle(.muted)
                    .multilineTextAlignment(.center)
                TagEditor(tags: $tags, suggestions: PinTags.all(in: existingPins))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Board.margin)
            .padding(.bottom, Spacing.l)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.paper)
        .safeAreaInset(edge: .bottom) { pinButton }
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(Radius.sheet)
        .presentationBackground(.paper)
        .sensoryFeedback(.success, trigger: saved)
        .confirmationDialog("Photo du lieu", isPresented: $showPhotoOptions, titleVisibility: .visible) {
            photoOptions
        }
        .photosPicker(isPresented: $showLibrary, selection: $photoItem, matching: .images)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in setPhoto(image) }
                .ignoresSafeArea()
        }
        .sheet(isPresented: $showNewPinlist) {
            CategoryEditorView(category: nil) { newCategory in
                select(newCategory.id)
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
            if !didPreselect {
                didPreselect = true
                // Une Pinlist où l'on ne peut plus ajouter de pins n'est pas présélectionnée.
                let wanted = preselectedID ?? UUID(uuidString: lastCategoryID)
                selectedID = orderedLists.contains { $0.id == wanted } ? wanted : nil
            }
        }
        .onDisappear { locator.stop() }
    }

    // MARK: - Aperçu de la carte

    private var previewCard: some View {
        art(shownImage, small: false)
            .frame(width: 214, height: 236)
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [Color(hex: colorHex).opacity(0), Color(hex: colorHex).opacity(0.85)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 110)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title.trimmingCharacters(in: .whitespaces).isEmpty ? "Ici" : title)
                        .pinFont(.cardName)
                        .lineLimit(2)
                    statusLine
                        .pinFont(.secondary)
                        .lineLimit(1)
                }
                .foregroundStyle(PinlistPalette.foreground(on: colorHex))
                .padding(16)
            }
            .clipShape(RoundedRectangle(cornerRadius: Board.radius, style: .continuous))
            .animation(.easeInOut(duration: 0.2), value: shownImage)
            .accessibilityElement(children: .combine)
            .padding(.top, Spacing.s)
    }

    /// Adresse, précision, ou ce qui empêche de localiser.
    @ViewBuilder
    private var statusLine: some View {
        switch locator.status {
        case .denied:
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } label: {
                Text("Localisation refusée · Réglages").underline()
            }
            .buttonStyle(.plain)
        case .failed:
            Button { locator.start() } label: {
                Text("Position introuvable · Réessayer").underline()
            }
            .buttonStyle(.plain)
        default:
            if let address = locator.address {
                Text(address)
            } else if let location = locator.location {
                Text("Précision ± \(Int(location.horizontalAccuracy.rounded())) m")
            } else {
                Text("Localisation…")
            }
        }
    }

    @ViewBuilder
    private func art(_ image: PinImage, small: Bool) -> some View {
        if case .photo = image, let photoPreview {
            Image(uiImage: photoPreview)
                .resizable()
                .scaledToFill()
        } else {
            ImageArt(image: image, seed: pinID.stableSeed, small: small)
        }
    }

    // MARK: - Bande d'images

    private var imageStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.s) {
                    Button {
                        showPhotoOptions = true
                    } label: {
                        Image(systemName: "camera")
                            .font(.system(size: 17, weight: .regular))
                            .foregroundStyle(.ink)
                            .frame(width: 52, height: 52)
                            .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(photo == nil ? "Ajouter une photo" : "Changer la photo")

                    ForEach(imageOptions, id: \.self) { option in
                        optionButton(option)
                            .id(option)
                    }
                }
                .padding(.vertical, 3)
                .padding(.horizontal, Board.margin)
            }
            .padding(.horizontal, -Board.margin)
            .onChange(of: selectedID) { _, _ in
                proxy.scrollTo(shownChoice, anchor: .center)
            }
        }
    }

    private func optionButton(_ option: PinImageChoice) -> some View {
        let isSelected = shownChoice == option
        return Button {
            imageChoice = option
        } label: {
            art(image(for: option), small: true)
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(3)
                .overlay {
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .strokeBorder(isSelected ? Color.ink : Color.clear, lineWidth: 2.5)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PinImageCard.label(for: option))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
                if imageChoice == .photo { imageChoice = nil }
            }
        }
    }

    // MARK: - Nom et suggestion

    private var nameRow: some View {
        HStack(spacing: Spacing.s) {
            TextField("Nom du lieu", text: $title)
                .pinFont(.boardBody)
                .foregroundStyle(.ink)
                .submitLabel(.done)
                .padding(.horizontal, 22)
                .frame(height: 58)
                .background(.white, in: Capsule())
            if let suggestion, title != suggestion {
                Button {
                    title = suggestion
                } label: {
                    Text("\(suggestion.count > 18 ? String(suggestion.prefix(17)) + "…" : suggestion) ?")
                        .pinFont(.bodyStrong)
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                        .padding(.horizontal, 20)
                        .frame(height: 58)
                        .background(.white, in: Capsule())
                }
                .buttonStyle(.plain)
                .fixedSize()
                .accessibilityLabel("Utiliser le nom \(suggestion)")
            }
        }
    }

    // MARK: - Pinlists

    private var pinlistRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(orderedLists) { category in
                    Button {
                        select(selectedID == category.id ? nil : category.id)
                    } label: {
                        PinlistDot(colorHex: category.colorHex, name: category.name,
                                   isSelected: selectedID == category.id)
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    showNewPinlist = true
                } label: {
                    PinlistDot(colorHex: nil, name: "Nouvelle", isSelected: false)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Nouvelle Pinlist")
            }
            .padding(.horizontal, Board.margin)
            .padding(.vertical, 2)
        }
        .padding(.horizontal, -Board.margin)
    }

    /// Change de Pinlist ; une image choisie à la main qui n'existe plus dans la nouvelle Pinlist est oubliée.
    private func select(_ id: UUID?) {
        selectedID = id
        if let choice = imageChoice, !imageOptions.contains(choice) {
            imageChoice = nil
        }
    }

    // MARK: - Bouton Épingler

    private var pinButton: some View {
        Button(action: attemptSave) {
            HStack(spacing: Spacing.m) {
                TwoToneMark(circle: .ink, wedge: .ink, width: 34)
                Text("Épingler")
                    .pinFont(.bodyStrong)
            }
            .foregroundStyle(.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background(.pinYellow, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(locator.location == nil)
        .opacity(locator.location == nil ? 0.5 : 1)
        .padding(.horizontal, Board.margin)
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
        for pin in existingPins where pin.hasLocation {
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
        pin.id = pinID
        pin.photoData = photo?.full
        pin.thumbnailData = photo?.thumbnail
        pin.tags = tags
        pin.placeKind = placeKind
        // Un choix fait à la main est gardé ; l'image automatique, elle, suit la Pinlist.
        if let choice = imageChoice, image(for: choice) != automaticImage {
            pin.imageChoice = choice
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
        imageChoice = nil
    }
}

/// Pastille ronde d'une Pinlist, avec son nom dessous (« Nouveau pin »). Sans couleur : « + ».
struct PinlistDot: View {
    let colorHex: String?
    let name: String
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                if let colorHex {
                    Circle().fill(Color(hex: colorHex))
                } else {
                    Circle()
                        .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .foregroundStyle(Color.muted.opacity(0.6))
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(.muted)
                }
            }
            .frame(width: 56, height: 56)
            .padding(4)
            .overlay {
                Circle().strokeBorder(isSelected ? Color.ink : Color.clear, lineWidth: 3)
            }
            Text(name)
                .pinFont(.secondary)
                .foregroundStyle(.ink)
                .lineLimit(1)
                .frame(maxWidth: 76)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
