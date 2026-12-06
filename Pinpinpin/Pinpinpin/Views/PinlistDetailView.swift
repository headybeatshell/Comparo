import CoreLocation
import SwiftData
import SwiftUI

enum PinlistScope {
    case category(PinCategory)
    /// Les pins sans Pinlist.
    case toSort
}

/// Détail d'une Pinlist : couverture, partage, pins, Pinlists de curateurs.
struct PinlistDetailView: View {
    let scope: PinlistScope

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var navigation: AppNavigation
    @Query(sort: \Pin.createdAt, order: .reverse) private var allPins: [Pin]
    @Query(sort: \PinCategory.name) private var categories: [PinCategory]

    @State private var showEditor = false
    @State private var confirmDelete = false
    @State private var locationManager = CLLocationManager()

    private var category: PinCategory? {
        if case .category(let category) = scope { return category }
        return nil
    }

    private var pins: [Pin] {
        guard let category else { return allPins.filter { $0.category == nil } }
        return allPins.filter { $0.category?.id == category.id }
    }

    private var title: String {
        category?.name ?? "À trier"
    }

    private var colorHex: String {
        category?.colorHex ?? "#CFCFCA"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                topBar
                PinlistCover(title: title,
                             label: category.map { "Pinlist · \($0.visibility.label)" } ?? "Pins sans Pinlist",
                             subtitle: coverSubtitle,
                             colorHex: colorHex,
                             symbol: category?.symbol ?? "mappin")
                actions
                pinsSection
                if category != nil {
                    CuratorsSection()
                        .padding(.top, Spacing.s)
                }
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.top, Spacing.s)
        }
        .contentMargins(.bottom, Spacing.tabBarClearance, for: .scrollContent)
        .background(.paper)
        .toolbar(.hidden, for: .navigationBar)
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

    // MARK: - Sections

    private var coverSubtitle: String {
        var parts = [countLabel(pins.count, "pin")]
        if let place = mainPlace { parts.append(place) }
        return parts.joined(separator: " · ")
    }

    private var mainPlace: String? {
        let counts = Dictionary(pins.compactMap(\.city).map { ($0, 1) }, uniquingKeysWith: +)
        return counts.max { $0.value < $1.value }?.key
    }

    private var topBar: some View {
        HStack {
            RoundButton(systemImage: "chevron.left", accessibilityLabel: "Retour") {
                dismiss()
            }
            Spacer()
            if category != nil {
                Menu {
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
                } label: {
                    RoundIcon(systemImage: "ellipsis")
                }
                .accessibilityLabel("Options")
            }
        }
    }

    private var actions: some View {
        HStack(spacing: Spacing.m) {
            Menu {
                ShareLink(item: PinPackageFile(name: title,
                                               package: PinPackage(pins: pins, categories: category.map { [$0] } ?? [])),
                          preview: SharePreview(title)) {
                    Label("Avec un ami Pinpinpin", systemImage: "square.and.arrow.up")
                }
                ShareLink(item: SharedText(text: ShareText.text(title: title, pins: pins)),
                          preview: SharePreview(title)) {
                    Label("En liens Plans", systemImage: "link")
                }
            } label: {
                actionLabel("Partager", systemImage: "square.and.arrow.up", style: .ink)
            }
            .disabled(pins.isEmpty)

            if let category {
                Button {
                    navigation.showOnMap(category)
                } label: {
                    actionLabel("Voir sur la carte", systemImage: "map", style: .card)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func actionLabel(_ title: String, systemImage: String, style: RoundStyle) -> some View {
        Label(title, systemImage: systemImage)
            .pinFont(.bodyStrong)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(style.foreground)
            .frame(maxWidth: .infinity)
            .frame(height: Spacing.tapTarget)
            .background(style.background, in: Capsule())
    }

    private var pinsSection: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("Pins · plus récents d'abord")
                .pinFont(.label)
                .foregroundStyle(.muted)
                .padding(.top, Spacing.s)
            if pins.isEmpty {
                Text(category == nil
                     ? "Tout est rangé."
                     : "Aucun pin pour l'instant. Choisissez cette Pinlist en épinglant un lieu.")
                    .pinFont(.subtitle)
                    .foregroundStyle(.muted)
            }
            ForEach(pins) { pin in
                NavigationLink {
                    PinDetailView(pin: pin)
                } label: {
                    PinCard(pin: pin, distance: DistanceText.from(locationManager.location, to: pin))
                }
                .buttonStyle(.plain)
                .contextMenu { pinMenu(for: pin) }
            }
        }
    }

    /// Appui long sur un pin : le ranger dans une autre Pinlist, ou le supprimer.
    @ViewBuilder
    private func pinMenu(for pin: Pin) -> some View {
        Menu {
            ForEach(categories) { target in
                Button(target.name) {
                    pin.category = target
                    try? context.save()
                }
                .disabled(target.id == pin.category?.id)
            }
            if pin.category != nil {
                Button("À trier") {
                    pin.category = nil
                    try? context.save()
                }
            }
        } label: {
            Label("Ranger dans…", systemImage: "folder")
        }
        Button(role: .destructive) {
            context.delete(pin)
            try? context.save()
        } label: {
            Label("Supprimer", systemImage: "trash")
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

// MARK: - Couverture

struct PinlistCover: View {
    let title: String
    let label: String
    let subtitle: String
    let colorHex: String
    let symbol: String

    private var foreground: Color {
        PinlistPalette.foreground(on: colorHex)
    }

    /// Icône posée sur le rond clair : la couleur de la Pinlist si elle est foncée.
    private var iconColor: Color {
        foreground == .card ? Color(hex: colorHex) : PinlistPalette.accent(on: colorHex)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(label)
                .pinFont(.label)
            Spacer(minLength: Spacing.xxl)
            Text(title)
                .pinFont(.coverTitle)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
            Text(subtitle)
                .pinFont(.subtitle)
                .fontWeight(.medium)
        }
        .foregroundStyle(foreground)
        .padding(Spacing.xl)
        .frame(maxWidth: .infinity, minHeight: 220, alignment: .leading)
        .background(alignment: .topTrailing) {
            ZStack {
                Circle()
                    .fill(.white.opacity(0.2))
                    .frame(width: 220, height: 220)
                    .offset(x: -50, y: 60)
                PinlistSymbol(symbol: symbol, size: 30)
                    .foregroundStyle(iconColor)
                    .frame(width: 76, height: 76)
                    .background(.card, in: Circle())
                    .offset(x: -68, y: 72)
            }
            // Point d'ancrage : le coin en haut à droite de la couverture.
            .frame(width: 0, height: 0)
        }
        .background(Color(hex: colorHex))
        .clipShape(RoundedRectangle(cornerRadius: Radius.cover, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Carte de pin

struct PinCard: View {
    let pin: Pin
    let distance: String?

    private var details: String {
        let ago = pin.createdAt.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated))
        let capitalized = ago.prefix(1).uppercased() + String(ago.dropFirst())
        var parts: [String] = [capitalized]
        if let distance { parts.append(distance) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 14) {
            PinTile(pin: pin, size: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(pin.displayTitle)
                    .pinFont(.bodyStrong)
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                Text(details)
                    .pinFont(.subtitle)
                    .foregroundStyle(.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(.muted)
        }
        .padding(10)
        .padding(.trailing, 8)
        .background(.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Radius.card))
    }
}

// MARK: - Pinlists de curateurs (données fictives en attendant le back-end)

struct CuratorPinlist: Identifiable {
    let id = UUID()
    let name: String
    let curator: String
    let pinCount: Int
    let colorHex: String

    static let samples = [
        CuratorPinlist(name: "Friperies du 18e", curator: "Nadia", pinCount: 24, colorHex: "#C4E6CF"),
        CuratorPinlist(name: "Cafés pour bosser", curator: "Malik", pinCount: 17, colorHex: "#F2D45C"),
    ]
}

struct CuratorsSection: View {
    @State private var followed: Set<UUID> = []

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("Pinlists de curateurs à suivre")
                .pinFont(.label)
                .foregroundStyle(.muted)
            ForEach(CuratorPinlist.samples) { item in
                CuratorCard(item: item, isFollowed: followed.contains(item.id)) {
                    if followed.contains(item.id) {
                        followed.remove(item.id)
                    } else {
                        followed.insert(item.id)
                    }
                }
            }
        }
    }
}

struct CuratorCard: View {
    let item: CuratorPinlist
    let isFollowed: Bool
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Text(String(item.curator.prefix(1)))
                .pinFont(.label)
                .fontWeight(.bold)
                .foregroundStyle(.ink)
                .frame(width: 52, height: 52)
                .background(Color(hex: item.colorHex), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .pinFont(.bodyStrong)
                    .foregroundStyle(.card)
                    .lineLimit(1)
                Text("par \(item.curator) · \(countLabel(item.pinCount, "pin"))")
                    .pinFont(.subtitle)
                    .foregroundStyle(.mutedOnDark)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button(isFollowed ? "Suivi" : "Suivre", action: onToggle)
                .buttonStyle(PillButtonStyle(style: .card))
        }
        .padding(12)
        .background(.ink, in: RoundedRectangle(cornerRadius: Radius.card + 4, style: .continuous))
    }
}

#if DEBUG
#Preview("Pinlist · Shopping") {
    let container = PreviewData.container
    let shopping = try! container.mainContext.fetch(FetchDescriptor<PinCategory>())
        .first { $0.name == "Shopping" }!
    return NavigationStack {
        PinlistDetailView(scope: .category(shopping))
    }
    .environmentObject(AppNavigation())
    .modelContainer(container)
}
#endif
