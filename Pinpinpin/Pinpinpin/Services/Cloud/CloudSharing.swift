import CloudKit
import SwiftData
import UIKit
import UserNotifications

/// Pinlists à plusieurs, avec le partage iCloud (CloudKit).
///
/// - La base de l'app (SwiftData) reste la référence sur l'iPhone. Chaque Pinlist à plusieurs
///   a sa zone iCloud (« pinlist-<id> ») : un enregistrement « Pinlist » et un « Pin » par pin.
/// - Le créateur partage toute la zone (`CKShare` de zone) ; les invités la reçoivent dans
///   leur base partagée. Deux `CKSyncEngine` (base privée, base partagée) envoient et reçoivent.
/// - Après chaque enregistrement de la base, on compare l'empreinte de chaque pin des Pinlists
///   à plusieurs à la dernière envoyée : ce qui a changé part, ce qui a disparu est supprimé.
@MainActor
final class CloudSharing: ObservableObject {
    static let shared = CloudSharing()

    /// Propriétaire d'une zone quand c'est moi.
    nonisolated static let ownerIsMe = CKCurrentUserDefaultName

    /// Le partage iCloud est compilé dans l'app (compte Apple Developer et capacité iCloud).
    static var isEnabled: Bool {
        #if PINPIN_SHARING_cloudkit
        return true
        #else
        return false
        #endif
    }

    /// Mon identifiant iCloud (pour savoir quels pins sont les miens).
    nonisolated static var myUserID: String? {
        UserDefaults.standard.string(forKey: "cloud.myUserID")
    }

    /// « Inviter » à ouvrir pour cette Pinlist (après sa création « À plusieurs »).
    @Published var invitePinlistID: UUID?
    /// Message à montrer (pas de compte iCloud, partage impossible…).
    @Published var alert: String?

    private var container: CKContainer?
    private var privateEngine: CKSyncEngine?
    private var sharedEngine: CKSyncEngine?
    private var store = CloudStore.load()
    private var scanTask: Task<Void, Never>?
    private var saveObserver: NSObjectProtocol?
    /// Pendant qu'on applique ce qui vient d'iCloud : la base change, mais rien n'est à renvoyer.
    private var applying = false

    private init() {}

    private var context: ModelContext { PinStore.container.mainContext }

    // MARK: - Démarrage

    func start() {
        guard Self.isEnabled, privateEngine == nil else { return }
        let identifier = Bundle.main.object(forInfoDictionaryKey: "PinpinCloudContainer") as? String
        let container = identifier.map(CKContainer.init(identifier:)) ?? CKContainer.default()
        self.container = container

        privateEngine = CKSyncEngine(.init(database: container.privateCloudDatabase,
                                           stateSerialization: store.privateState, delegate: self))
        sharedEngine = CKSyncEngine(.init(database: container.sharedCloudDatabase,
                                          stateSerialization: store.sharedState, delegate: self))

        saveObserver = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil,
                                                              queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleScan() }
        }
        UIApplication.shared.registerForRemoteNotifications()

        Task {
            if let id = try? await container.userRecordID() {
                UserDefaults.standard.set(id.recordName, forKey: "cloud.myUserID")
            }
            scheduleScan()
        }
    }

    /// Une notification d'iCloud est arrivée : on va chercher les changements.
    func fetchNow() async {
        try? await privateEngine?.fetchChanges()
        try? await sharedEngine?.fetchChanges()
    }

    // MARK: - Visibilité, invitation, départ

    /// Appelé après l'enregistrement d'une Pinlist (feuille de création ou de modification).
    func visibilityChanged(_ category: PinCategory, from previous: PinlistVisibility) {
        if category.visibility == .shared, !category.isCloudShared {
            guard Self.isEnabled else {
                alert = "Les Pinlists à plusieurs arrivent bientôt : elles demandent iCloud, pas encore activé dans cette version."
                return
            }
            invitePinlistID = category.id
            Task { _ = try? await inviteURL(for: category) }
        } else if previous == .shared, category.visibility != .shared, category.isCloudShared {
            Task { await stopSharing(category) }
        }
    }

    /// Le lien d'invitation de la Pinlist. La met sur iCloud et la partage si besoin.
    func inviteURL(for category: PinCategory) async throws -> URL {
        guard let container else { throw CloudSharingError.unavailable }
        guard try await container.accountStatus() == .available else { throw CloudSharingError.noAccount }
        let zoneID = zoneID(for: category, creating: true)
        let database = category.isJoinedPinlist ? container.sharedCloudDatabase : container.privateCloudDatabase

        if !category.isJoinedPinlist, store.uploadedZones.contains(zoneID.zoneName) == false {
            // Première fois : la zone, la Pinlist et ses pins partent tout de suite, avant le partage.
            _ = try await container.privateCloudDatabase.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)],
                                                                           deleting: [])
            var records = [pinlistRecord(category, in: zoneID)]
            records += (category.pins ?? []).compactMap { pinRecord($0, in: zoneID) }
            for chunk in stride(from: 0, to: records.count, by: 200).map({ Array(records[$0 ..< min($0 + 200, records.count)]) }) {
                let result = try await container.privateCloudDatabase.modifyRecords(saving: chunk, deleting: [],
                                                                                    savePolicy: .changedKeys)
                for (_, saved) in result.saveResults {
                    if case .success(let record) = saved { remember(record) }
                }
            }
            for pin in category.pins ?? [] {
                store.fingerprints[pinKey(pin.id)] = fingerprint(pin)
                store.pinZones[pin.id.uuidString] = zoneKey(zoneID)
            }
            store.fingerprints[listKey(category.id)] = fingerprint(category)
            store.uploadedZones.insert(zoneID.zoneName)
            store.save()
        }

        let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
        let share: CKShare
        if let existing = try? await database.record(for: shareID) as? CKShare {
            share = existing
        } else {
            guard !category.isJoinedPinlist else { throw CloudSharingError.unavailable }
            let created = CKShare(recordZoneID: zoneID)
            created[CKShare.SystemFieldKey.title] = category.name as CKRecordValue
            created.publicPermission = category.everyoneCanAdd ? .readWrite : .readOnly
            share = try await container.privateCloudDatabase.save(created) as? CKShare ?? created
        }
        updateMembers(of: category, from: share)
        guard let url = share.url else { throw CloudSharingError.unavailable }
        return url
    }

    /// « Chacun peut ajouter des pins » (créateur seulement).
    func setEveryoneCanAdd(_ value: Bool, for category: PinCategory) async {
        guard let container, !category.isJoinedPinlist, let zoneName = category.cloudZoneName else { return }
        category.everyoneCanAdd = value
        try? context.save()
        let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: Self.ownerIsMe)
        let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
        guard let share = try? await container.privateCloudDatabase.record(for: shareID) as? CKShare else { return }
        share.publicPermission = value ? .readWrite : .readOnly
        for participant in share.participants where participant.role != .owner {
            participant.permission = value ? .readWrite : .readOnly
        }
        _ = try? await container.privateCloudDatabase.save(share)
    }

    /// Retire un membre (créateur seulement). Ses pins restent dans la liste.
    func remove(_ member: PinlistMember, from category: PinCategory) async {
        guard let container, !category.isJoinedPinlist, let zoneName = category.cloudZoneName else { return }
        let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: Self.ownerIsMe)
        let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
        guard let share = try? await container.privateCloudDatabase.record(for: shareID) as? CKShare,
              let participant = share.participants.first(where: { $0.userIdentity.userRecordID?.recordName == member.id })
        else { return }
        share.removeParticipant(participant)
        if let saved = try? await container.privateCloudDatabase.save(share) as? CKShare {
            updateMembers(of: category, from: saved)
        }
    }

    /// Quitter une Pinlist rejointe : elle reste sur l'iPhone, en Pinlist privée.
    func leave(_ category: PinCategory) async {
        guard let container, category.isJoinedPinlist, let zoneName = category.cloudZoneName,
              let owner = category.cloudZoneOwner else { return }
        let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: owner)
        let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
        _ = try? await container.sharedCloudDatabase.deleteRecord(withID: shareID)
        keepAsPrivate(category)
    }

    /// La Pinlist n'est plus à plusieurs (créateur) : sa zone iCloud est supprimée.
    /// Les invités en gardent une copie privée.
    private func stopSharing(_ category: PinCategory) async {
        if category.isJoinedPinlist {
            await leave(category)
            return
        }
        guard let zoneName = category.cloudZoneName else { return }
        privateEngine?.state.add(pendingDatabaseChanges: [.deleteZone(CKRecordZone.ID(zoneName: zoneName,
                                                                                    ownerName: Self.ownerIsMe))])
        keepAsPrivate(category)
    }

    /// Une Pinlist supprimée de l'app : on quitte, ou on supprime sa zone si on l'a créée.
    func deleted(zoneName: String?, owner: String?) {
        guard let zoneName, let owner else { return }
        let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: owner)
        if owner == Self.ownerIsMe {
            privateEngine?.state.add(pendingDatabaseChanges: [.deleteZone(zoneID)])
        } else if let container {
            let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
            Task { _ = try? await container.sharedCloudDatabase.deleteRecord(withID: shareID) }
        }
        forgetZone(zoneID)
    }

    private func keepAsPrivate(_ category: PinCategory) {
        if let zoneName = category.cloudZoneName, let owner = category.cloudZoneOwner {
            forgetZone(CKRecordZone.ID(zoneName: zoneName, ownerName: owner))
        }
        applying = true
        category.cloudZoneName = nil
        category.cloudZoneOwner = nil
        category.membersData = nil
        if category.visibility == .shared { category.visibility = .private }
        try? context.save()
        applying = false
    }

    private func forgetZone(_ zoneID: CKRecordZone.ID) {
        let key = zoneKey(zoneID)
        for (pin, zone) in store.pinZones where zone == key {
            store.pinZones[pin] = nil
            store.fingerprints[pinKey(pin)] = nil
        }
        store.uploadedZones.remove(zoneID.zoneName)
        store.systemFields = store.systemFields.filter { !$0.key.hasPrefix(key + "|") }
        store.save()
    }

    /// Accepter une invitation (lien iCloud touché).
    func accept(_ metadata: CKShare.Metadata) async {
        guard let container else { return }
        do {
            _ = try await container.accept(metadata)
            store.quietZones.insert(metadata.share.recordID.zoneID.zoneName)
            store.save()
            try? await sharedEngine?.fetchChanges()
            if let category = category(for: metadata.share.recordID.zoneID) {
                updateMembers(of: category, from: metadata.share)
                try? context.save()
            }
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            alert = "Impossible de rejoindre cette Pinlist. Vérifie que tu es connecté à iCloud, puis touche à nouveau le lien."
        }
    }

    // MARK: - Envoi des changements de l'iPhone

    private func scheduleScan() {
        guard !applying else { return }
        scanTask?.cancel()
        scanTask = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            scan()
        }
    }

    /// Compare les Pinlists à plusieurs à ce qui a été envoyé, et prépare l'envoi des différences.
    private func scan() {
        guard let privateEngine, let sharedEngine else { return }
        let categories = (try? context.fetch(FetchDescriptor<PinCategory>())) ?? []
        var seen = Set<String>()
        var privateChanges: [CKSyncEngine.PendingRecordZoneChange] = []
        var sharedChanges: [CKSyncEngine.PendingRecordZoneChange] = []
        func queue(_ change: CKSyncEngine.PendingRecordZoneChange, zone: CKRecordZone.ID) {
            if zone.ownerName == Self.ownerIsMe { privateChanges.append(change) } else { sharedChanges.append(change) }
        }

        for category in categories where category.isCloudShared {
            guard let zoneName = category.cloudZoneName, let owner = category.cloudZoneOwner else { continue }
            let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: owner)
            // La zone du créateur n'existe sur iCloud qu'après la première invitation.
            if owner == Self.ownerIsMe, !store.uploadedZones.contains(zoneName) { continue }

            if !category.isJoinedPinlist, store.fingerprints[listKey(category.id)] != fingerprint(category) {
                queue(.saveRecord(CKRecord.ID(recordName: category.id.uuidString, zoneID: zoneID)), zone: zoneID)
            }
            for pin in category.pins ?? [] {
                let id = pin.id.uuidString
                seen.insert(id)
                if let old = store.pinZones[id], old != zoneKey(zoneID), let oldZone = zone(fromKey: old) {
                    queue(.deleteRecord(CKRecord.ID(recordName: id, zoneID: oldZone)), zone: oldZone)
                    store.fingerprints[pinKey(pin.id)] = nil
                }
                guard category.canAddPins || pin.authorID != nil else { continue }
                if store.fingerprints[pinKey(pin.id)] != fingerprint(pin) {
                    store.pinZones[id] = zoneKey(zoneID)
                    queue(.saveRecord(CKRecord.ID(recordName: id, zoneID: zoneID)), zone: zoneID)
                }
            }
        }
        // Pins supprimés, ou sortis d'une Pinlist à plusieurs.
        for (id, key) in store.pinZones where !seen.contains(id) {
            if let zone = zone(fromKey: key) {
                queue(.deleteRecord(CKRecord.ID(recordName: id, zoneID: zone)), zone: zone)
            }
            store.pinZones[id] = nil
            store.fingerprints["pin:\(id)"] = nil
        }
        store.save()
        if !privateChanges.isEmpty { privateEngine.state.add(pendingRecordZoneChanges: privateChanges) }
        if !sharedChanges.isEmpty { sharedEngine.state.add(pendingRecordZoneChanges: sharedChanges) }
    }

    // MARK: - Enregistrements iCloud

    private func pinlistRecord(_ category: PinCategory, in zoneID: CKRecordZone.ID) -> CKRecord {
        let record = cachedRecord(type: "Pinlist", id: CKRecord.ID(recordName: category.id.uuidString, zoneID: zoneID))
        record["name"] = category.name as CKRecordValue
        record["colorHex"] = category.colorHex as CKRecordValue
        record["symbol"] = category.symbol as CKRecordValue
        record["defaultImage"] = category.defaultImageRaw as CKRecordValue?
        record["everyoneCanAdd"] = (category.everyoneCanAdd ? 1 : 0) as CKRecordValue
        // Jamais une liste vide : iCloud ne sait pas en déduire le type du champ.
        let order = category.members.sorted { $0.order < $1.order }.map(\.id)
        record["memberOrder"] = order.isEmpty ? nil : order as NSArray
        return record
    }

    private func pinRecord(_ pin: Pin, in zoneID: CKRecordZone.ID) -> CKRecord? {
        let record = cachedRecord(type: "Pin", id: CKRecord.ID(recordName: pin.id.uuidString, zoneID: zoneID))
        record["title"] = pin.title as CKRecordValue
        record["note"] = pin.note as CKRecordValue
        record["latitude"] = pin.latitude as CKRecordValue
        record["longitude"] = pin.longitude as CKRecordValue
        record["address"] = pin.address as CKRecordValue?
        record["placeKind"] = pin.placeKind as CKRecordValue?
        record["imageChoice"] = pin.imageChoiceRaw as CKRecordValue?
        record["sourceURL"] = pin.sourceURL as CKRecordValue?
        record["mediaKind"] = pin.mediaKindRaw as CKRecordValue?
        record["hasLocation"] = (pin.hasLocation ? 1 : 0) as CKRecordValue
        record["tags"] = pin.tags.isEmpty ? nil : pin.tags as NSArray
        record["createdAt"] = pin.createdAt as CKRecordValue
        let authorID = pin.authorID ?? Self.myUserID
        record["authorID"] = authorID as CKRecordValue?
        record["authorName"] = (pin.authorName ?? pin.category?.member(authorID)?.name) as CKRecordValue?
        if let photo = pin.photoData {
            // Photo réduite à 1 000 px, comme dans les partages.
            let data = UIImage(data: photo).flatMap { $0.resized(maxSide: 1000).jpegData(compressionQuality: 0.75) } ?? photo
            let url = FileManager.default.temporaryDirectory.appending(path: "\(pin.id.uuidString).jpg")
            if (try? data.write(to: url, options: .atomic)) != nil { record["photo"] = CKAsset(fileURL: url) }
        } else {
            record["photo"] = nil
        }
        return record
    }

    private func cachedRecord(type: String, id: CKRecord.ID) -> CKRecord {
        if let data = store.systemFields[recordKey(id)],
           let coder = try? NSKeyedUnarchiver(forReadingFrom: data) {
            coder.requiresSecureCoding = true
            if let record = CKRecord(coder: coder), record.recordType == type { return record }
        }
        return CKRecord(recordType: type, recordID: id)
    }

    private func remember(_ record: CKRecord) {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        store.systemFields[recordKey(record.recordID)] = coder.encodedData
    }

    // MARK: - Réception

    private func apply(_ records: [CKRecord], deletions: [(CKRecord.ID, CKRecord.RecordType)]) {
        applying = true
        defer { applying = false }
        var newPins: [UUID: [Pin]] = [:]

        // Les Pinlists d'abord (une nouvelle zone peut arriver avec ses pins).
        for record in records where record.recordType == "Pinlist" {
            remember(record)
            let category = category(for: record.recordID.zoneID) ?? insertCategory(for: record.recordID.zoneID,
                                                                                  id: UUID(uuidString: record.recordID.recordName))
            category.name = record["name"] as? String ?? category.name
            category.colorHex = record["colorHex"] as? String ?? category.colorHex
            category.symbol = record["symbol"] as? String ?? category.symbol
            category.defaultImageRaw = record["defaultImage"] as? String
            category.everyoneCanAdd = (record["everyoneCanAdd"] as? Int ?? 1) == 1
            if let order = record["memberOrder"] as? [String] {
                var members = category.members
                for index in members.indices {
                    if let rank = order.firstIndex(of: members[index].id) { members[index].order = rank }
                }
                category.members = members
            }
            store.fingerprints[listKey(category.id)] = fingerprint(category)
        }
        for record in records {
            if let share = record as? CKShare, let category = category(for: record.recordID.zoneID) {
                updateMembers(of: category, from: share)
            }
        }
        for record in records where record.recordType == "Pin" {
            remember(record)
            guard let id = UUID(uuidString: record.recordID.recordName) else { continue }
            let category = category(for: record.recordID.zoneID) ?? insertCategory(for: record.recordID.zoneID, id: nil)
            let existing = try? context.fetch(FetchDescriptor<Pin>(predicate: #Predicate { $0.id == id })).first
            let pin = existing ?? {
                let pin = Pin(coordinate: .init(latitude: 0, longitude: 0), category: category)
                pin.id = id
                context.insert(pin)
                return pin
            }()
            pin.category = category
            pin.title = record["title"] as? String ?? ""
            pin.note = record["note"] as? String ?? ""
            pin.latitude = record["latitude"] as? Double ?? 0
            pin.longitude = record["longitude"] as? Double ?? 0
            pin.address = record["address"] as? String
            pin.placeKind = record["placeKind"] as? String
            pin.imageChoiceRaw = record["imageChoice"] as? String
            pin.sourceURL = record["sourceURL"] as? String
            pin.mediaKindRaw = record["mediaKind"] as? String
            pin.hasLocation = (record["hasLocation"] as? Int).map { $0 != 0 } ?? true
            pin.tags = record["tags"] as? [String] ?? []
            pin.createdAt = record["createdAt"] as? Date ?? pin.createdAt
            let author = record["authorID"] as? String
            pin.authorID = author == Self.myUserID ? nil : author
            pin.authorName = record["authorName"] as? String
            if let asset = record["photo"] as? CKAsset, let url = asset.fileURL,
               let data = try? Data(contentsOf: url), let image = UIImage(data: data) {
                pin.photoData = data
                pin.thumbnailData = image.resized(maxSide: 240).jpegData(compressionQuality: 0.7)
            } else if record["photo"] == nil {
                pin.photoData = nil
                pin.thumbnailData = nil
            }
            store.fingerprints[pinKey(id)] = fingerprint(pin)
            store.pinZones[id.uuidString] = zoneKey(record.recordID.zoneID)
            if existing == nil, pin.authorID != nil, !store.quietZones.contains(record.recordID.zoneID.zoneName) {
                newPins[category.id, default: []].append(pin)
            }
        }
        for (recordID, type) in deletions where type == "Pin" {
            guard let id = UUID(uuidString: recordID.recordName),
                  let pin = try? context.fetch(FetchDescriptor<Pin>(predicate: #Predicate { $0.id == id })).first,
                  pin.category?.cloudZoneName == recordID.zoneID.zoneName else { continue }
            context.delete(pin)
            store.pinZones[recordID.recordName] = nil
            store.fingerprints[pinKey(id)] = nil
        }
        try? context.save()
        store.save()
        notify(newPins)
    }

    private func category(for zoneID: CKRecordZone.ID) -> PinCategory? {
        let name = zoneID.zoneName
        let categories = (try? context.fetch(FetchDescriptor<PinCategory>(predicate: #Predicate { $0.cloudZoneName == name }))) ?? []
        let owner = zoneID.ownerName
        return categories.first { $0.cloudZoneOwner == owner } ?? categories.first
    }

    /// Une Pinlist rejointe : elle apparaît sur le board, sans notification pour ses premiers pins.
    private func insertCategory(for zoneID: CKRecordZone.ID, id: UUID?) -> PinCategory {
        let category = PinCategory(name: "Pinlist partagée")
        if let id { category.id = id }
        category.cloudZoneName = zoneID.zoneName
        category.cloudZoneOwner = zoneID.ownerName
        category.visibility = .shared
        context.insert(category)
        store.quietZones.insert(zoneID.zoneName)
        return category
    }

    /// Une zone a disparu (le créateur l'a supprimée, ou on a été retiré) : on garde une copie privée.
    private func zoneDeleted(_ zoneID: CKRecordZone.ID) {
        guard let category = category(for: zoneID) else {
            forgetZone(zoneID)
            return
        }
        keepAsPrivate(category)
    }

    /// Un pin refusé par iCloud dans une Pinlist rejointe : seul le créateur peut y ajouter des pins.
    /// Mon pin repasse dans « À trier » (rien n'est perdu), et on le dit.
    private func refused(pinID: String) {
        guard let id = UUID(uuidString: pinID),
              let pin = try? context.fetch(FetchDescriptor<Pin>(predicate: #Predicate { $0.id == id })).first,
              pin.authorID == nil, let category = pin.category, category.isJoinedPinlist else { return }
        applying = true
        category.everyoneCanAdd = false
        pin.category = nil
        try? context.save()
        applying = false
        alert = "Dans « \(category.name) », seul le créateur peut maintenant ajouter des pins. "
            + "« \(pin.displayTitle) » t'attend dans À trier."
    }

    /// Membres d'une Pinlist d'après son partage, dans l'ordre d'arrivée.
    private func updateMembers(of category: PinCategory, from share: CKShare) {
        let previous = category.members
        var order = previous.sorted { $0.order < $1.order }.map(\.id)
        var members: [PinlistMember] = []
        let accepted = share.participants.filter { $0.role == .owner || $0.acceptanceStatus == .accepted }
        for participant in accepted {
            let isMe = participant == share.currentUserParticipant
            guard let id = isMe ? Self.myUserID : participant.userIdentity.userRecordID?.recordName else { continue }
            if !order.contains(id) {
                if participant.role == .owner { order.insert(id, at: 0) } else { order.append(id) }
            }
            let components = participant.userIdentity.nameComponents
            let name = components.map { PersonNameComponentsFormatter.localizedString(from: $0, style: .short) }
                ?? previous.first { $0.id == id }?.name ?? "?"
            members.append(PinlistMember(id: id, name: name, isOwner: participant.role == .owner, order: 0))
        }
        for index in members.indices { members[index].order = order.firstIndex(of: members[index].id) ?? index }
        applying = true
        category.members = members
        // Invité : le partage dit si l'on peut encore ajouter des pins (le créateur a pu l'interdire).
        if category.isJoinedPinlist, let me = share.currentUserParticipant {
            category.everyoneCanAdd = me.permission == .readWrite
        }
        try? context.save()
        applying = false
    }

    // MARK: - Notifications « nouveau pin »

    /// Un membre a ajouté des pins : une notification par Pinlist, regroupée.
    private func notify(_ newPins: [UUID: [Pin]]) {
        for (_, pins) in newPins {
            guard let first = pins.first, let category = first.category else { continue }
            let authors = Set(pins.compactMap { $0.author?.name })
            let who = authors.count == 1 ? authors.first! : "Des membres"
            let content = UNMutableNotificationContent()
            content.title = category.name
            content.body = pins.count == 1
                ? "\(who) a ajouté \(first.displayTitle)."
                : "\(who) \(authors.count == 1 ? "a" : "ont") ajouté \(pins.count) pins."
            content.sound = .default
            content.threadIdentifier = category.id.uuidString
            content.userInfo = [ReminderNotifications.pinIDKey: first.id.uuidString]
            let request = UNNotificationRequest(identifier: "pinlist-\(category.id.uuidString)-\(UUID().uuidString)",
                                                content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request)
        }
    }

    // MARK: - Empreintes et clés

    private func fingerprint(_ pin: Pin) -> Int {
        Self.stableHash([pin.title, pin.note, "\(pin.latitude)", "\(pin.longitude)", pin.address ?? "",
                         pin.placeKind ?? "", pin.imageChoiceRaw ?? "", pin.sourceURL ?? "",
                         pin.mediaKindRaw ?? "", pin.hasLocation ? "" : "sans-lieu",
                         pin.tags.joined(separator: ","), "\(pin.photoData?.count ?? 0)",
                         pin.category?.id.uuidString ?? ""])
    }

    private func fingerprint(_ category: PinCategory) -> Int {
        Self.stableHash([category.name, category.colorHex, category.symbol, category.defaultImageRaw ?? "",
                         "\(category.everyoneCanAdd)", category.members.map(\.id).joined(separator: ",")])
    }

    /// Empreinte qui ne change pas d'un lancement à l'autre (`Hasher` change de graine à chaque fois) : FNV-1a.
    private static func stableHash(_ parts: [String]) -> Int {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in parts.joined(separator: "\u{1F}").utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return Int(truncatingIfNeeded: hash)
    }

    private func zoneID(for category: PinCategory, creating: Bool) -> CKRecordZone.ID {
        if let name = category.cloudZoneName, let owner = category.cloudZoneOwner {
            return CKRecordZone.ID(zoneName: name, ownerName: owner)
        }
        let zoneID = CKRecordZone.ID(zoneName: "pinlist-\(category.id.uuidString)", ownerName: Self.ownerIsMe)
        if creating {
            applying = true
            category.cloudZoneName = zoneID.zoneName
            category.cloudZoneOwner = zoneID.ownerName
            category.visibility = .shared
            if let me = Self.myUserID, category.members.isEmpty {
                category.members = [PinlistMember(id: me, name: "Toi", isOwner: true, order: 0)]
            }
            try? context.save()
            applying = false
        }
        return zoneID
    }

    private func zoneKey(_ zoneID: CKRecordZone.ID) -> String { "\(zoneID.ownerName)/\(zoneID.zoneName)" }

    private func zone(fromKey key: String) -> CKRecordZone.ID? {
        let parts = key.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        return CKRecordZone.ID(zoneName: parts[1], ownerName: parts[0])
    }

    private func recordKey(_ id: CKRecord.ID) -> String { "\(zoneKey(id.zoneID))|\(id.recordName)" }
    private func pinKey(_ id: UUID) -> String { "pin:\(id.uuidString)" }
    private func pinKey(_ id: String) -> String { "pin:\(id)" }
    private func listKey(_ id: UUID) -> String { "list:\(id.uuidString)" }
}

extension CloudSharing {
    /// Les erreurs d'iCloud que la personne peut régler elle-même, en clair. `nil` pour les autres.
    nonisolated static func advice(for error: Error) -> String? {
        guard var error = error as? CKError else { return nil }
        if error.code == .partialFailure, let first = error.partialErrorsByItemID?.values.first as? CKError {
            error = first
        }
        switch error.code {
        case .quotaExceeded:
            return "Ton stockage iCloud est plein : la Pinlist ne peut pas y être enregistrée. "
                + "Libère de la place ou augmente ton stockage (Réglages › ton nom › iCloud), puis réessaie."
        case .notAuthenticated:
            return CloudSharingError.noAccount.errorDescription
        case .networkUnavailable, .networkFailure:
            return "Pas de connexion à Internet. Vérifie ta connexion, puis réessaie."
        default:
            return nil
        }
    }

    /// L'erreur d'iCloud en clair, pour comprendre un échec (« serverRejectedRequest (15) : … »).
    nonisolated static func describe(_ error: Error) -> String {
        guard let error = error as? CKError else { return error.localizedDescription }
        // Échec partiel : la première erreur d'un enregistrement dit ce qui ne va pas.
        if error.code == .partialFailure,
           let first = error.partialErrorsByItemID?.values.first {
            return describe(first)
        }
        return "\(String(describing: error.code)) (\(error.code.rawValue)) : \(error.localizedDescription)"
    }
}

enum CloudSharingError: LocalizedError {
    case unavailable, noAccount

    var errorDescription: String? {
        switch self {
        case .unavailable: "Le partage iCloud n'est pas disponible pour le moment."
        case .noAccount: "Connecte-toi à iCloud (Réglages › ton nom) pour partager une Pinlist."
        }
    }
}

// MARK: - CKSyncEngine

extension CloudSharing: CKSyncEngineDelegate {
    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        let isPrivate = syncEngine === privateEngine
        switch event {
        case .stateUpdate(let update):
            if isPrivate { store.privateState = update.stateSerialization } else { store.sharedState = update.stateSerialization }
            store.save()

        case .accountChange(let change):
            if case .signIn = change.changeType {
                if let id = try? await container?.userRecordID() {
                    UserDefaults.standard.set(id.recordName, forKey: "cloud.myUserID")
                }
            }

        case .fetchedDatabaseChanges(let changes):
            for deletion in changes.deletions { zoneDeleted(deletion.zoneID) }

        case .fetchedRecordZoneChanges(let changes):
            apply(changes.modifications.map(\.record),
                  deletions: changes.deletions.map { ($0.recordID, $0.recordType) })

        case .didFetchChanges:
            // Les prochaines arrivées dans les zones rejointes méritent une notification.
            if !store.quietZones.isEmpty {
                store.quietZones.removeAll()
                store.save()
            }

        case .sentRecordZoneChanges(let sent):
            for record in sent.savedRecords { remember(record) }
            var retry: [CKSyncEngine.PendingRecordZoneChange] = []
            for failure in sent.failedRecordSaves {
                let id = failure.record.recordID
                switch failure.error.code {
                case .serverRecordChanged:
                    // Quelqu'un a modifié le même enregistrement : on part de sa version et on renvoie la nôtre.
                    if let server = failure.error.serverRecord { remember(server) }
                    retry.append(.saveRecord(id))
                case .zoneNotFound, .userDeletedZone:
                    if id.zoneID.ownerName == Self.ownerIsMe { zoneDeleted(id.zoneID) }
                case .unknownItem:
                    store.systemFields[recordKey(id)] = nil
                    retry.append(.saveRecord(id))
                case .permissionFailure:
                    // Invité sans droit d'ajout (le créateur vient de l'interdire) : iCloud a refusé le pin.
                    store.pinZones[id.recordName] = nil
                    store.fingerprints[pinKey(id.recordName)] = nil
                    refused(pinID: id.recordName)
                default:
                    break
                }
            }
            store.save()
            if !retry.isEmpty { syncEngine.state.add(pendingRecordZoneChanges: retry) }

        default:
            break
        }
    }

    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext,
                                   syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        guard !pending.isEmpty else { return nil }
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: pending) { recordID in
            await self.recordToSend(recordID)
        }
    }

    /// L'enregistrement à envoyer, d'après la base de l'app. `nil` : il n'existe plus, on n'envoie rien.
    private func recordToSend(_ recordID: CKRecord.ID) -> CKRecord? {
        guard let id = UUID(uuidString: recordID.recordName) else { return nil }
        if let category = try? self.context.fetch(FetchDescriptor<PinCategory>(predicate: #Predicate { $0.id == id })).first {
            store.fingerprints[listKey(id)] = fingerprint(category)
            return pinlistRecord(category, in: recordID.zoneID)
        }
        guard let pin = try? self.context.fetch(FetchDescriptor<Pin>(predicate: #Predicate { $0.id == id })).first else {
            return nil
        }
        store.fingerprints[pinKey(id)] = fingerprint(pin)
        return pinRecord(pin, in: recordID.zoneID)
    }
}

// MARK: - Ce que l'app garde de la synchronisation

/// État des moteurs, enregistrements connus d'iCloud et empreintes des derniers envois.
private struct CloudStore: Codable {
    var privateState: CKSyncEngine.State.Serialization?
    var sharedState: CKSyncEngine.State.Serialization?
    /// Champs système (étiquette de version) de chaque enregistrement, par « propriétaire/zone|nom ».
    var systemFields: [String: Data] = [:]
    /// Empreinte de ce qui a été envoyé ou reçu en dernier (« pin:<id> », « list:<id> »).
    var fingerprints: [String: Int] = [:]
    /// Zone de chaque pin envoyé (pour le supprimer s'il disparaît ou change de Pinlist).
    var pinZones: [String: String] = [:]
    /// Zones créées sur iCloud (Pinlists que j'ai partagées).
    var uploadedZones: Set<String> = []
    /// Zones rejointes à l'instant : leurs premiers pins n'envoient pas de notification.
    var quietZones: Set<String> = []

    private static var url: URL {
        URL.applicationSupportDirectory.appending(path: "CloudSharing.json")
    }

    static func load() -> CloudStore {
        guard let data = try? Data(contentsOf: url),
              let store = try? JSONDecoder().decode(CloudStore.self, from: data) else { return CloudStore() }
        return store
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: Self.url, options: .atomic)
    }
}
