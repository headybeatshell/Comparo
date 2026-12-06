import SwiftData
import SwiftUI

/// Feuille « Nouvelle Pinlist » (ou « Modifier ») : aperçu en direct, nom,
/// couleur, icône et visibilité.
struct CategoryEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let category: PinCategory?
    var onSave: (PinCategory) -> Void

    @State private var name: String
    @State private var colorHex: String
    @State private var symbol: String
    @State private var visibility: PinlistVisibility
    @FocusState private var nameFocused: Bool

    init(category: PinCategory?, onSave: @escaping (PinCategory) -> Void = { _ in }) {
        self.category = category
        self.onSave = onSave
        _name = State(initialValue: category?.name ?? "")
        _colorHex = State(initialValue: category?.colorHex ?? PinlistPalette.colors.randomElement()!)
        _symbol = State(initialValue: category?.symbol ?? "mappin")
        _visibility = State(initialValue: category?.visibility ?? .private)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private let colorColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                SheetGrabber()
                    .frame(maxWidth: .infinity)
                    .padding(.top, Spacing.s)
                SheetHeader(title: category == nil ? "Nouvelle Pinlist" : "Modifier",
                            onCancel: { dismiss() },
                            primaryTitle: category == nil ? "Créer" : "OK",
                            primaryDisabled: trimmedName.isEmpty,
                            onPrimary: save)
                PinlistPreviewCard(name: trimmedName.isEmpty ? "Nouvelle Pinlist" : trimmedName,
                                   colorHex: colorHex,
                                   symbol: symbol,
                                   visibility: visibility)
                nameField
                colorSection
                iconSection
                visibilitySection
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.xxl)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.paper)
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(Radius.sheet)
        .presentationBackground(.paper)
        .onAppear {
            if category == nil { nameFocused = true }
        }
    }

    // MARK: - Sections

    private var nameField: some View {
        TextField("Nom de la Pinlist", text: $name)
            .pinFont(.body)
            .foregroundStyle(.ink)
            .focused($nameFocused)
            .submitLabel(.done)
            .padding(.horizontal, Spacing.l)
            .frame(height: 52)
            .background(.card, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
    }

    private var colorSection: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            sectionLabel("Couleur")
            LazyVGrid(columns: colorColumns, spacing: 12) {
                ForEach(PinlistPalette.colors, id: \.self) { hex in
                    ColorSwatch(hex: hex, isSelected: hex == colorHex) {
                        colorHex = hex
                    }
                }
            }
        }
    }

    private var iconSection: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            sectionLabel("Icône")
            LazyVGrid(columns: colorColumns, spacing: 10) {
                ForEach(PinlistPalette.symbols, id: \.self) { item in
                    IconSwatch(symbol: item, colorHex: colorHex, isSelected: item == symbol) {
                        symbol = item
                    }
                }
            }
        }
    }

    private var visibilitySection: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            sectionLabel("Visibilité")
            VisibilityPicker(selection: $visibility)
            Text(visibility.help)
                .pinFont(.subtitle)
                .foregroundStyle(.muted)
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .pinFont(.label)
            .foregroundStyle(.muted)
            .padding(.top, Spacing.s)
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
        result.name = trimmedName
        result.colorHex = colorHex
        result.symbol = symbol
        result.visibility = visibility
        try? context.save()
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
