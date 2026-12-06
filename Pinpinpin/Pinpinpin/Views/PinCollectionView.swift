import MapKit
import SwiftData
import SwiftUI

enum PinScope {
    case all
    case uncategorized
    case category(PinCategory)
}

/// Les pins d'une catégorie (ou tous) : mini-carte, liste, partage.
struct PinCollectionView: View {
    let scope: PinScope

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Pin.createdAt, order: .reverse) private var allPins: [Pin]

    @State private var showEditor = false
    @State private var confirmDelete = false

    private var category: PinCategory? {
        if case .category(let category) = scope { return category }
        return nil
    }

    private var pins: [Pin] {
        switch scope {
        case .all: allPins
        case .uncategorized: allPins.filter { $0.category == nil }
        case .category(let category): allPins.filter { $0.category?.id == category.id }
        }
    }

    private var title: String {
        switch scope {
        case .all: "Tous les pins"
        case .uncategorized: "À trier"
        case .category(let category): category.name
        }
    }

    var body: some View {
        List {
            if !pins.isEmpty {
                Section {
                    Map(initialPosition: .automatic) {
                        ForEach(pins) { pin in
                            Marker(pin.displayTitle,
                                   systemImage: pin.category?.symbol ?? "mappin",
                                   coordinate: pin.coordinate)
                                .tint(pin.category?.color ?? .red)
                        }
                    }
                    .frame(height: 220)
                    .listRowInsets(EdgeInsets())
                }
            }

            Section {
                ForEach(pins) { pin in
                    NavigationLink {
                        PinDetailView(pin: pin)
                    } label: {
                        PinRow(pin: pin)
                    }
                }
                .onDelete { offsets in
                    let current = pins
                    offsets.forEach { context.delete(current[$0]) }
                }
            }
        }
        .overlay {
            if pins.isEmpty {
                ContentUnavailableView("Aucun pin",
                                       systemImage: "mappin.slash",
                                       description: Text("Utilisez le widget de l'écran verrouillé pour épingler un lieu."))
            }
        }
        .scrollContentBackground(.hidden)
        .background(.paper)
        .contentMargins(.bottom, Spacing.tabBarClearance, for: .scrollContent)
        .navigationTitle(title)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if !pins.isEmpty {
                        ShareLink(item: PinPackageFile(name: title,
                                                       package: PinPackage(pins: pins,
                                                                           categories: category.map { [$0] } ?? [])),
                                  preview: SharePreview(title)) {
                            Label("Partager avec un ami Pinpinpin", systemImage: "square.and.arrow.up")
                        }
                        ShareLink(item: ShareText.text(title: title, pins: pins)) {
                            Label("Partager en liens Plans", systemImage: "link")
                        }
                    }
                    if category != nil {
                        Divider()
                        Button {
                            showEditor = true
                        } label: {
                            Label("Modifier la Pinlist", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            confirmDelete = true
                        } label: {
                            Label("Supprimer la Pinlist", systemImage: "trash")
                        }
                    }
                } label: {
                    Label("Options", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            if let category { CategoryEditorView(category: category) }
        }
        .confirmationDialog("Supprimer « \(title) » ?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Supprimer la Pinlist seulement", role: .destructive) {
                deleteCategory(includingPins: false)
            }
            Button("Supprimer la Pinlist et ses \(countLabel(pins.count, "pin"))", role: .destructive) {
                deleteCategory(includingPins: true)
            }
        } message: {
            Text("Si vous gardez les pins, ils passeront dans « À trier ».")
        }
    }

    private func deleteCategory(includingPins: Bool) {
        guard let category else { return }
        if includingPins { pins.forEach { context.delete($0) } }
        context.delete(category)
        try? context.save()
        dismiss()
    }
}
