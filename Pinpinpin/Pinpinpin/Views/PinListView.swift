import SwiftData
import SwiftUI

/// Onglet « Liste » : catégories, pins récents et recherche.
struct PinListView: View {
    @EnvironmentObject private var launch: PinLaunchRequest
    @Environment(\.modelContext) private var context
    @Query(sort: \PinCategory.name) private var categories: [PinCategory]
    @Query(sort: \Pin.createdAt, order: .reverse) private var pins: [Pin]

    @State private var search = ""
    @State private var showNewCategory = false

    private var searchResults: [Pin] {
        pins.filter {
            $0.displayTitle.localizedCaseInsensitiveContains(search)
                || $0.note.localizedCaseInsensitiveContains(search)
                || ($0.address ?? "").localizedCaseInsensitiveContains(search)
                || ($0.category?.name ?? "").localizedCaseInsensitiveContains(search)
        }
    }

    private var uncategorizedCount: Int {
        pins.filter { $0.category == nil }.count
    }

    var body: some View {
        NavigationStack {
            List {
                if search.isEmpty {
                    Section("Catégories") {
                        NavigationLink {
                            PinCollectionView(scope: .all)
                        } label: {
                            CategoryRow(name: "Tous les pins", icon: CategoryIcon(symbol: "map.fill", color: .red),
                                        count: pins.count)
                        }
                        ForEach(categories) { category in
                            NavigationLink {
                                PinCollectionView(scope: .category(category))
                            } label: {
                                CategoryRow(name: category.name, icon: CategoryIcon(category: category),
                                            count: category.pinCount)
                            }
                        }
                        if uncategorizedCount > 0 {
                            NavigationLink {
                                PinCollectionView(scope: .uncategorized)
                            } label: {
                                CategoryRow(name: "Sans catégorie", icon: CategoryIcon(category: nil),
                                            count: uncategorizedCount)
                            }
                        }
                    }

                    if !pins.isEmpty {
                        Section("Récents") {
                            ForEach(pins.prefix(10)) { pin in
                                NavigationLink {
                                    PinDetailView(pin: pin)
                                } label: {
                                    PinRow(pin: pin)
                                }
                            }
                            .onDelete { offsets in
                                let recent = Array(pins.prefix(10))
                                offsets.forEach { context.delete(recent[$0]) }
                            }
                        }
                    }
                } else {
                    ForEach(searchResults) { pin in
                        NavigationLink {
                            PinDetailView(pin: pin)
                        } label: {
                            PinRow(pin: pin)
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Rechercher un pin")
            .overlay {
                if !search.isEmpty && searchResults.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            .navigationTitle("Pinpinpin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Image("Logo")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 24)
                        .accessibilityLabel("Pinpinpin")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showNewCategory = true
                    } label: {
                        Label("Nouvelle catégorie", systemImage: "folder.badge.plus")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        launch.requestNewPin()
                    } label: {
                        Label("Nouveau pin", systemImage: "mappin.and.ellipse")
                    }
                }
            }
            .sheet(isPresented: $showNewCategory) {
                CategoryEditorView(category: nil)
            }
        }
    }
}

struct CategoryRow: View {
    let name: String
    let icon: CategoryIcon
    let count: Int

    var body: some View {
        HStack(spacing: 12) {
            icon
            Text(name)
            Spacer()
            Text("\(count)")
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}

struct PinRow: View {
    let pin: Pin

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: pin.category, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(pin.displayTitle)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    if let category = pin.category {
                        Text(category.name)
                        Text("·")
                    }
                    Text(pin.createdAt, format: .relative(presentation: .named))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }
}
