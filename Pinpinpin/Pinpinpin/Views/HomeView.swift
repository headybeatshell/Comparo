import SwiftData
import SwiftUI

/// Destinations de navigation depuis l'Accueil.
enum HomeRoute: Hashable {
    case pinlist(PinCategory)
    case toSort
    case search
    case profile
}

/// Accueil : « Mes Pinlists », encart « à trier », pile de cartes de Pinlist.
struct HomeView: View {
    @Query private var categories: [PinCategory]
    @Query private var pins: [Pin]

    @State private var path: [HomeRoute] = []
    @State private var showNewPinlist = false

    /// Pinlist la plus récemment utilisée en bas, dépliée.
    private var stack: [PinCategory] {
        categories.sorted { $0.lastActivity < $1.lastActivity }
    }

    private var toSortCount: Int {
        pins.filter { $0.category == nil }.count
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    header
                    titleRow
                    if toSortCount > 0 {
                        toSortBanner
                    }
                    if stack.isEmpty {
                        emptyState
                    } else {
                        pinlistStack
                    }
                }
                .padding(.horizontal, Spacing.screen)
                .padding(.top, Spacing.s)
            }
            .contentMargins(.bottom, Spacing.tabBarClearance, for: .scrollContent)
            .background(.paper)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .pinlist(let category):
                    PinlistDetailView(scope: .category(category))
                case .toSort:
                    PinlistDetailView(scope: .toSort)
                case .search:
                    SearchView()
                case .profile:
                    ProfileView()
                }
            }
            .sheet(isPresented: $showNewPinlist) {
                CategoryEditorView(category: nil)
            }
        }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(spacing: Spacing.s) {
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(height: 30)
                .accessibilityLabel("Pinpin")
            Spacer()
            RoundButton(systemImage: "magnifyingglass", accessibilityLabel: "Rechercher") {
                path.append(.search)
            }
            RoundButton(systemImage: "person", accessibilityLabel: "Mon profil") {
                path.append(.profile)
            }
        }
    }

    private var titleRow: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Mes Pinlists")
                    .pinFont(.screenTitle)
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("\(countLabel(pins.count, "pin")) · \(countLabel(categories.count, "Pinlist"))")
                    .pinFont(.label)
                    .foregroundStyle(.muted)
            }
            Spacer()
            RoundButton(systemImage: "plus", style: .ink, accessibilityLabel: "Nouvelle Pinlist") {
                showNewPinlist = true
            }
        }
    }

    private var toSortBanner: some View {
        NavigationLink(value: HomeRoute.toSort) {
            HStack(spacing: Spacing.m) {
                PinGlyph(size: 20)
                    .foregroundStyle(.ink)
                    .frame(width: 40, height: 40)
                    .background(.lilac, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(countLabel(toSortCount, "pin")) à trier")
                        .pinFont(.bodyStrong)
                        .foregroundStyle(.ink)
                    Text("Rangez-les dans une Pinlist")
                        .pinFont(.subtitle)
                        .foregroundStyle(.muted)
                }
                Spacer(minLength: 0)
                RoundIcon(systemImage: "arrow.right", style: .yellow, size: 36)
            }
            .padding(Spacing.m)
            .background(.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    /// Cartes qui se chevauchent, comme une pile de playlists.
    private var pinlistStack: some View {
        VStack(spacing: -PinlistCard.overlap) {
            ForEach(Array(stack.enumerated()), id: \.element.id) { index, category in
                NavigationLink(value: HomeRoute.pinlist(category)) {
                    PinlistCard(category: category, isExpanded: index == stack.count - 1)
                }
                .buttonStyle(.plain)
                .zIndex(Double(index))
            }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("Aucune Pinlist pour l'instant.")
                .pinFont(.bodyStrong)
                .foregroundStyle(.ink)
            Text("Créez-en une avec le bouton +, ou épinglez un lieu : il ira dans « À trier ».")
                .pinFont(.subtitle)
                .foregroundStyle(.muted)
        }
        .padding(Spacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.card, in: RoundedRectangle(cornerRadius: Radius.pinlistCard, style: .continuous))
    }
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
#Preview("Accueil") {
    HomeView()
        .environmentObject(AppNavigation())
        .environmentObject(BadgeCenter())
        .modelContainer(PreviewData.container)
}
#endif
