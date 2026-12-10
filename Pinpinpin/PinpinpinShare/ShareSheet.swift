import SwiftUI

/// Feuille « Ajouter à Pinpin » (maquettes 03 et 04).
struct ShareSheet: View {
    @ObservedObject var model: ShareModel
    /// Graine du plan stylisé : un tracé par partage.
    @State private var seed = UUID().stableSeed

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
            placeCard
            if model.place != nil, !model.pinlists.isEmpty { pinlistPicker }
            Spacer(minLength: 0)
            Button(action: model.pin) {
                HStack(spacing: Spacing.m) {
                    PinGlyph(size: 18)
                    Text(model.place == nil ? "Mettre dans À trier" : "Épingler")
                        .pinFont(.bodyStrong)
                }
                .foregroundStyle(.ink)
                .frame(maxWidth: .infinity, minHeight: 60)
                .background(Color.pinYellow, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(model.step == .searching)
            .opacity(model.step == .searching ? 0.5 : 1)
        }
    }

    /// Le post partagé : sa photo et ce qu'on en garde.
    private var source: some View {
        HStack(spacing: Spacing.m) {
            Group {
                if let image = model.image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    StylizedPlan(colorHex: model.colorHex, seed: seed, fadesBottom: false)
                }
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(model.sourceApp.map { "Un post \($0)" } ?? "Un post partagé")
                    .pinFont(.bodyStrong)
                    .foregroundStyle(.ink)
                Text(model.image == nil ? "Le lien reste sur le pin" : "Le lien et la photo restent sur le pin")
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
        .padding(10)
        .background(Color.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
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
                + Text(model.suggestedFromKind ? " · suggérée d'après le type de lieu" : "").foregroundColor(.muted))
                .pinFont(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: Spacing.l) {
                    ForEach(model.pinlists) { item in
                        Button {
                            model.pinlistID = item.id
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

    // MARK: - Épinglé (maquette 04)

    private var saved: some View {
        VStack(spacing: Spacing.l) {
            Group {
                if let image = model.image {
                    Image(uiImage: image).resizable().scaledToFill()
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
                Text("Rangé dans \(model.pinlist?.name ?? "À trier")")
                    .pinFont(.previewTitle)
                    .foregroundStyle(.ink)
                    .multilineTextAlignment(.center)
                Text(model.pinlist == nil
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
