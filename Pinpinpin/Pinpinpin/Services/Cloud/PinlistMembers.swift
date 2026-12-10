import SwiftUI

/// Un membre d'une Pinlist à plusieurs, tel que l'app le garde pour l'affichage.
struct PinlistMember: Codable, Hashable, Identifiable {
    /// Identifiant iCloud de la personne (`CKRecord.ID.recordName` de son compte).
    let id: String
    var name: String
    /// A créé la liste.
    var isOwner: Bool
    /// Rang d'arrivée dans la liste (0 : le créateur). Donne la couleur de l'avatar.
    var order: Int

    var initial: String {
        name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "?"
    }

    /// Couleurs des avatars, dans l'ordre d'arrivée : lilas, bleu, orange, citron, vert.
    private static let colors = ["#D9B8F3", "#4558C8", "#EE5E37", "#DFF37D", "#00983A"]

    var colorHex: String { Self.colors[((order % Self.colors.count) + Self.colors.count) % Self.colors.count] }
}

extension PinCategory {
    /// Pinlist à plusieurs, sur iCloud.
    var isCloudShared: Bool { cloudZoneName != nil }

    /// Pinlist à plusieurs créée par quelqu'un d'autre (je l'ai rejointe).
    var isJoinedPinlist: Bool {
        guard let cloudZoneOwner, cloudZoneName != nil else { return false }
        return cloudZoneOwner != CloudSharing.ownerIsMe
    }

    /// Je peux ajouter des pins : ma Pinlist, ou une Pinlist ouverte à tous ses membres.
    var canAddPins: Bool { !isJoinedPinlist || everyoneCanAdd }

    var members: [PinlistMember] {
        get {
            guard let membersData else { return [] }
            return (try? JSONDecoder().decode([PinlistMember].self, from: membersData)) ?? []
        }
        set {
            let sorted = newValue.sorted { $0.order < $1.order }
            let data = try? JSONEncoder().encode(sorted)
            if data != membersData { membersData = data }
        }
    }

    /// Un membre d'après son identifiant iCloud.
    func member(_ id: String?) -> PinlistMember? {
        guard let id else { return nil }
        return members.first { $0.id == id }
    }
}

extension Pin {
    /// Ajouté par quelqu'un d'autre que moi, dans une Pinlist à plusieurs.
    var addedBySomeoneElse: Bool {
        guard let authorID, category?.isCloudShared == true else { return false }
        return authorID != CloudSharing.myUserID
    }

    /// L'auteur du pin parmi les membres de sa Pinlist (prénom à jour), sinon le prénom enregistré.
    var author: PinlistMember? {
        guard addedBySomeoneElse else { return nil }
        if let member = category?.member(authorID) { return member }
        return authorName.map { PinlistMember(id: authorID ?? "", name: $0, isOwner: false, order: 0) }
    }
}

// MARK: - Avatars

/// Avatar d'un membre : moi, le picto sur fond jaune ; les autres, leur initiale sur leur couleur.
struct MemberAvatar: View {
    /// `nil` : moi.
    let member: PinlistMember?
    var size: CGFloat = 30
    /// Contour blanc (sur les cartes et quand les avatars se chevauchent).
    var ring: CGFloat = 2

    var body: some View {
        ZStack {
            if let member {
                Circle().fill(Color(hex: member.colorHex))
                Text(member.initial)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(member.colorHex == "#4558C8" ? Color.white : Color.ink)
            } else {
                Circle().fill(Color.pinYellow)
                PinGlyph(size: size * 0.36)
                    .foregroundStyle(Color.ink)
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(Color.white, lineWidth: ring))
        .accessibilityLabel(member?.name ?? "Toi")
    }
}

/// Les avatars des membres qui se chevauchent, moi en premier.
struct MemberStack: View {
    let members: [PinlistMember]
    var size: CGFloat = 30
    var limit = 4

    var body: some View {
        let others = members.filter { $0.id != CloudSharing.myUserID }
        HStack(spacing: -size * 0.3) {
            MemberAvatar(member: nil, size: size)
            ForEach(others.prefix(limit - 1)) { member in
                MemberAvatar(member: member, size: size)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(members.map { $0.id == CloudSharing.myUserID ? "Toi" : $0.name }.joined(separator: ", "))
    }
}
