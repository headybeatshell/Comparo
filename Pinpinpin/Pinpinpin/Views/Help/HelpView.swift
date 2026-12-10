import SwiftUI

/// L'aide des premiers pas : quatre pages, au premier lancement ou depuis « Mon profil ».
struct HelpView: View {
    enum Mode {
        /// Premier lancement (ou première ouverture après la mise à jour) : « Passer », « C'est parti ».
        case firstLaunch
        /// Depuis « Mon profil » : « Fermer », « Compris ».
        case fromProfile
    }

    let mode: Mode
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: Int? = 0

    private let pages = HelpPage.all
    private var current: Int { page ?? 0 }
    private var isLast: Bool { current == pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .padding(.horizontal, Spacing.screen)
                .padding(.top, Spacing.s)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(pages.indices, id: \.self) { index in
                        HelpPageView(page: pages[index], number: index + 1, total: pages.count)
                            .containerRelativeFrame(.horizontal)
                            .id(index)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $page)
            .padding(.top, Spacing.m)

            dots
                .padding(.top, Spacing.m)
            mainButton
                .padding(.horizontal, Spacing.screen)
                .padding(.top, Spacing.l)
                .padding(.bottom, Spacing.s)
        }
        .background(Color.paper.ignoresSafeArea())
    }

    // MARK: - Haut

    private var topBar: some View {
        HStack {
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(height: 34)
                .accessibilityLabel("Pinpin")
            Spacer()
            Button(mode == .firstLaunch ? "Passer" : "Fermer", action: onDone)
                .buttonStyle(PillButtonStyle(style: .card))
        }
    }

    // MARK: - Bas

    /// Quatre points : le point actif est allongé et foncé.
    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(pages.indices, id: \.self) { index in
                Capsule()
                    .fill(index == current ? Color.ink : Color.rule)
                    .frame(width: index == current ? 22 : 8, height: 8)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: current)
        .accessibilityHidden(true)
    }

    private var mainButton: some View {
        Button {
            if isLast {
                onDone()
            } else if reduceMotion {
                page = current + 1
            } else {
                withAnimation(.easeInOut(duration: 0.35)) { page = current + 1 }
            }
        } label: {
            Text(isLast ? (mode == .firstLaunch ? "C'est parti" : "Compris") : "Suivant")
                .pinFont(.bodyStrong)
                .foregroundStyle(isLast ? Color.ink : Color.card)
                .frame(maxWidth: .infinity, minHeight: 62)
                .background(isLast ? Color.pinYellow : Color.ink, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Une page

struct HelpPage {
    let colorHex: String
    let title: LocalizedStringKey
    let text: LocalizedStringKey
    let visual: Visual

    enum Visual { case lockScreen, pinlists, nearby, share }

    static let all: [HelpPage] = [
        HelpPage(colorHex: "#4558C8", title: "Pinne sans ouvrir l'app",
                 text: "Un lieu te plaît ? Touche le bouton Pinpin sur ton écran verrouillé : l'endroit où tu es est enregistré.",
                 visual: .lockScreen),
        HelpPage(colorHex: "#D9B8F3", title: "Range dans tes Pinlists",
                 text: "Restos, Bars, Nature… ou tes propres listes. Ce que tu n'as pas rangé t'attend dans « À trier ».",
                 visual: .pinlists),
        HelpPage(colorHex: "#DFF37D", title: "Retrouve tes pins",
                 text: "« Près de moi » les classe par distance. Avec la cloche d'une Pinlist, Pinpin te prévient quand tu passes à côté.",
                 visual: .nearby),
        HelpPage(colorHex: "#EE5E37", title: "Ajoute et partage",
                 text: "Vu sur Instagram ou dans Maps ? Touche Partager, puis Pinpin. Et crée des Pinlists à plusieurs avec tes amis.",
                 visual: .share),
    ]
}

/// La carte de couleur, le titre et le texte. Le texte défile sous la carte en grande taille,
/// sans jamais passer sous le bouton (qui est hors de la page).
private struct HelpPageView: View {
    let page: HelpPage
    let number: Int
    let total: Int

    var body: some View {
        GeometryReader { proxy in
            let width = min(342, proxy.size.width - 48)
            // 342 × 420 sur un écran de 390 × 844 ; plus bas sur les petits écrans, pour laisser le titre.
            let height = min(width * 420 / 342, max(proxy.size.height - 170, 240))
            VStack(alignment: .leading, spacing: 0) {
                HelpCard(visual: page.visual, colorHex: page.colorHex)
                    .frame(width: width, height: height)
                    .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
                    .accessibilityHidden(true)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(page.title)
                            .pinFont(.previewTitle)
                            .fontWeight(.medium)
                            .foregroundStyle(.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(page.text)
                            .font(.body) // 17 pt, suit la taille du texte
                            .foregroundStyle(.muted)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Spacing.xl)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(Text("Étape \(number) sur \(total)") + Text(", ") + Text(page.title)
                                        + Text(". ") + Text(page.text))
                }
                .frame(width: width)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }
}
