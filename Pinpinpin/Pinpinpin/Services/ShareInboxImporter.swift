import CoreLocation
import SwiftData
import UIKit

/// Ajoute à la base les pins déposés par l'extension « Ajouter à Pinpin », et tient à jour
/// la liste des Pinlists qu'elle propose.
@MainActor
enum ShareInboxImporter {
    /// Ajoute les pins en attente. Renvoie les identifiants des pins ajoutés.
    @discardableResult
    static func importPending(into context: ModelContext) -> [UUID] {
        importPinlists(into: context)
        let items = ShareInbox.pending()
        guard !items.isEmpty else { return [] }
        let categories = (try? context.fetch(FetchDescriptor<PinCategory>())) ?? []
        let known = Set(((try? context.fetch(FetchDescriptor<Pin>())) ?? []).map(\.id))

        var added: [UUID] = []
        for item in items where !known.contains(item.id) {
            let coordinate: CLLocationCoordinate2D
            let isMedia = item.mediaKind != nil
            if let latitude = item.latitude, let longitude = item.longitude {
                coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            } else if isMedia {
                // Vidéo ou titre : pas de lieu du tout.
                coordinate = CLLocationCoordinate2D(latitude: 0, longitude: 0)
            } else {
                // Lieu non trouvé : le pin attend dans « À trier », là où l'on se trouve.
                coordinate = CLLocationManager().location?.coordinate
                    ?? CLLocationCoordinate2D(latitude: 0, longitude: 0)
            }
            let pin = Pin(title: item.title, coordinate: coordinate, address: item.address,
                          category: categories.first { $0.id == item.pinlistID }, createdAt: item.createdAt)
            pin.id = item.id
            pin.placeKind = item.placeKind
            pin.sourceURL = item.sourceURL
            pin.mediaKindRaw = item.mediaKind
            if isMedia {
                pin.hasLocation = item.latitude != nil
            } else if item.latitude == nil {
                pin.note = "Lieu non trouvé dans le post : ouvre le lien pour le retrouver."
            }
            if let data = ShareInbox.image(for: item), let image = UIImage(data: data),
               let photo = PhotoProcessing.process(image) {
                pin.photoData = photo.full
                pin.thumbnailData = photo.thumbnail
            }
            context.insert(pin)
            added.append(item.id)
        }
        // Supprimés de la boîte seulement une fois enregistrés : rien ne se perd si l'app s'arrête avant.
        guard (try? context.save()) != nil else { return [] }
        for item in items { ShareInbox.remove(item) }
        return added
    }

    /// Crée les Pinlists ajoutées depuis la feuille, avec le même identifiant (les pins y renvoient).
    /// Privées, l'oiseau en image par défaut. Retirées de la boîte une fois enregistrées.
    static func importPinlists(into context: ModelContext) {
        let pending = ShareInbox.pendingPinlists()
        guard !pending.isEmpty else { return }
        let known = Set(((try? context.fetch(FetchDescriptor<PinCategory>())) ?? []).map(\.id))
        var created = false
        for pinlist in pending where !known.contains(pinlist.id) {
            let category = PinCategory(name: pinlist.name, colorHex: pinlist.colorHex)
            category.id = pinlist.id
            category.createdAt = pinlist.createdAt
            category.visibility = .private
            context.insert(category)
            created = true
        }
        guard (try? context.save()) != nil else { return }
        if created { BadgeEvent.createdPinlist.record() }
        for pinlist in pending { ShareInbox.remove(pinlist) }
    }

    /// Les Pinlists, pour l'extension : les cinq d'origine dans leur ordre, puis les Pinlists créées.
    static func savePinlists(_ categories: [PinCategory]) {
        let originals = categories.filter { $0.originKey != nil }
            .sorted { (DefaultCategories.order(of: $0.originKey) ?? 0) < (DefaultCategories.order(of: $1.originKey) ?? 0) }
        let created = categories.filter { $0.originKey == nil && $0.canAddPins }.sorted { $0.createdAt > $1.createdAt }
        PinlistSnapshot(
            items: (originals + created).map {
                PinlistSnapshot.Item(id: $0.id, name: $0.name, colorHex: $0.colorHex, originKey: $0.originKey)
            },
            lastUsedID: UUID(uuidString: UserDefaults.standard.string(forKey: "lastCategoryID") ?? "")
        ).save()
    }
}
