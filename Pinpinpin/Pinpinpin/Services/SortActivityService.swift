import ActivityKit
import SwiftData
import UIKit

/// Essai « Ranger depuis l'écran verrouillé » : lance l'activité après un Pin express,
/// range le pin quand on touche une pastille, et note chaque étape dans un journal
/// (Mon profil › Essai écran verrouillé) pour savoir ce qui marche sur l'iPhone verrouillé.
@MainActor
enum SortActivityService {
    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: SortActivitySettings.enabledKey)
    }

    /// Lance l'activité pour un pin qui vient d'être posé. N'échoue jamais : le pin est déjà enregistré.
    static func start(for pin: Pin, in context: ModelContext) {
        guard isEnabled else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            TestLog.add("Activité refusée : les activités en direct sont désactivées pour Pinpin (Réglages › Pinpin).")
            return
        }
        let lists = (try? context.fetch(FetchDescriptor<PinCategory>())) ?? []
        let created = lists.filter { $0.originKey == nil }
        let originals = lists
            .filter { $0.originKey != nil }
            .sorted { (DefaultCategories.order(of: $0.originKey) ?? 0) < (DefaultCategories.order(of: $1.originKey) ?? 0) }
        let pinlists = (originals + created).prefix(5).map {
            SortActivityAttributes.Pinlist(id: $0.id.uuidString, name: $0.name, colorHex: $0.colorHex)
        }
        let attributes = SortActivityAttributes(pinID: pin.id.uuidString,
                                                placeName: pin.displayTitle,
                                                pinlists: Array(pinlists))
        // Une seule activité à la fois : la précédente laisse la place.
        for activity in Activity<SortActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        do {
            _ = try Activity.request(attributes: attributes,
                                     content: ActivityContent(state: .init(), staleDate: .now.addingTimeInterval(3600)),
                                     pushType: nil)
            TestLog.add("Activité lancée (\(pinlists.count) Pinlists proposées).")
        } catch {
            TestLog.add("Activité impossible : \(error.localizedDescription)")
        }
    }

    /// Pastille touchée : le pin passe dans la Pinlist, l'activité affiche « Rangé dans … » puis s'efface.
    static func file(pinID: String, pinlistID: String) async {
        TestLog.add("Pastille touchée (\(lockState)).")
        let context = ModelContext(PinStore.container)
        guard let pinUUID = UUID(uuidString: pinID), let listUUID = UUID(uuidString: pinlistID) else { return }
        do {
            let pin = try context.fetch(FetchDescriptor<Pin>(predicate: #Predicate { $0.id == pinUUID })).first
            let list = try context.fetch(FetchDescriptor<PinCategory>(predicate: #Predicate { $0.id == listUUID })).first
            guard let pin, let list else {
                TestLog.add("Pin ou Pinlist introuvable.")
                await end(pinID: pinID, state: .init(), after: 0)
                return
            }
            pin.category = list
            try context.save()
            TestLog.add("Pin rangé dans \(list.name).")
            await end(pinID: pinID, state: .init(filedName: list.name, filedColorHex: list.colorHex), after: 4)
        } catch {
            TestLog.add("Rangement impossible : \(error.localizedDescription)")
        }
    }

    /// « Plus tard » : le pin reste dans « À trier ».
    static func later(pinID: String) async {
        TestLog.add("« Plus tard » touché (\(lockState)).")
        await end(pinID: pinID, state: .init(), after: 0)
    }

    private static func end(pinID: String, state: SortActivityAttributes.ContentState, after seconds: TimeInterval) async {
        for activity in Activity<SortActivityAttributes>.activities where activity.attributes.pinID == pinID {
            let policy: ActivityUIDismissalPolicy = seconds > 0 ? .after(.now.addingTimeInterval(seconds)) : .immediate
            await activity.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: policy)
        }
    }

    /// « iPhone verrouillé » si les données protégées ne sont pas accessibles (écran verrouillé avec code).
    static var lockState: String {
        let locked = !UIApplication.shared.isProtectedDataAvailable
        let state = UIApplication.shared.applicationState == .active ? "app ouverte" : "app en arrière-plan"
        return locked ? "iPhone verrouillé, \(state)" : "iPhone déverrouillé, \(state)"
    }
}

// MARK: - Journal de l'essai

/// Les 40 dernières étapes de l'essai, avec l'heure (gardées dans l'app, jamais envoyées).
@MainActor
enum TestLog {
    static let key = "lockScreenTest.log"

    static var entries: [String] {
        UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    static func add(_ message: String) {
        let time = Date.now.formatted(date: .omitted, time: .standard)
        var list = entries
        list.insert("\(time) · \(message)", at: 0)
        UserDefaults.standard.set(Array(list.prefix(40)), forKey: key)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
