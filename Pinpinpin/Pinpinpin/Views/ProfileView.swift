import SwiftData
import SwiftUI

/// « Mon profil » : compteurs, parcours d'accueil et badges.
struct ProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var badges: BadgeCenter
    @Query private var pins: [Pin]
    @Query private var categories: [PinCategory]

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.m), count: 3)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                topBar
                Text("Mon profil")
                    .pinFont(.screenTitle)
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                stats
                Text("Mes badges")
                    .pinFont(.boardTitle)
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, Spacing.l)
                if let next = badges.nextBadge {
                    NextBadgeCard(badge: next)
                }
                LazyVGrid(columns: columns, spacing: Spacing.xl) {
                    ForEach(Badge.allCases) { badge in
                        BadgeMedal(badge: badge, isUnlocked: badges.isUnlocked(badge))
                    }
                }
                Text("Options")
                    .pinFont(.label)
                    .foregroundStyle(.muted)
                    .padding(.top, Spacing.l)
                QuickSaveOption()
                LockScreenSortTest()
                backupButton
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.top, Spacing.s)
        }
        .contentMargins(.bottom, Spacing.tabBarClearance, for: .scrollContent)
        .background(.paper)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await badges.checkInstalledWidgets()
            badges.refresh(pins: pins)
        }
    }

    /// Sauvegarde de tous les pins et Pinlists dans un fichier Pinpin (à garder dans Fichiers).
    /// Rouvrir ce fichier réimporte ce qui manque, sans doublons.
    private var backupButton: some View {
        ShareLink(item: PinPackageFile(name: "Sauvegarde Pinpin",
                                       package: PinPackage(pins: pins, categories: categories)),
                  preview: SharePreview("Sauvegarde Pinpin")) {
            HStack(spacing: Spacing.m) {
                Image(systemName: "externaldrive")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(.card)
                    .frame(width: 40, height: 40)
                    .background(.ink, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sauvegarder tous mes pins")
                        .pinFont(.bodyStrong)
                        .foregroundStyle(.ink)
                    Text("\(countLabel(pins.count, "pin")) et \(countLabel(categories.count, "Pinlist")), dans un fichier à garder dans Fichiers.")
                        .pinFont(.subtitle)
                        .foregroundStyle(.muted)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(Spacing.m)
            .background(.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(pins.isEmpty && categories.isEmpty)
    }

    private var topBar: some View {
        HStack {
            RoundButton(systemImage: "chevron.left", accessibilityLabel: "Retour") {
                dismiss()
            }
            Spacer()
            // Réglages de l'app dans iOS (localisation, appareil photo).
            RoundButton(systemImage: "slider.horizontal.3", accessibilityLabel: "Réglages") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        }
    }

    private var stats: some View {
        HStack(spacing: Spacing.m) {
            StatTile(value: pins.count, singular: "pin", plural: "pins", color: .pinYellow)
            StatTile(value: categories.count, singular: "Pinlist", plural: "Pinlists", color: .lilac)
            StatTile(value: badges.unlocked.count, singular: "badge", plural: "badges", color: .lime)
        }
    }
}

// MARK: - Option Pin express

struct QuickSaveOption: View {
    @AppStorage(QuickSaveSettings.enabledKey) private var isEnabled = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Toggle(isOn: $isEnabled) {
                HStack(spacing: Spacing.m) {
                    PinGlyph(size: 20)
                        .foregroundStyle(.card)
                        .frame(width: 40, height: 40)
                        .background(.ink, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Pin express")
                            .pinFont(.bodyStrong)
                            .foregroundStyle(.ink)
                        Text("Essai")
                            .pinFont(.label)
                            .foregroundStyle(.muted)
                    }
                }
            }
            .tint(.pinGreen)
            Text(isEnabled
                 ? "Ajoutez le widget « Pin express (essai) » sur l'écran verrouillé, ou le bouton « Pin express » à la place de la lampe torche : un toucher épingle votre position dans « À trier », sans ouvrir l'app."
                 : "Un toucher sur le widget ou le bouton Pin express épingle votre position dans « À trier », sans ouvrir l'app.")
                .pinFont(.subtitle)
                .foregroundStyle(.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Spacing.l)
        .background(.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}

// MARK: - Essai « Ranger depuis l'écran verrouillé »

/// Active l'activité « C'est pinné » après un Pin express, et montre le journal de l'essai.
struct LockScreenSortTest: View {
    @AppStorage(SortActivitySettings.enabledKey) private var isEnabled = false
    @AppStorage(QuickSaveSettings.enabledKey) private var quickSaveEnabled = false
    @State private var entries: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Toggle(isOn: $isEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ranger depuis l'écran verrouillé")
                        .pinFont(.bodyStrong)
                        .foregroundStyle(.ink)
                    Text("Essai")
                        .pinFont(.label)
                        .foregroundStyle(.muted)
                }
            }
            .tint(.pinGreen)
            Text(quickSaveEnabled
                 ? "Après un Pin express, l'écran verrouillé affiche « C'est pinné » et des pastilles pour ranger le pin. Chaque étape est notée ci-dessous."
                 : "Activez d'abord Pin express juste au-dessus.")
                .pinFont(.subtitle)
                .foregroundStyle(.muted)
                .fixedSize(horizontal: false, vertical: true)
            if isEnabled {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Journal")
                            .pinFont(.label)
                            .foregroundStyle(.muted)
                        Spacer()
                        if !entries.isEmpty {
                            ShareLink(item: entries.joined(separator: "\n")) {
                                Text("Partager").pinFont(.subtitle)
                            }
                            Button("Effacer") {
                                TestLog.clear()
                                entries = []
                            }
                            .pinFont(.subtitle)
                            .padding(.leading, Spacing.s)
                        }
                    }
                    if entries.isEmpty {
                        Text("Rien pour l'instant. Verrouillez l'iPhone, touchez Pin express, puis une pastille.")
                            .pinFont(.secondary)
                            .foregroundStyle(.muted)
                    } else {
                        ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                            Text(entry)
                                .pinFont(.secondary)
                                .foregroundStyle(.ink)
                                .textSelection(.enabled)
                        }
                    }
                }
                .padding(.top, Spacing.xs)
            }
        }
        .padding(Spacing.l)
        .background(.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .task { entries = TestLog.entries }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            entries = TestLog.entries
        }
    }
}

// MARK: - Compteur

struct StatTile: View {
    let value: Int
    let singular: String
    let plural: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(value)")
                .pinFont(.previewTitle)
            Text(value > 1 ? plural : singular)
                .pinFont(.subtitle)
        }
        .foregroundStyle(.ink)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Prochain badge

struct NextBadgeCard: View {
    let badge: Badge

    var body: some View {
        HStack(spacing: Spacing.l) {
            Image(badge.imageName(unlocked: false))
                .resizable()
                .scaledToFit()
                .frame(width: 104, height: 104)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Prochain badge")
                    .pinFont(.subtitle)
                    .foregroundStyle(.muted)
                Text(badge.title)
                    .pinFont(.cardName)
                    .foregroundStyle(.ink)
                Text(badge.summary)
                    .pinFont(.subtitle)
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.l)
        .background(.white, in: RoundedRectangle(cornerRadius: Board.radius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Badge en 3D

struct BadgeMedal: View {
    let badge: Badge
    let isUnlocked: Bool

    var body: some View {
        VStack(spacing: Spacing.s) {
            Image(badge.imageName(unlocked: isUnlocked))
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 112)
            Text(badge.title)
                .pinFont(isUnlocked ? .bodyStrong : .subtitle)
                .foregroundStyle(isUnlocked ? Color.ink : Color.muted)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isUnlocked
                            ? "\(badge.title), débloqué. \(badge.summary)."
                            : "\(badge.title), pas encore obtenu. Pour l'obtenir : \(badge.summary.lowercased()).")
    }
}

// MARK: - Écran « Nouveau badge »

/// Plein écran dans la couleur du badge, qui se balance doucement (immobile si les animations sont réduites).
struct BadgeUnlockedView: View {
    let badge: Badge
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var swing = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: Spacing.xl)
            Image(badge.imageName(unlocked: true, small: false))
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 320)
                .padding(.horizontal, 40)
                .rotationEffect(.degrees(reduceMotion ? 0 : (swing ? 4 : -4)), anchor: .center)
                .offset(y: reduceMotion ? 0 : (swing ? -6 : 6))
                .scaleEffect(appeared || reduceMotion ? 1 : 0.6)
                .accessibilityHidden(true)
            VStack(spacing: Spacing.s) {
                Text("Nouveau badge")
                    .pinFont(.bodyStrong)
                Text(badge.title)
                    .font(.system(size: 46, weight: .medium))
                    .tracking(-1)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                    .lineLimit(2)
                Text(badge.summary)
                    .pinFont(.boardBody)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(badge.onColor)
            .padding(.horizontal, Spacing.xl)
            .padding(.top, Spacing.xxl)
            Spacer(minLength: Spacing.xl)
            Button(action: onContinue) {
                Text("Continuer")
                    .pinFont(.bodyStrong)
                    .foregroundStyle(.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 64)
                    .background(.white, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, Board.margin)
            .padding(.bottom, Spacing.s)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(badge.color.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .sensoryFeedback(.success, trigger: appeared)
        .onAppear {
            guard !reduceMotion else { appeared = true; return }
            withAnimation(.spring(duration: 0.6, bounce: 0.35)) { appeared = true }
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { swing = true }
        }
    }
}

#if DEBUG
#Preview("Profil") {
    NavigationStack {
        ProfileView()
    }
    .environmentObject(BadgeCenter())
    .modelContainer(PreviewData.container)
}
#endif
