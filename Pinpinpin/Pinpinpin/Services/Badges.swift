import Foundation
import SwiftUI
import WidgetKit

// MARK: - Les badges

enum Badge: String, CaseIterable, Identifiable {
    case firstPin, alwaysReady, tidy, sharer, pinpal, curious, regular, globePinner, nightOwl

    var id: String { rawValue }

    /// Les six badges du « Parcours d'accueil ».
    static let onboarding: [Badge] = [.firstPin, .alwaysReady, .tidy, .sharer, .pinpal, .curious]

    var title: String {
        switch self {
        case .firstPin: "Premier pin"
        case .alwaysReady: "Toujours prêt"
        case .tidy: "Bien rangé"
        case .sharer: "Passeur"
        case .pinpal: "Pinpal"
        case .curious: "Curieux"
        case .regular: "Régulier"
        case .globePinner: "Globe-pinner"
        case .nightOwl: "Noctambule"
        }
    }

    var systemImage: String {
        switch self {
        case .firstPin: "bolt"
        case .alwaysReady: "lock"
        case .tidy: "checkmark"
        case .sharer: "paperplane"
        case .pinpal: "person.2"
        case .curious: "magnifyingglass"
        case .regular: "clock"
        case .globePinner: "globe"
        case .nightOwl: "moon"
        }
    }

    /// Nom des images 3D (`badge-<nom>`, `-small`, `-a-debloquer`).
    private var slug: String {
        switch self {
        case .firstPin: "premier-pin"
        case .alwaysReady: "toujours-pret"
        case .tidy: "bien-range"
        case .sharer: "passeur"
        case .pinpal: "pinpal"
        case .curious: "curieux"
        case .regular: "regulier"
        case .globePinner: "globe-pinner"
        case .nightOwl: "noctambule"
        }
    }

    /// Image 3D : en couleur une fois débloqué, en pâte grise avant.
    func imageName(unlocked: Bool, small: Bool = true) -> String {
        unlocked ? "badge-\(slug)\(small ? "-small" : "")" : "badge-\(slug)-a-debloquer"
    }

    /// Couleur du fond du badge, reprise par l'écran « Nouveau badge ».
    var colorHex: String {
        switch self {
        case .firstPin, .regular: "#D9B8F3"
        case .alwaysReady, .nightOwl: "#4558C8"
        case .tidy: "#DFF37D"
        case .sharer, .globePinner: "#EE5E37"
        case .pinpal: "#FFDE00"
        case .curious: "#00983A"
        }
    }

    var color: Color { Color(hex: colorHex) }

    /// Texte posé sur la couleur du badge.
    var onColor: Color { PinlistPalette.foreground(on: colorHex) }

    /// Ce que récompense le badge (« Partager un pin ou une Pinlist »).
    var summary: String {
        switch self {
        case .firstPin: "Pinner son premier lieu"
        case .alwaysReady: "Ajouter le widget à l'écran verrouillé"
        case .tidy: "Créer sa première Pinlist"
        case .sharer: "Partager un pin ou une Pinlist"
        case .pinpal: "Ajouter un premier ami"
        case .curious: "Suivre une Pinlist publique"
        case .regular: "Pinner chaque semaine pendant un mois"
        case .globePinner: "Pinner dans trois villes différentes"
        case .nightOwl: "Pinner après minuit"
        }
    }

    /// Badges qui attendent le serveur (amis, Pinlists publiques) : jamais proposés comme « prochain ».
    var isComingSoon: Bool {
        self == .pinpal || self == .curious
    }

    /// Ce qu'il faut faire pour le débloquer (« partager un pin »).
    var hint: String {
        switch self {
        case .firstPin: "épingler votre premier lieu"
        case .alwaysReady: "ajouter le widget Pinpin sur l'écran verrouillé"
        case .tidy: "créer votre première Pinlist"
        case .sharer: "partager un pin"
        case .pinpal: "ajouter un premier ami (bientôt)"
        case .curious: "suivre une Pinlist publique (bientôt)"
        case .regular: "épingler un lieu chaque semaine pendant un mois"
        case .globePinner: "épingler dans trois villes différentes"
        case .nightOwl: "épingler un lieu après minuit"
        }
    }
}

// MARK: - Actions suivies

/// Actions qu'on ne peut pas déduire des données (enregistrées une fois pour toutes).
enum BadgeEvent: String {
    case createdPinlist, shared, usedWidget

    private var key: String {
        self == .usedWidget ? QuickPinUsage.key : "badges.event.\(rawValue)"
    }

    /// Utilisable depuis n'importe quel fil (exports de partage).
    func record() {
        // N'écrit qu'une fois : chaque écriture relance le calcul des badges.
        guard !happened else { return }
        UserDefaults.standard.set(true, forKey: key)
    }

    var happened: Bool {
        UserDefaults.standard.bool(forKey: key)
    }
}

// MARK: - Règles

enum BadgeRules {
    static func earned(pins: [Pin]) -> Set<Badge> {
        var result: Set<Badge> = []
        if !pins.isEmpty { result.insert(.firstPin) }
        if BadgeEvent.usedWidget.happened { result.insert(.alwaysReady) }
        if BadgeEvent.createdPinlist.happened { result.insert(.tidy) }
        if BadgeEvent.shared.happened { result.insert(.sharer) }
        if hasFourConsecutiveWeeks(pins) { result.insert(.regular) }
        if Set(pins.compactMap(\.city)).count >= 3 { result.insert(.globePinner) }
        if pins.contains(where: isAfterMidnight) { result.insert(.nightOwl) }
        // Pinpal et Curieux attendent le serveur (amis, Pinlists publiques).
        return result
    }

    /// Un pin entre minuit et 5 h.
    private static func isAfterMidnight(_ pin: Pin) -> Bool {
        Calendar.current.component(.hour, from: pin.createdAt) < 5
    }

    /// Au moins un pin par semaine pendant quatre semaines d'affilée.
    private static func hasFourConsecutiveWeeks(_ pins: [Pin]) -> Bool {
        let calendar = Calendar.current
        let weeks = Set(pins.compactMap { calendar.dateInterval(of: .weekOfYear, for: $0.createdAt)?.start })
        for start in weeks {
            var streak = true
            for offset in 1...3 {
                guard let next = calendar.date(byAdding: .weekOfYear, value: offset, to: start),
                      weeks.contains(next) else {
                    streak = false
                    break
                }
            }
            if streak { return true }
        }
        return false
    }
}

// MARK: - Suivi et annonces

/// Garde les badges débloqués (ils restent acquis même si on supprime des pins)
/// et annonce les nouveaux un par un.
@MainActor
final class BadgeCenter: ObservableObject {
    @Published private(set) var unlocked: [Badge: Date] = [:]
    /// Badge annoncé en ce moment (bandeau en haut de l'écran).
    @Published private(set) var announced: Badge?

    private var queue: [Badge] = []
    private let storageKey = "badges.unlocked"

    init() {
        let stored = UserDefaults.standard.dictionary(forKey: storageKey) as? [String: Double] ?? [:]
        for (raw, time) in stored {
            if let badge = Badge(rawValue: raw) {
                unlocked[badge] = Date(timeIntervalSince1970: time)
            }
        }
    }

    func isUnlocked(_ badge: Badge) -> Bool {
        unlocked[badge] != nil
    }

    /// Compte les badges du parcours d'accueil déjà débloqués.
    var onboardingProgress: Int {
        Badge.onboarding.filter(isUnlocked).count
    }

    /// Prochain badge du parcours d'accueil à débloquer.
    var nextOnboardingBadge: Badge? {
        Badge.onboarding.first { !isUnlocked($0) }
    }

    /// Prochain badge qu'on peut obtenir dès maintenant (parcours d'accueil d'abord).
    var nextBadge: Badge? {
        let order = Badge.onboarding + Badge.allCases.filter { !Badge.onboarding.contains($0) }
        return order.first { !isUnlocked($0) && !$0.isComingSoon }
    }

    func refresh(pins: [Pin]) {
        let earned = BadgeRules.earned(pins: pins)
        let newlyEarned = Badge.allCases.filter { earned.contains($0) && !isUnlocked($0) }
        guard !newlyEarned.isEmpty else { return }
        for badge in newlyEarned {
            unlocked[badge] = .now
        }
        save()
        queue.append(contentsOf: newlyEarned)
        if announced == nil { announceNext() }
    }

    func dismissAnnouncement() {
        announced = nil
        announceNext()
    }

    /// « Toujours prêt » : le widget ou le contrôle Pinpin est installé.
    func checkInstalledWidgets() async {
        if let widgets = try? await WidgetCenter.shared.currentConfigurations(),
           widgets.contains(where: { $0.kind == WidgetKinds.button || $0.kind == WidgetKinds.express }) {
            BadgeEvent.usedWidget.record()
        }
        if let controls = try? await ControlCenter.shared.currentControls(),
           controls.contains(where: { $0.kind == WidgetKinds.control || $0.kind == WidgetKinds.expressControl }) {
            BadgeEvent.usedWidget.record()
        }
    }

    private func announceNext() {
        guard !queue.isEmpty else { return }
        announced = queue.removeFirst()
    }

    private func save() {
        var stored: [String: Double] = [:]
        for (badge, date) in unlocked {
            stored[badge.rawValue] = date.timeIntervalSince1970
        }
        UserDefaults.standard.set(stored, forKey: storageKey)
    }
}
