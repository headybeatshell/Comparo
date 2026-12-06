import SwiftData
import SwiftUI

/// Création ou modification d'une catégorie : nom, couleur, icône.
struct CategoryEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let category: PinCategory?
    var onSave: (PinCategory) -> Void

    @State private var name: String
    @State private var colorHex: String
    @State private var symbol: String

    init(category: PinCategory?, onSave: @escaping (PinCategory) -> Void = { _ in }) {
        self.category = category
        self.onSave = onSave
        _name = State(initialValue: category?.name ?? "")
        _colorHex = State(initialValue: category?.colorHex ?? CategoryPalette.colors.randomElement()!)
        _symbol = State(initialValue: category?.symbol ?? "mappin")
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        CategoryIcon(symbol: symbol, color: Color(hex: colorHex), size: 44)
                        TextField("Nom de la catégorie", text: $name)
                            .font(.title3)
                            .submitLabel(.done)
                    }
                }

                Section("Couleur") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(CategoryPalette.colors, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 34, height: 34)
                                .overlay {
                                    if hex == colorHex {
                                        Image(systemName: "checkmark")
                                            .font(.caption.bold())
                                            .foregroundStyle(.white)
                                    }
                                }
                                .onTapGesture { colorHex = hex }
                                .accessibilityAddTraits(.isButton)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Icône") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 12) {
                        ForEach(CategoryPalette.symbols, id: \.self) { item in
                            Image(systemName: item)
                                .font(.title3)
                                .frame(width: 44, height: 44)
                                .foregroundStyle(item == symbol ? .white : .primary)
                                .background(item == symbol ? Color(hex: colorHex) : Color.secondary.opacity(0.1),
                                            in: Circle())
                                .onTapGesture { symbol = item }
                                .accessibilityAddTraits(.isButton)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle(category == nil ? "Nouvelle catégorie" : "Modifier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK", action: save)
                        .disabled(trimmedName.isEmpty)
                }
            }
        }
        .presentationDetents([.large])
    }

    private func save() {
        let result: PinCategory
        if let category {
            category.name = trimmedName
            category.colorHex = colorHex
            category.symbol = symbol
            result = category
        } else {
            result = PinCategory(name: trimmedName, symbol: symbol, colorHex: colorHex)
            context.insert(result)
        }
        try? context.save()
        onSave(result)
        dismiss()
    }
}
