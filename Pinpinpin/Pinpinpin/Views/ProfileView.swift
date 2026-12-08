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
                OnboardingCard(done: badges.onboardingProgress,
                               total: Badge.onboarding.count,
                               next: badges.nextOnboardingBadge)
                Text("Mes badges")
                    .pinFont(.label)
                    .foregroundStyle(.muted)
                    .padding(.top, Spacing.s)
                LazyVGrid(columns: columns, spacing: Spacing.l) {
                    ForEach(Badge.allCases) { badge in
                        BadgeMedal(badge: badge, isUnlocked: badges.isUnlocked(badge))
                    }
                }
                Text("Options")
                    .pinFont(.label)
                    .foregroundStyle(.muted)
                    .padding(.top, Spacing.l)
                QuickSaveOption()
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

// MARK: - Parcours d'accueil

struct OnboardingCard: View {
    let done: Int
    let total: Int
    let next: Badge?

    private var fraction: CGFloat {
        total == 0 ? 0 : CGFloat(done) / CGFloat(total)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack {
                Text("Parcours d'accueil")
                    .pinFont(.bodyStrong)
                    .foregroundStyle(.card)
                Spacer()
                Text("\(done) / \(total)")
                    .pinFont(.label)
                    .foregroundStyle(.mutedOnDark)
            }
            Capsule()
                .fill(.inkRaised)
                .frame(height: 8)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(.pinGreen)
                            .frame(width: proxy.size.width * fraction)
                    }
                }
                .accessibilityHidden(true)
            Text(nextText)
                .pinFont(.subtitle)
                .foregroundStyle(.mutedOnDark)
        }
        .padding(Spacing.xl)
        .background(.ink, in: RoundedRectangle(cornerRadius: Radius.pinlistCard, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var nextText: String {
        guard let next else { return "Parcours terminé. Bravo !" }
        return "Prochain : \(next.hint) pour débloquer « \(next.title) »."
    }
}

// MARK: - Badge (pin's émaillé)

struct BadgeMedal: View {
    let badge: Badge
    let isUnlocked: Bool

    var body: some View {
        VStack(spacing: Spacing.s) {
            medal
            Text(badge.title)
                .pinFont(isUnlocked ? .bodyStrong : .body)
                .foregroundStyle(isUnlocked ? Color.ink : Color.muted)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isUnlocked
                            ? "\(badge.title), débloqué"
                            : "\(badge.title), verrouillé. Pour l'obtenir : \(badge.hint).")
    }

    @ViewBuilder
    private var medal: some View {
        if isUnlocked {
            // Émail de couleur, filet blanc, bord de couleur.
            Image(systemName: badge.systemImage)
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(badge.onColor)
                .frame(width: 68, height: 68)
                .background(badge.color, in: Circle())
                .overlay {
                    Circle()
                        .strokeBorder(.white, lineWidth: 3)
                        .padding(4)
                }
                .shadow(color: badge.color.opacity(0.35), radius: 8, y: 4)
        } else {
            Image(systemName: badge.systemImage)
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(.muted)
                .frame(width: 64, height: 64)
                .background(Color.disabledFill, in: Circle())
                .overlay {
                    Circle()
                        .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                        .foregroundStyle(Color.mutedOnDark)
                }
                .padding(2)
        }
    }
}

// MARK: - Bandeau « Badge débloqué »

struct BadgeToast: View {
    let badge: Badge

    var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: badge.systemImage)
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(badge.onColor)
                .frame(width: 36, height: 36)
                .background(badge.color, in: Circle())
                .overlay(Circle().strokeBorder(.white, lineWidth: 2).padding(2))
            VStack(alignment: .leading, spacing: 0) {
                Text("Badge débloqué")
                    .pinFont(.label)
                    .foregroundStyle(.mutedOnDark)
                Text(badge.title)
                    .pinFont(.bodyStrong)
                    .foregroundStyle(.card)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .padding(.trailing, 8)
        .background(.ink, in: Capsule())
        .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
        .padding(.horizontal, Spacing.screen)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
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
