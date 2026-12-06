import MapKit
import SwiftData
import SwiftUI

/// L'écran ouvert par le widget : position automatique, choix d'une catégorie
/// (la dernière utilisée est présélectionnée), puis « Épingler ».
struct QuickPinView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @Query(sort: \PinCategory.name) private var categories: [PinCategory]
    @StateObject private var locator = LocationService()
    @AppStorage("lastCategoryID") private var lastCategoryID = ""

    @State private var selectedID: UUID?
    @State private var title = ""
    @State private var showNewCategory = false
    @State private var camera: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var saved = false

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 10)]

    private var selectedCategory: PinCategory? {
        categories.first { $0.id == selectedID }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    mapPreview

                    TextField("Nom du lieu (optionnel)", text: $title)
                        .padding(12)
                        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
                        .submitLabel(.done)

                    Text("Pinlist").font(.headline)

                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(categories) { category in
                            Button {
                                selectedID = (selectedID == category.id) ? nil : category.id
                            } label: {
                                CategoryChip(category: category, isSelected: selectedID == category.id)
                            }
                            .buttonStyle(.plain)
                        }
                        Button {
                            showNewCategory = true
                        } label: {
                            NewCategoryChip()
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Nouveau pin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) { saveButton }
            .sheet(isPresented: $showNewCategory) {
                CategoryEditorView(category: nil) { newCategory in
                    selectedID = newCategory.id
                }
            }
        }
        .sensoryFeedback(.success, trigger: saved)
        .onAppear {
            locator.start()
            if selectedID == nil { selectedID = UUID(uuidString: lastCategoryID) }
        }
        .onDisappear { locator.stop() }
    }

    // MARK: - Sous-vues

    private var mapPreview: some View {
        Map(position: $camera, interactionModes: []) {
            if let location = locator.location {
                Marker(title.isEmpty ? "Ici" : title,
                       systemImage: selectedCategory?.symbol ?? "mappin",
                       coordinate: location.coordinate)
                    .tint(selectedCategory?.color ?? .red)
            }
        }
        .frame(height: 190)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(alignment: .bottomLeading) {
            statusLabel
                .font(.footnote.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.thinMaterial, in: Capsule())
                .padding(8)
        }
        .onChange(of: locator.location) { _, location in
            guard let location else { return }
            withAnimation {
                camera = .region(MKCoordinateRegion(center: location.coordinate,
                                                    latitudinalMeters: 350, longitudinalMeters: 350))
            }
        }
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch locator.status {
        case .denied:
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } label: {
                Label("Localisation refusée — Réglages", systemImage: "location.slash")
            }
        case .failed:
            Button { locator.start() } label: {
                Label("Position introuvable — Réessayer", systemImage: "exclamationmark.triangle")
            }
        default:
            if let location = locator.location {
                let accuracy = Int(location.horizontalAccuracy.rounded())
                Label(locator.address ?? "Précision ± \(accuracy) m",
                      systemImage: locator.status == .located ? "location.fill" : "location")
            } else {
                Label("Localisation…", systemImage: "location")
            }
        }
    }

    private var saveButton: some View {
        Button(action: save) {
            Label("Épingler", systemImage: "mappin.and.ellipse")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .tint(selectedCategory?.color ?? .red)
        .disabled(locator.location == nil)
        .padding()
        .background(.bar)
    }

    // MARK: - Actions

    private func save() {
        guard let location = locator.location else { return }
        locator.stop()

        let pin = Pin(title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                      coordinate: location.coordinate,
                      address: locator.address,
                      category: selectedCategory)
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
}

// MARK: - Puces de catégorie

struct CategoryChip: View {
    let category: PinCategory
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 6) {
            CategoryIcon(category: category, size: 36)
            Text(category.name)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(isSelected ? category.color.opacity(0.18) : Color.secondary.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(isSelected ? category.color : .clear, lineWidth: 2)
        }
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct NewCategoryChip: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "plus")
                .font(.system(size: 16, weight: .bold))
                .frame(width: 36, height: 36)
                .background(Color.secondary.opacity(0.15), in: Circle())
            Text("Nouvelle")
                .font(.subheadline.weight(.medium))
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5]))
                .foregroundStyle(.secondary.opacity(0.5))
        }
        .contentShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct CategoryIcon: View {
    let symbol: String
    let colorHex: String
    var size: CGFloat = 30

    /// `category` nil = pin « À trier ».
    init(category: PinCategory?, size: CGFloat = 30) {
        self.symbol = category?.symbol ?? "mappin"
        self.colorHex = category?.colorHex ?? "#CFCFCA"
        self.size = size
    }

    init(symbol: String, colorHex: String, size: CGFloat = 30) {
        self.symbol = symbol
        self.colorHex = colorHex
        self.size = size
    }

    var body: some View {
        PinlistSymbol(symbol: symbol, size: size * 0.45)
            .foregroundStyle(PinlistPalette.foreground(on: colorHex))
            .frame(width: size, height: size)
            .background(Color(hex: colorHex), in: Circle())
    }
}
