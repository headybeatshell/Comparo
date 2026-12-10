import SwiftData
import SwiftUI

/// Feuille « Nouvelle Pinlist » (ou « Modifier ») : aperçu en direct, image par défaut,
/// nom, privée ou publique, six couleurs. Pour une Pinlist d'origine : nom et visibilité seulement.
struct CategoryEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let category: PinCategory?
    var onSave: (PinCategory) -> Void

    @State private var name: String
    @State private var colorHex: String
    @State private var imageChoice: PinImageChoice
    @State private var visibility: PinlistVisibility
    @FocusState private var nameFocused: Bool

    /// Les six couleurs des Pinlists : orange, lilas, citron, bleu, jaune, vert.
    static let colors = ["#EE5E37", "#D9B8F3", "#DFF37D", "#4558C8", "#FFDE00", "#00983A"]

    init(category: PinCategory?, onSave: @escaping (PinCategory) -> Void = { _ in }) {
        self.category = category
        self.onSave = onSave
        _name = State(initialValue: category?.name ?? "")
        _colorHex = State(initialValue: category?.colorHex ?? "#00983A")
        _imageChoice = State(initialValue: category?.defaultImageChoice ?? .bird)
        _visibility = State(initialValue: category?.visibility ?? .private)
    }

    private var isOriginal: Bool { category?.originKey != nil }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var previewImage: PinImage {
        if isOriginal, let category { return category.coverImage }
        return PinCategory.image(for: imageChoice, colorHex: colorHex)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.l) {
                SheetGrabber()
                    .padding(.top, Spacing.s)
                preview
                if !isOriginal {
                    imageStrip
                }
                HStack(spacing: Spacing.m) {
                    nameField
                    visibilityButton
                }
                .padding(.horizontal, Spacing.screen)
                if !isOriginal {
                    colorRow
                        .padding(.horizontal, Spacing.screen)
                    Text("L'image par défaut de la Pinlist.\nChaque pin peut en changer.")
                        .pinFont(.subtitle)
                        .foregroundStyle(.muted)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.bottom, Spacing.l)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.paper)
        .safeAreaInset(edge: .bottom) { saveButton }
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(Radius.sheet)
        .presentationBackground(.paper)
        .onAppear {
            if category == nil { nameFocused = true }
        }
    }

    // MARK: - Aperçu

    private var preview: some View {
        let shownName = trimmedName.isEmpty ? "Nouvelle Pinlist" : trimmedName
        let isArtwork: Bool = {
            if case .illustration = previewImage { return true }
            return false
        }()
        return ImageArt(image: previewImage, seed: category?.id.stableSeed ?? 1, small: false)
            .frame(width: 214, height: 236)
            .clipShape(RoundedRectangle(cornerRadius: Board.radius, style: .continuous))
            .overlay(alignment: .bottomLeading) {
                Group {
                    if isArtwork {
                        Text(shownName)
                            .pinFont(.bodyStrong)
                            .foregroundStyle(.ink)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 32)
                            .background(.white, in: Capsule())
                    } else {
                        Text(shownName)
                            .pinFont(.tab)
                            .foregroundStyle(PinlistPalette.foreground(on: colorHex))
                    }
                }
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .padding(16)
            }
            .animation(.snappy, value: previewImage)
            .animation(.snappy, value: colorHex)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Aperçu : \(shownName)")
    }

    // MARK: - Image par défaut

    private var imageStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.s) {
                ForEach(PinCategory.defaultImageOptions, id: \.self) { option in
                    let isSelected = option == imageChoice
                    Button {
                        imageChoice = option
                    } label: {
                        ImageArt(image: PinCategory.image(for: option, colorHex: colorHex), seed: 1, small: true)
                            .frame(width: 60, height: 60)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(isSelected ? Color.ink : Color.clear, lineWidth: 3)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(PinImageCard.label(for: option))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.vertical, 2)
        }
    }

    // MARK: - Nom, visibilité, couleurs

    private var nameField: some View {
        TextField("Nom de la Pinlist", text: $name)
            .pinFont(.boardBody)
            .foregroundStyle(.ink)
            .focused($nameFocused)
            .submitLabel(.done)
            .padding(.horizontal, 22)
            .frame(height: 58)
            .background(.white, in: Capsule())
    }

    /// Privée, À plusieurs, Publique : chaque toucher passe au choix suivant.
    /// Une Pinlist reçue d'un autre membre garde ses réglages (seul son créateur les change).
    private var visibilityButton: some View {
        Button {
            switch visibility {
            case .private: visibility = .shared
            case .shared: visibility = .public
            case .public: visibility = .private
            }
        } label: {
            Text(visibility.label)
                .pinFont(.bodyStrong)
                .foregroundStyle(.ink)
                .padding(.horizontal, 20)
                .frame(minWidth: 110)
                .frame(height: 58)
                .background(.white, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(category?.isJoinedPinlist == true)
        .accessibilityLabel("Visibilité : \(visibility.label)")
        .accessibilityHint(visibility.help)
    }

    private var colorRow: some View {
        HStack(spacing: 0) {
            ForEach(Self.colors, id: \.self) { hex in
                let isSelected = hex == colorHex.uppercased()
                Button {
                    colorHex = hex
                } label: {
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 46, height: 46)
                        .padding(4)
                        .overlay {
                            Circle().strokeBorder(isSelected ? Color.ink : Color.clear, lineWidth: 3)
                        }
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(Self.colorName(hex))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    static func colorName(_ hex: String) -> String {
        ["#EE5E37": "Orange", "#D9B8F3": "Lilas", "#DFF37D": "Citron",
         "#4558C8": "Bleu", "#FFDE00": "Jaune", "#00983A": "Vert"][hex] ?? "Couleur"
    }

    private var saveButton: some View {
        Button(action: save) {
            Text(category == nil ? "Créer la Pinlist" : "Enregistrer")
                .pinFont(.bodyStrong)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 62)
                .background(.ink, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(trimmedName.isEmpty)
        .opacity(trimmedName.isEmpty ? 0.4 : 1)
        .padding(.horizontal, Spacing.screen)
        .padding(.top, Spacing.s)
        .background(.paper)
    }

    // MARK: - Enregistrement

    private func save() {
        guard !trimmedName.isEmpty else { return }
        let result: PinCategory
        if let category {
            result = category
        } else {
            result = PinCategory(name: trimmedName)
            context.insert(result)
            BadgeEvent.createdPinlist.record()
        }
        let previous = category?.visibility ?? .private
        result.name = trimmedName
        result.visibility = visibility
        if !isOriginal {
            result.colorHex = colorHex
            result.defaultImageRaw = imageChoice == .bird ? nil : imageChoice.raw
        }
        try? context.save()
        // À plusieurs : la Pinlist part sur iCloud (ou en revient), puis « Inviter » s'ouvre.
        CloudSharing.shared.visibilityChanged(result, from: previous)
        onSave(result)
        dismiss()
    }
}

// MARK: - Aperçu en direct

struct PinlistPreviewCard: View {
    let name: String
    let colorHex: String
    let symbol: String
    let visibility: PinlistVisibility

    private var foreground: Color {
        PinlistPalette.foreground(on: colorHex)
    }

    private var iconColor: Color {
        foreground == .card ? Color(hex: colorHex) : PinlistPalette.accent(on: colorHex)
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Pinlist · \(visibility.label)")
                    .pinFont(.label)
                Text(name)
                    .pinFont(.previewTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(foreground)
            Spacer(minLength: 0)
            PinlistSymbol(symbol: symbol, size: 24)
                .foregroundStyle(iconColor)
                .frame(width: 52, height: 52)
                .background(.card, in: Circle())
        }
        .padding(Spacing.xl)
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .bottomLeading)
        .background(Color(hex: colorHex), in: RoundedRectangle(cornerRadius: Radius.pinlistCard, style: .continuous))
        .animation(.easeInOut(duration: 0.2), value: colorHex)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Aperçu : \(name), Pinlist \(visibility.label)")
    }
}

// MARK: - Pastilles de couleur et d'icône

struct ColorSwatch: View {
    let hex: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(Color(hex: hex))
                .frame(width: 38, height: 38)
                // Sélection : double anneau (blanc puis encre).
                .padding(4)
                .overlay {
                    Circle()
                        .strokeBorder(isSelected ? Color.ink : Color.clear, lineWidth: 2)
                }
                .frame(width: 48, height: 48)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Couleur \(hex)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct IconSwatch: View {
    let symbol: String
    let colorHex: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PinlistSymbol(symbol: symbol, size: 20)
                .foregroundStyle(isSelected ? PinlistPalette.accent(on: colorHex) : Color.ink)
                .frame(width: 46, height: 46)
                .background(isSelected ? Color(hex: colorHex) : Color.card, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(symbol)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Contrôle segmenté de visibilité

struct VisibilityPicker: View {
    @Binding var selection: PinlistVisibility
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 0) {
            ForEach(PinlistVisibility.allCases) { option in
                Button {
                    withAnimation(.spring(duration: 0.25)) { selection = option }
                } label: {
                    Text(option.label)
                        .pinFont(.bodyStrong)
                        .foregroundStyle(selection == option ? Color.card : Color.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background {
                            if selection == option {
                                Capsule()
                                    .fill(.ink)
                                    .matchedGeometryEffect(id: "selection", in: highlight)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == option ? .isSelected : [])
            }
        }
        .padding(4)
        .background(.card, in: Capsule())
    }
}

#if DEBUG
#Preview("Nouvelle Pinlist") {
    Color.paper
        .sheet(isPresented: .constant(true)) {
            CategoryEditorView(category: nil)
        }
        .modelContainer(PreviewData.container)
}
#endif
