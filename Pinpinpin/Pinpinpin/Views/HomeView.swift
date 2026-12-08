import SwiftData
import SwiftUI

/// Destinations de navigation depuis le board.
enum HomeRoute: Hashable {
    case pin(Pin)
    case pinlist(PinCategory)
    case toSort
    case search
    case profile
}

// MARK: - Recherche

struct SearchView: View {
    @Query(sort: \Pin.createdAt, order: .reverse) private var pins: [Pin]
    @State private var query = ""

    /// « #brunch » : uniquement les pins qui ont ce tag. Sinon, recherche dans tout le texte.
    private var results: [Pin] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return pins }
        if trimmed.hasPrefix("#"), let tag = PinTags.normalize(trimmed) {
            return pins.filter { $0.hasTag(tag) }
        }
        return pins.filter {
            $0.displayTitle.localizedCaseInsensitiveContains(trimmed)
                || $0.note.localizedCaseInsensitiveContains(trimmed)
                || ($0.address ?? "").localizedCaseInsensitiveContains(trimmed)
                || ($0.category?.name ?? "").localizedCaseInsensitiveContains(trimmed)
                || $0.tags.contains { $0.localizedCaseInsensitiveContains(trimmed) }
        }
    }

    private var allTags: [String] { PinTags.all(in: pins) }

    var body: some View {
        List {
            if query.isEmpty && !allTags.isEmpty {
                Section {
                    FlowLayout(spacing: Spacing.s) {
                        ForEach(allTags, id: \.self) { tag in
                            Button {
                                query = "#\(tag)"
                            } label: {
                                TagChip(tag: tag)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Voir les pins avec le tag \(tag)")
                        }
                    }
                    .padding(.vertical, Spacing.xs)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: Spacing.screen, bottom: 0, trailing: Spacing.screen))
                } header: {
                    Text("Tags")
                }
            }
            Section {
                ForEach(results) { pin in
                    NavigationLink {
                        PinDetailView(pin: pin)
                    } label: {
                        PinRow(pin: pin)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(.paper)
        .contentMargins(.bottom, Spacing.tabBarClearance, for: .scrollContent)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Un lieu, une note, une Pinlist, un #tag")
        .textInputAutocapitalization(.never)
        .overlay {
            if !query.isEmpty && results.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .navigationTitle("Rechercher")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Ligne de pin (sera redessinée avec l'écran Pinlist)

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
                    Text(pin.category?.name ?? "À trier")
                    Text("·")
                    Text(pin.createdAt, format: .relative(presentation: .named))
                }
                .font(.caption)
                .foregroundStyle(.muted)
                if !pin.tags.isEmpty {
                    Text(pin.tags.map { "#\($0)" }.joined(separator: " "))
                        .font(.caption)
                        .foregroundStyle(.pinBlue)
                        .lineLimit(1)
                }
            }
        }
    }
}

#if DEBUG
#Preview("Recherche") {
    NavigationStack { SearchView() }
        .environmentObject(AppNavigation())
        .environmentObject(BadgeCenter())
        .modelContainer(PreviewData.container)
}
#endif
