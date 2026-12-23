import StoreKit
import SwiftUI

/// What Studio Buddy Pro unlocks. Each case says why the Pro screen was opened.
enum ProFeature: String, Identifiable {
    case general, listen, projects, rec, chop
    var id: String { rawValue }
}

/// Studio Buddy Pro: a one-time, non-consumable in-app purchase (StoreKit 2).
/// Free users see the Pro features with a "PRO" badge; touching one opens the Pro screen.
/// Owners of the 1.0 (installed before the Pro version existed) get Pro for free.
@MainActor
final class ProStore: ObservableObject {
    static let productID = "fr.benjaminmenard.studiobuddy.pro"
    /// Projects allowed without Pro (the texts say "3": change them too).
    static let freeProjects = 3
    /// Launch phase: the whole app is free, Pro included, with no purchase anywhere (no badge,
    /// no banner, no Pro screen, no StoreKit call). To start selling Pro later: set this to false
    /// and `firstPaidBuild` to the build number of that version, so that everyone who installed
    /// an earlier build keeps Pro for free.
    static let freeForEveryone = true
    /// First build that sells Pro: whoever first installed an earlier build keeps everything.
    private static let firstPaidBuild = 3

    @Published private(set) var isPro: Bool
    /// Pro offered as a gift to the 1.0's users (no purchase).
    @Published private(set) var isGift = false
    @Published private(set) var product: Product?
    @Published private(set) var busy = false
    @Published var message = ""
    /// Set to open the Pro screen (from the root view).
    @Published var offer: ProFeature?

    private static let cacheKey = "pro.unlocked"
    private var updates: Task<Void, Never>?

    init() {
        // Last known state, so Pro features do not flicker off at launch while StoreKit answers
        isPro = Self.freeForEveryone || UserDefaults.standard.bool(forKey: Self.cacheKey)
        guard !Self.freeForEveryone else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let t) = result { await t.finish() }
                await self?.refresh()
            }
        }
        Task { await refresh(); await loadProduct() }
    }

    deinit { updates?.cancel() }

    /// True when Pro is unlocked; otherwise opens the Pro screen and returns false.
    @discardableResult
    func require(_ feature: ProFeature) -> Bool {
        if isPro { return true }
        offer = feature
        return false
    }

    /// Same, for a screen shown in a sheet or a full-screen cover: that one closes first
    /// (`close`), then the Pro screen opens from the root.
    func require(_ feature: ProFeature, closing close: () -> Void) -> Bool {
        if isPro { return true }
        close()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in self?.offer = feature }
        return false
    }

    func canCreateProject(count: Int) -> Bool { isPro || count < Self.freeProjects }

    func loadProduct() async {
        guard product == nil else { return }
        product = try? await Product.products(for: [Self.productID]).first
    }

    func refresh() async {
        guard !Self.freeForEveryone else { return }
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, t.productID == Self.productID, t.revocationDate == nil { owned = true }
        }
        var gift = false
        if !owned, case .verified(let app)? = try? await AppTransaction.shared,
           app.environment == .production, let build = Int(app.originalAppVersion) {
            // On iOS, originalAppVersion is the build number (CFBundleVersion) first installed
            gift = build < Self.firstPaidBuild
        }
        isGift = gift && !owned
        set(owned || gift)
    }

    func purchase() async {
        if product == nil { await loadProduct() }
        guard let product else {
            message = L("L’App Store ne répond pas. Vérifiez la connexion et réessayez.")
            return
        }
        busy = true; message = ""
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                if case .verified(let t) = result {
                    await t.finish()
                    set(true)
                } else {
                    message = L("L’achat n’a pas pu être vérifié.")
                }
            case .pending:
                message = L("Achat en attente d’approbation.")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = L("L’achat n’a pas abouti. Réessayez.")
        }
    }

    func restore() async {
        busy = true; message = ""
        defer { busy = false }
        try? await AppStore.sync()
        await refresh()
        if !isPro { message = L("Aucun achat Pro trouvé pour ce compte Apple.") }
    }

    private func set(_ on: Bool) {
        isPro = on
        UserDefaults.standard.set(on, forKey: Self.cacheKey)
    }
}

// MARK: - Badge and banner

/// Small mint "PRO" badge next to a locked feature (hidden once Pro is unlocked).
struct ProBadge: View {
    @EnvironmentObject private var pro: ProStore
    var body: some View {
        if !pro.isPro {
            MonoLabel(text: "Pro", size: 10, tracking: 0.14)
                .foregroundStyle(Color.acMintInk)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(Color.acMint, in: Capsule())
                .accessibilityLabel(L("Réservé à Pro"))
        }
    }
}

/// Card that invites to go Pro, at the moments where it makes sense.
struct ProBanner: View {
    @EnvironmentObject private var pro: ProStore
    let feature: ProFeature
    let title: String
    let text: String

    var body: some View {
        if !pro.isPro {
            Button { pro.offer = feature } label: {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            ProBadge()
                            Text(title).font(.system(size: 18, weight: .regular)).foregroundStyle(Color.acInk)
                        }
                        Text(text).font(.text(15)).foregroundStyle(Color.acMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.acMint)
                }
                .padding(18)
                .background(Color.acChip, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.acMint.opacity(0.35), lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 20))
            }
            .buttonStyle(PressScale())
        }
    }
}

// MARK: - Pro screen

/// Full-screen black page: what Pro unlocks, the price, buy and restore.
struct ProSheet: View {
    @EnvironmentObject private var pro: ProStore
    let feature: ProFeature
    let close: () -> Void

    private var lead: String {
        switch feature {
        case .general: return L("Tout Studio Buddy, sans limite.")
        case .listen: return L("Écoutez votre mix sur d’autres appareils et sur les plateformes.")
        case .projects: return L("Vous avez atteint 3 projets. Passez à Pro pour en créer autant que vous voulez.")
        case .rec: return L("Le clic, le décompte et l’enregistrement en un geste.")
        case .chop: return L("Assemblez vos blocs et exportez le morceau.")
        }
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        ProBadge()
                        MonoLabel(text: L("Achat unique"), size: 12, tracking: 0.16).foregroundStyle(Color.acMuted)
                    }
                    .padding(.top, 8)
                    Text("Studio Buddy Pro")
                        .font(.display(44)).tracking(-1.2)
                        .padding(.top, 18)
                    Text(lead).font(.text(19)).foregroundStyle(Color.acMuted)
                        .padding(.top, 12)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(alignment: .leading, spacing: 0) {
                        item("headphones", L("Écouter sur"), L("Téléphone, écouteurs, voiture, enceinte Bluetooth."), highlight: feature == .listen)
                        item("speaker.wave.3", L("Normalisation"), L("Aperçu du volume sur Spotify, Apple Music et YouTube."), highlight: feature == .listen)
                        item("square.stack.3d.up", L("Projets illimités"), L("Gratuit : jusqu’à 3 projets."), highlight: feature == .projects)
                        item("metronome", L("Clic et décompte"), L("Dans Rec, au casque."), highlight: feature == .rec)
                        item("record.circle", L("Widget et Siri"), L("Enregistrer une idée depuis l’écran verrouillé."), highlight: feature == .rec)
                        item("scissors", L("Chop complet"), L("Arranger les blocs et exporter en WAV."), highlight: feature == .chop)
                    }
                    .padding(.top, 28)

                    if pro.isPro {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.acMint)
                            Text(pro.isGift ? L("Pro est offert aux utilisateurs de la première version. Merci !")
                                            : L("Pro est activé. Merci !"))
                                .font(.text(17))
                        }
                        .padding(.top, 32)
                    } else {
                        Button { Task { await pro.purchase() } } label: {
                            HStack(spacing: 10) {
                                if pro.busy { ProgressView().tint(Color.acMintInk) }
                                Text(pro.product.map { L("Débloquer Pro · \($0.displayPrice)") } ?? L("Débloquer Pro"))
                                    .font(.system(size: 19, weight: .regular))
                            }
                            .foregroundStyle(Color.acMintInk)
                            .frame(maxWidth: .infinity).frame(height: 58)
                            .background(Color.acMint, in: Capsule())
                            .contentShape(Capsule())
                        }
                        .buttonStyle(PressScale())
                        .disabled(pro.busy)
                        .padding(.top, 32)

                        MonoLabel(text: L("Paiement unique, sans abonnement"), size: 11, tracking: 0.14)
                            .foregroundStyle(Color.acMuted)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 12)

                        Button { Task { await pro.restore() } } label: {
                            Text(L("Restaurer mes achats")).font(.text(16)).underline()
                                .foregroundStyle(Color.acInk)
                                .frame(maxWidth: .infinity).frame(minHeight: 44)
                        }
                        .disabled(pro.busy)
                        .padding(.top, 14)
                    }

                    if !pro.message.isEmpty {
                        Text(pro.message).font(.text(15)).foregroundStyle(Color.acWarn)
                            .frame(maxWidth: .infinity)
                            .multilineTextAlignment(.center)
                            .padding(.top, 10)
                    }
                }
                .padding(.horizontal, 20).padding(.top, 56).padding(.bottom, 40)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)

            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.acInk)
                    .frame(width: 40, height: 40)
                    .overlay(Circle().strokeBorder(Color.acLine, lineWidth: 1.5))
                    .contentShape(Circle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("Fermer"))
            .padding(.trailing, 16).padding(.top, 12)
        }
        .background(Color.acBackground.ignoresSafeArea())
        .foregroundStyle(Color.acInk)
        .preferredColorScheme(.dark)
        .task { await pro.loadProduct() }
        .onAppear { pro.message = "" }
        .onChange(of: pro.isPro) { _, on in
            // Bought: a short moment to read the thank-you, then back to the app
            if on && !pro.isGift { DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: close) }
        }
    }

    private func item(_ symbol: String, _ title: String, _ text: String, highlight: Bool) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(highlight ? Color.acMintInk : Color.acMint)
                .frame(width: 40, height: 40)
                .background(Circle().fill(highlight ? Color.acMint : Color.acChip))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 18, weight: .regular))
                Text(text).font(.text(15)).foregroundStyle(Color.acMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 12)
    }
}
