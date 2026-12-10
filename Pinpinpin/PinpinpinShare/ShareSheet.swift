import SwiftUI

/// Feuille « Ajouter à Pinpin » (maquettes 03 et 04 ; 27 et 28 pour une vidéo ou un titre,
/// 29 pour une nouvelle Pinlist).
struct ShareSheet: View {
    @ObservedObject var model: ShareModel
    /// Graine du plan stylisé : un tracé par partage.
    @State private var seed = UUID().stableSeed
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            header
            if model.step == .saved {
                saved
            } else {
                choose
            }
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.top, Spacing.xl)
        .padding(.bottom, Spacing.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.paper.ignoresSafeArea())
        .animation(.easeInOut(duration: 0.25), value: model.step)
        .tint(.ink)
    }

    private var header: some View {
        HStack {
            Text(model.step == .saved ? "Épinglé" : "Ajouter à Pinpin")
                .pinFont(.cardTitle)
                .foregroundStyle(.ink)
            Spacer()
            RoundButton(systemImage: "xmark", style: .card, accessibilityLabel: "Fermer", action: model.close)
        }
    }

    // MARK: - Choisir (maquette 03)

    private var choose: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            source
            Group {
                if model.creatingPinlist {
                    newPinlistForm
                } else if let media = model.media {
                    mediaCard(media)
                } else {
                    placeCard
                }
            }
            .padding(10)
            .background(Color.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            if model.place != nil || model.media != nil { pinlistPicker }
            Spacer(minLength: 0)
            Button(action: model.pin) {
                HStack(spacing: Spacing.m) {
                    PinGlyph(size: 18)
                    Text(model.place == nil && model.media == nil ? "Mettre dans À trier" : "Épingler")
                        .pinFont(.bodyStrong)
                }
                .foregroundStyle(.ink)
                .frame(maxWidth: .infinity, minHeight: 60)
                .background(Color.pinYellow, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(model.step == .searching || model.creatingPinlist)
            .opacity(model.step == .searching || model.creatingPinlist ? 0.5 : 1)
        }
    }

    /// Le post partagé : sa photo et ce qu'on en garde.
    private var source: some View {
        HStack(spacing: Spacing.m) {
            Group {
                if let image = model.image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if let media = model.media {
                    Image(media.kind.illustration).resizable().scaledToFill()
                } else {
                    StylizedPlan(colorHex: model.colorHex, seed: seed, fadesBottom: false)
                }
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(model.media?.sourceLine ?? model.sourceApp.map { "Un post \($0)" } ?? "Un post partagé")
                    .pinFont(.bodyStrong)
                    .foregroundStyle(.ink)
                Text(model.media != nil ? "Le lien et l'image restent sur le pin"
                     : model.image == nil ? "Le lien reste sur le pin" : "Le lien et la photo restent sur le pin")
                    .pinFont(.secondary)
                    .foregroundStyle(.muted)
            }
        }
    }

    /// Le lieu trouvé, sur un plan teinté de la couleur de la Pinlist.
    private var placeCard: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            StylizedPlan(colorHex: model.colorHex, seed: seed, focus: .center, fadesBottom: false)
                .frame(height: 104)
                .overlay {
                    Circle()
                        .fill(Color.ink)
                        .frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                        .opacity(model.place == nil ? 0 : 1)
                }
                .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
                .animation(.easeInOut(duration: 0.25), value: model.colorHex)

            switch model.step {
            case .searching:
                HStack(spacing: Spacing.s) {
                    ProgressView()
                    Text("Je cherche le lieu dans le post…")
                        .pinFont(.boardBody)
                        .foregroundStyle(.muted)
                }
                .frame(minHeight: 64)
                .padding(.horizontal, Spacing.s)
            default:
                if let place = model.place {
                    found(place)
                } else {
                    notFound
                }
            }
        }
    }

    /// Vidéo ou titre : l'illustration play ou CD à la place du plan, l'origine et le titre.
    private func mediaCard(_ media: MediaLink) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: 104)
                .overlay {
                    Image(media.kind.banner)
                        .resizable()
                        .scaledToFill()
                        .accessibilityHidden(true)
                }
                .background(Color(hex: media.kind.colorHex))
                .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text("\(media.kind.label) · pas de lieu")
                    .pinFont(.secondary)
                    .fontWeight(.semibold)
                    .foregroundStyle(.muted)
                Text(media.origin)
                    .pinFont(.sheetTitle)
                    .fontWeight(.medium)
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                if model.step == .searching {
                    HStack(spacing: Spacing.s) {
                        ProgressView()
                        Text("Je lis le titre…")
                            .pinFont(.secondary)
                            .foregroundStyle(.muted)
                    }
                } else {
                    Text(model.title)
                        .pinFont(.secondary)
                        .foregroundStyle(.muted)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .padding(.horizontal, Spacing.s)
            .padding(.bottom, Spacing.xs)
        }
    }

    /// « Nouvelle Pinlist » : nom, couleur, puis « Créer et choisir ».
    private var newPinlistForm: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("Nouvelle Pinlist")
                .pinFont(.bodyStrong)
                .foregroundStyle(.ink)
                .padding(.horizontal, Spacing.s)
                .padding(.top, Spacing.xs)

            TextField("Nom de la Pinlist", text: $model.newPinlistName)
                .pinFont(.body)
                .foregroundStyle(.ink)
                .submitLabel(.done)
                .onSubmit { if model.canCreatePinlist { model.createPinlist() } }
                .padding(.horizontal, 18)
                .frame(minHeight: 48)
                .background(Color.paper, in: Capsule())
                .focused($nameFocused)

            HStack {
                ForEach(Self.colors, id: \.self) { hex in
                    Button {
                        model.newPinlistColor = hex
                    } label: {
                        Circle()
                            .fill(Color(hex: hex))
                            .frame(width: 40, height: 40)
                            .padding(4)
                            .overlay {
                                if hex == model.newPinlistColor {
                                    Circle().strokeBorder(Color.ink, lineWidth: 3)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Self.colorName(hex))
                    .accessibilityAddTraits(hex == model.newPinlistColor ? .isSelected : [])
                    if hex != Self.colors.last { Spacer(minLength: 0) }
                }
            }

            HStack(spacing: Spacing.s) {
                Button("Annuler") { model.creatingPinlist = false }
                    .buttonStyle(FormButtonStyle(background: .paper, foreground: .ink))
                Button("Créer et choisir", action: model.createPinlist)
                    .buttonStyle(FormButtonStyle(background: .ink, foreground: .card, wide: true))
                    .disabled(!model.canCreatePinlist)
                    .opacity(model.canCreatePinlist ? 1 : 0.4)
            }
        }
        .onAppear { nameFocused = true }
    }

    /// Les six couleurs de la palette des Pinlists.
    private static let colors = ["#EE5E37", "#D9B8F3", "#DFF37D", "#4558C8", "#FFDE00", "#00983A"]

    private static func colorName(_ hex: String) -> String {
        ["#EE5E37": "Orange", "#D9B8F3": "Lilas", "#DFF37D": "Citron", "#4558C8": "Bleu",
         "#FFDE00": "Jaune", "#00983A": "Vert"][hex] ?? hex
    }

    private func found(_ place: PlaceFinder.Place) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Lieu trouvé dans le post")
                .pinFont(.secondary)
                .fontWeight(.semibold)
                .foregroundStyle(.pinGreen)
            Text(place.name)
                .pinFont(.cardTitle)
                .foregroundStyle(.ink)
                .lineLimit(2)
            HStack(alignment: .bottom) {
                Text([place.address, model.distanceText].compactMap { $0 }.joined(separator: " · "))
                    .pinFont(.secondary)
                    .foregroundStyle(.muted)
                    .lineLimit(2)
                Spacer(minLength: Spacing.s)
                if !model.alternatives.isEmpty {
                    Menu {
                        ForEach(model.alternatives, id: \.index) { alternative in
                            Button {
                                model.choosePlace(alternative.index)
                            } label: {
                                Text(alternative.place.name)
                                if let address = alternative.place.address { Text(address) }
                            }
                        }
                    } label: {
                        Text("Pas le bon ?")
                            .pinFont(.secondary)
                            .fontWeight(.semibold)
                            .foregroundStyle(.ink)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .background(Color.paper, in: Capsule())
                    }
                }
            }
        }
        .padding(.horizontal, Spacing.s)
        .padding(.bottom, Spacing.xs)
    }

    private var notFound: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Lieu introuvable dans le post")
                .pinFont(.secondary)
                .fontWeight(.semibold)
                .foregroundStyle(.pinOrange)
            Text(model.title)
                .pinFont(.cardTitle)
                .foregroundStyle(.ink)
                .lineLimit(2)
            Text("Il ira dans À trier avec son lien : tu le placeras plus tard.")
                .pinFont(.secondary)
                .foregroundStyle(.muted)
        }
        .padding(.horizontal, Spacing.s)
        .padding(.bottom, Spacing.xs)
    }

    /// Les Pinlists, en ronds de couleur.
    private var pinlistPicker: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            (Text("Pinlist").fontWeight(.semibold).foregroundColor(.ink)
                + Text(pinlistHint).foregroundColor(.muted))
                .pinFont(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: Spacing.l) {
                    // En tête, visible sans faire défiler.
                    Button(action: model.startPinlist) {
                        VStack(spacing: 6) {
                            Circle()
                                .strokeBorder(Color(hex: "#8E919B"), style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
                                .frame(width: 50, height: 50)
                                .overlay {
                                    Image(systemName: "plus")
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundStyle(.ink)
                                }
                                .padding(3)
                            Text("Nouvelle")
                                .pinFont(.secondary)
                                .foregroundStyle(.ink)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Nouvelle Pinlist")
                    .disabled(model.creatingPinlist)

                    ForEach(model.pinlists) { item in
                        Button {
                            model.select(item.id)
                        } label: {
                            VStack(spacing: 6) {
                                Circle()
                                    .fill(Color(hex: item.colorHex))
                                    .frame(width: 48, height: 48)
                                    .padding(4)
                                    .overlay {
                                        if item.id == model.pinlistID {
                                            Circle().strokeBorder(Color.ink, lineWidth: 3)
                                        }
                                    }
                                Text(item.name)
                                    .pinFont(.secondary)
                                    .foregroundStyle(.ink)
                                    .lineLimit(1)
                                    .frame(maxWidth: 72)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.name)
                        .accessibilityAddTraits(item.id == model.pinlistID ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 2)
            }
        }
    }

    /// « · suggérée d'après le type de lieu », « · à toi de choisir », « · sans choix, il ira dans « À trier » ».
    private var pinlistHint: String {
        if model.media != nil {
            return model.pinlistID == nil ? " · sans choix, il ira dans « À trier »" : " · à toi de choisir"
        }
        return model.suggestedFromKind ? " · suggérée d'après le type de lieu" : ""
    }

    // MARK: - Épinglé (maquette 04)

    private var saved: some View {
        VStack(spacing: Spacing.l) {
            Group {
                if let image = model.image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if let media = model.media {
                    Image(media.kind.illustration).resizable().scaledToFill()
                } else {
                    StylizedPlan(colorHex: model.colorHex, seed: seed)
                }
            }
            .frame(width: 196, height: 244)
            .overlay(alignment: .bottomLeading) {
                BoardPill(dotHex: model.colorHex, text: model.title)
                    .padding(10)
            }
            .clipShape(RoundedRectangle(cornerRadius: Board.radius, style: .continuous))
            .shadow(color: .black.opacity(0.08), radius: 16, y: 6)
            .frame(maxWidth: .infinity)
            .padding(.top, Spacing.s)

            VStack(spacing: Spacing.s) {
                Text(model.media != nil && model.pinlist == nil
                     ? "Mis dans « À trier »" : "Rangé dans \(model.pinlist?.name ?? "À trier")")
                    .pinFont(.previewTitle)
                    .foregroundStyle(.ink)
                    .multilineTextAlignment(.center)
                Text(model.media != nil
                     ? (model.pinlist == nil ? "Il t'attend dans À trier, avec le lien." : "Il t'attend sur ton board, avec le lien.")
                     : model.pinlist == nil
                     ? "Il t'attend dans À trier, avec le lien du post."
                     : "Il t'attend sur ton board, avec le lien du post.")
                    .pinFont(.boardBody)
                    .foregroundStyle(.muted)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)

            Spacer(minLength: 0)

            HStack(spacing: Spacing.m) {
                Button("Terminé", action: model.close)
                    .buttonStyle(WideButtonStyle(style: .card))
                    .frame(maxWidth: 140)
                Button("Ouvrir Pinpin", action: model.openPinpin)
                    .buttonStyle(WideButtonStyle(style: .ink))
            }
        }
    }
}

/// Boutons du formulaire « Nouvelle Pinlist » (44 pt) : « Annuler » sur fond papier, « Créer et choisir » encre.
private struct FormButtonStyle: ButtonStyle {
    var background: Color
    var foreground: Color
    var wide = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .pinFont(.bodyStrong)
            .foregroundStyle(foreground)
            .padding(.horizontal, 20)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: 44)
            .background(background, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Grand bouton pilule, de toute la largeur disponible.
private struct WideButtonStyle: ButtonStyle {
    var style: RoundStyle

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .pinFont(.bodyStrong)
            .foregroundStyle(style.foreground)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(style.background, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
