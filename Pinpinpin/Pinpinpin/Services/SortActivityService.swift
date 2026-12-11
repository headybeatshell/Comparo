import Foundation
import ActivityKit
import SwiftData

/// Ranger depuis l'écran verrouillé : lance l'activité « C'est pinné » après un Pin express,
/// et range le pin quand on touche une pastille.
@MainActor
enum SortActivityService {
    /// Lance l'activité pour un pin qui vient d'être posé. N'échoue jamais : le pin est déjà enregistré.
    static func start(for pin: Pin, in context: ModelContext) {
        // Ménage : journal de l'essai, devenu inutile.
        UserDefaults.standard.removeObject(forKey: "lockScreenTest.log")
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let lists = (try? context.fetch(FetchDescriptor<PinCategory>())) ?? []
        let created = lists.filter { $0.originKey == nil && $0.canAddPins }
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
        // Sans activité, le pin reste simplement dans « À trier ».
        _ = try? Activity.request(attributes: attributes,
                                  content: ActivityContent(state: .init(), staleDate: .now.addingTimeInterval(3600)),
                                  pushType: nil)
    }

    /// Pastille touchée : le pin passe dans la Pinlist, l'activité affiche « Rangé dans … » puis s'efface.
    static func file(pinID: String, pinlistID: String) async {
        let context = ModelContext(PinStore.container)
        guard let pinUUID = UUID(uuidString: pinID), let listUUID = UUID(uuidString: pinlistID) else { return }
        do {
            let pin = try context.fetch(FetchDescriptor<Pin>(predicate: #Predicate { $0.id == pinUUID })).first
            let list = try context.fetch(FetchDescriptor<PinCategory>(predicate: #Predicate { $0.id == listUUID })).first
            guard let pin, let list else {
                await end(pinID: pinID, state: .init(), after: 0)
                return
            }
            pin.category = list
            try context.save()
            await end(pinID: pinID, state: .init(filedName: list.name, filedColorHex: list.colorHex), after: 4)
        } catch {
            // Le pin reste dans « À trier » ; l'activité s'efface.
            await end(pinID: pinID, state: .init(), after: 0)
        }
    }

    /// « Plus tard » : le pin reste dans « À trier ».
    static func later(pinID: String) async {
        await end(pinID: pinID, state: .init(), after: 0)
    }

    private static func end(pinID: String, state: SortActivityAttributes.ContentState, after seconds: TimeInterval) async {
        for activity in Activity<SortActivityAttributes>.activities where activity.attributes.pinID == pinID {
            let policy: ActivityUIDismissalPolicy = seconds > 0 ? .after(.now.addingTimeInterval(seconds)) : .immediate
            await activity.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: policy)
        }
    }
}
