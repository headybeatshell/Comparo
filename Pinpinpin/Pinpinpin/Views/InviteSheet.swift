import SwiftUI

/// Feuille « Inviter dans Lisbonne » (maquette 06) : le lien d'invitation, les membres,
/// et « Chacun peut ajouter des pins » (modifiable par le créateur seulement).
struct InviteSheet: View {
    @Bindable var category: PinCategory
    @ObservedObject private var cloud = CloudSharing.shared
    @Environment(\.dismiss) private var dismiss

    @State private var link: URL?
    @State private var error: String?
    @State private var copied = false
    @State private var confirmLeave = false

    private var isOwner: Bool { !category.isJoinedPinlist }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        Text("Inviter dans \(category.name)")
                            .pinFont(.previewTitle)
                            .foregroundStyle(.ink)
                        Text("\(countLabel(memberCount, "membre")) · \(category.everyoneCanAdd ? "chacun ajoute ses pins" : "seul le créateur ajoute des pins")")
                            .pinFont(.boardBody)
                            .foregroundStyle(.muted)
                    }
                    Spacer(minLength: Spacing.m)
                    RoundButton(systemImage: "xmark", style: .card, accessibilityLabel: "Fermer") { dismiss() }
                }

                if CloudSharing.isEnabled {
                    inviteButton
                    if let error {
                        Text(error)
                            .pinFont(.secondary)
                            .foregroundStyle(.pinOrange)
                    }
                    membersCard
                    everyoneCanAddCard
                    if !isOwner { leaveButton }
                } else {
                    Text("Les Pinlists à plusieurs passent par iCloud, qui n'est pas encore activé dans cette version de Pinpin.")
                        .pinFont(.boardBody)
                        .foregroundStyle(.muted)
                        .padding(Spacing.l)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.white, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                }
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.top, Spacing.xl)
            .padding(.bottom, Spacing.l)
        }
        .background(Color.paper.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task { await loadLink() }
        .confirmationDialog("Quitter « \(category.name) » ?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Quitter la liste", role: .destructive) {
                Task {
                    await cloud.leave(category)
                    dismiss()
                }
            }
        } message: {
            Text("Elle reste sur ton iPhone, en Pinlist privée. Les autres membres gardent les pins que tu as ajoutés.")
        }
    }

    private var memberCount: Int { max(category.members.count, 1) }

    // MARK: - Lien

    @ViewBuilder
    private var inviteButton: some View {
        if let link {
            ShareLink(item: link, subject: Text(category.name),
                      message: Text("Rejoins ma Pinlist « \(category.name) » sur Pinpin.")) {
                inviteLabel(copied ? "Lien d'invitation copié" : "Envoyer une invitation",
                            systemImage: copied ? "checkmark" : "square.and.arrow.up")
            }
            .simultaneousGesture(TapGesture().onEnded {
                UIPasteboard.general.url = link
                copied = true
            })
        } else {
            inviteLabel(error == nil ? "Préparation du lien…" : "Réessayer", systemImage: "arrow.clockwise")
                .opacity(error == nil ? 0.5 : 1)
                .onTapGesture { if error != nil { Task { await loadLink() } } }
        }
    }

    private func inviteLabel(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .pinFont(.bodyStrong)
            .foregroundStyle(.ink)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(Color.pinYellow, in: Capsule())
    }

    private func loadLink() async {
        error = nil
        do {
            link = try await cloud.inviteURL(for: category)
        } catch {
            if let known = error as? CloudSharingError {
                self.error = known.errorDescription
            } else if let advice = CloudSharing.advice(for: error) {
                self.error = advice
            } else {
                // Le détail d'iCloud, en dessous : il dit ce qui bloque.
                self.error = "Impossible de préparer le lien. Vérifie ta connexion et ton compte iCloud.\n"
                    + CloudSharing.describe(error)
            }
            print("Pinpin · invitation impossible :", error)
        }
    }

    // MARK: - Membres

    private var membersCard: some View {
        VStack(spacing: 0) {
            let members = category.members.isEmpty
                ? [PinlistMember(id: CloudSharing.myUserID ?? "", name: "Toi", isOwner: true, order: 0)]
                : category.members.sorted { ($0.id == CloudSharing.myUserID ? -1 : $0.order) < ($1.id == CloudSharing.myUserID ? -1 : $1.order) }
            ForEach(Array(members.enumerated()), id: \.element.id) { index, member in
                if index > 0 { Divider().padding(.leading, 64) }
                memberRow(member)
            }
        }
        .padding(.vertical, Spacing.xs)
        .background(.white, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private func memberRow(_ member: PinlistMember) -> some View {
        let isMe = member.id == CloudSharing.myUserID
        let count = (category.pins ?? []).filter { pin in
            isMe ? (pin.authorID == nil || pin.authorID == member.id) : pin.authorID == member.id
        }.count
        let detail = [member.isOwner ? "A créé la liste" : nil,
                      "\(count) pin\(count > 1 ? "s" : "") ajouté\(count > 1 ? "s" : "")"]
            .compactMap { $0 }.joined(separator: " · ")
        return HStack(spacing: Spacing.m) {
            MemberAvatar(member: isMe ? nil : member, size: 36, ring: 0)
            VStack(alignment: .leading, spacing: 2) {
                Text(isMe ? "Toi" : member.name)
                    .pinFont(.bodyStrong)
                    .foregroundStyle(.ink)
                Text(detail)
                    .pinFont(.secondary)
                    .foregroundStyle(.muted)
            }
            Spacer()
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .contextMenu {
            if isOwner, !isMe {
                Button("Retirer de la liste", systemImage: "person.badge.minus", role: .destructive) {
                    Task { await cloud.remove(member, from: category) }
                }
            }
        }
    }

    private var everyoneCanAddCard: some View {
        Toggle(isOn: Binding(
            get: { category.everyoneCanAdd },
            set: { value in Task { await cloud.setEveryoneCanAdd(value, for: category) } }
        )) {
            Text("Chacun peut ajouter des pins")
                .pinFont(.body)
                .foregroundStyle(.ink)
        }
        .tint(.pinGreen)
        .disabled(!isOwner)
        .padding(.horizontal, Spacing.l)
        .frame(minHeight: 60)
        .background(.white, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private var leaveButton: some View {
        Button("Quitter la liste", role: .destructive) { confirmLeave = true }
            .pinFont(.bodyStrong)
            .frame(maxWidth: .infinity, minHeight: Spacing.tapTarget)
    }
}
