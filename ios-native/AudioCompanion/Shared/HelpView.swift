import SwiftUI

/// Small "?" button at the top right of every tool.
struct HelpButton: View {
    @EnvironmentObject private var pro: ProStore
    @State private var showing = false
    var body: some View {
        Button { showing = true } label: {
            Text("?")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.black)
                .frame(width: 28, height: 28)
                .background(Color.white, in: Circle())
                .frame(width: 44, height: 44)   // comfortable touch target
                .contentShape(Circle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(L("Aide"))
        .fullScreenCover(isPresented: $showing) { HelpView().environmentObject(pro) }
    }
}

/// Full-screen explanation on black.
struct HelpView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var pro: ProStore

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.acBackground.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 36) {
                    VStack(alignment: .leading, spacing: 12) {
                        MonoLabel(text: "Studio Buddy").foregroundStyle(Color.acMuted)
                        Text(L("Trois outils pour écouter, suivre et réarranger votre musique."))
                            .font(.display(34)).tracking(-1)
                    }
                    section(logo: AnyView(ComparoLogo()), title: "Comparo", lines: [
                        L("Touchez une carte pour choisir un fichier, A et B. Ils démarrent ensemble : basculez de l’un à l’autre pendant la lecture, sans décalage."),
                        L("Chaque piste affiche son volume perçu (LUFS) et son true peak. En jaune : une crête au-dessus de −1 dBTP."),
                        L("« Écouter sur » simule un téléphone, des écouteurs, une voiture ou une enceinte Bluetooth."),
                        L("« Normalisation » fait entendre le volume après Spotify, Apple Music ou YouTube."),
                    ], pro: [
                        L("« Écouter sur » simule un téléphone, des écouteurs, une voiture ou une enceinte Bluetooth."),
                        L("« Normalisation » fait entendre le volume après Spotify, Apple Music ou YouTube."),
                    ])
                    section(logo: AnyView(NotesLogo()), title: "Notes", lines: [
                        L("Un projet par morceau, avec son étape, de l’idée au master."),
                    ] + (ProStore.freeForEveryone ? [] : [L("Projets illimités. Sans Pro, jusqu’à 3 projets.")]) + [
                        L("Ajoutez vos bounces : ils sont numérotés V1, V2, V3… et gardés dans l’app."),
                        L("Pendant l’écoute, commencez à écrire : la note se place à l’instant où vous avez commencé. Touchez un repère menthe pour y revenir."),
                        L("« Mettre en A » et « Mettre en B » envoient une version dans Comparo."),
                        L("Sur iPhone, tournez l’écran sur une version (ou touchez le bouton de rotation) : la forme d’onde passe en plein écran pour placer vos notes."),
                        L("Rec : touchez « Enregistrer » et jouez. Le son est pris sans traitement, en WAV, puis son niveau est remonté à la fin, sans compression (réglable avec le bouton ⋯)."),
                        L("Clic au casque et décompte d’une mesure, au tempo de votre choix : bouton ⋯ de Rec."),
                        L("Accordeur : jouez une note, elle s’affiche avec un repère de −50 à +50 cents. En menthe : juste. Le diapason se règle avec − et +."),
                        L("Le cœur met un projet ou une idée en favori ; le cœur rond en haut de la liste n’affiche que les favoris."),
                        L("Une idée qui prend forme devient un projet en un geste : son enregistrement devient la V1."),
                        L("Raccourci : dites « Enregistrer une idée dans Studio Buddy », ou mettez ce raccourci sur le bouton Action."),
                    ], pro: [
                        L("Projets illimités. Sans Pro, jusqu’à 3 projets."),
                        L("Clic au casque et décompte d’une mesure, au tempo de votre choix : bouton ⋯ de Rec."),
                        L("Raccourci : dites « Enregistrer une idée dans Studio Buddy », ou mettez ce raccourci sur le bouton Action."),
                    ])
                    widgetCard
                    section(logo: AnyView(ChopLogo()), title: "Chop", lines: [
                        L("Importez un jam joué au clic : depuis Fichiers, une version de Notes ou une idée de Rec."),
                        L("Le bouton ⋯ règle le tempo (avec Tap) et le premier temps, pour que la grille tombe sur le 1 : « Ici » le place à la tête de lecture. Sans « Caler sur les mesures », les coupes se font là où vous touchez."),
                        L("Découper : pendant l’écoute, touchez « Marquer le début » puis « Marquer la fin ». Le passage devient un bloc A, B, C…, calé sur les mesures."),
                        L("Sur iPhone, tournez l’écran dans Découper (ou touchez le bouton de rotation) : la forme d’onde passe en plein écran pour mieux découper."),
                        L("Touchez la lettre d’un bloc pour l’écouter en boucle, « + » pour l’ajouter à l’arrangement. Appui long : « Trim » pour ajuster son début et sa fin, ou supprimer."),
                        L("Arranger : ajoutez les blocs dans l’ordre voulu, sur une grille de 16 mesures par ligne. Touchez un bloc pour le déplacer, le doubler ou le retirer."),
                        L("Exportez en WAV vers Notes, dans Comparo ou par le partage. Le jam d’origine n’est jamais modifié."),
                    ], pro: [
                        L("Arranger : ajoutez les blocs dans l’ordre voulu, sur une grille de 16 mesures par ligne. Touchez un bloc pour le déplacer, le doubler ou le retirer."),
                        L("Exportez en WAV vers Notes, dans Comparo ou par le partage. Le jam d’origine n’est jamais modifié."),
                    ])
                    gestures
                    VStack(alignment: .leading, spacing: 10) {
                        MonoLabel(text: L("Bon à savoir"), size: 12).foregroundStyle(Color.acMuted)
                        bullet(L("Depuis l’app Fichiers, AirDrop ou Mail, « Ouvrir dans Studio Buddy » envoie un fichier audio vers l’outil ouvert."))
                        bullet(L("Le son est lu sans traitement quand les options sont sur « Studio » et « Aucune »."))
                        bullet(L("Tout reste sur l’appareil : rien n’est envoyé sur Internet. Vos projets sont dans Fichiers › Sur mon iPhone › Studio Buddy."))
                    }
                    if !ProStore.freeForEveryone { proSection }
                }
                .padding(.horizontal, 24)
                .padding(.top, 72).padding(.bottom, 48)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .foregroundStyle(Color.acInk)

            Button { dismiss() } label: {
                Text("×").font(.system(size: 26, weight: .light)).foregroundStyle(Color.acInk)
                    .frame(width: 44, height: 44)
                    .overlay(Circle().strokeBorder(Color.acLine, lineWidth: 1.5))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 16).padding(.top, 8)
            .accessibilityLabel(L("Fermer"))
            .keyboardShortcut(.cancelAction)
        }
        .preferredColorScheme(.dark)
    }

    /// The Rec widget: its icon and how to put it on the Lock Screen.
    private var widgetCard: some View {
        HStack(alignment: .top, spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(Color.black)
                RoundedRectangle(cornerRadius: 14).strokeBorder(Color.acLine)
                Circle().fill(Color.acCoral).frame(width: 38, height: 38)
                    .shadow(color: Color.acCoral.opacity(0.45), radius: 6)
                Text("Rec").font(.system(size: 12, weight: .regular)).foregroundStyle(.white)
            }
            .frame(width: 64, height: 64)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    MonoLabel(text: L("Widget Rec"), size: 12).foregroundStyle(Color.acMint)
                    ProBadge()
                }
                Text(L("Ajoutez-le sur l’écran verrouillé pour enregistrer une idée à tout moment, en un toucher, sans chercher l’app."))
                    .font(.text(17)).foregroundStyle(Color.acInk.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                Text(L("Appui long sur l’écran verrouillé › Personnaliser › touchez la zone des widgets › Studio Buddy. Il existe aussi pour l’écran d’accueil."))
                    .font(.text(15)).foregroundStyle(Color.acMuted)
                    .fixedSize(horizontal: false, vertical: true)
                if !pro.isPro {
                    Text(L("Le widget et le raccourci Siri font partie de Pro."))
                        .font(.text(15)).foregroundStyle(Color.acMint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.acChip, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(pro.isPro ? Color.acLine : Color.acMint.opacity(0.35)))
        .onTapGesture { if !pro.isPro { _ = pro.require(.rec, closing: { dismiss() }) } }
    }

    /// Small gesture shortcuts, each with its pictogram.
    private var gestures: some View {
        VStack(alignment: .leading, spacing: 18) {
            MonoLabel(text: L("Gestes"), size: 12).foregroundStyle(Color.acMuted)
            gesture("hand.point.left", L("Glisser vers la gauche"),
                    L("Sur une version, une idée ou un bloc de Chop : fait apparaître « Supprimer ». Sur une piste de Comparo : « Retirer »."))
            gesture("arrow.left.and.right", L("Glisser le titre"),
                    L("En haut de l’écran : passe d’un outil à l’autre. Notes dépasse à gauche de Comparo, Chop à droite ; touchez un nom pour y aller."))
            gesture("hand.point.right", L("Balayer depuis le bord gauche"),
                    L("Dans Notes : revient d’une version au projet, puis du projet à la liste."))
            gesture("hand.tap", L("Appui long"),
                    L("Sur un bloc de Chop : « Trim » ou supprimer. Dans Arranger : renommer le bloc."))
            gesture("rectangle.portrait.rotate", L("Tourner l’iPhone"),
                    L("Sur une version de Notes ou dans Découper : la forme d’onde passe en plein écran."))
            gesture("hand.pinch", L("Pincer"),
                    L("Dans Trim : zoomer sur la forme d’onde. Glissez pour vous déplacer, tirez les poignées pour ajuster."))
            gesture("waveform", L("Toucher la forme d’onde"),
                    L("Place la lecture à cet endroit. Un repère menthe ramène à sa note."))
            gesture("play.fill", L("Lecture rapide"),
                    L("Le rond vert à gauche d’une version l’écoute sans l’ouvrir."))
            gesture("square.and.arrow.up", L("Partager"),
                    L("Sur une version : « Audio + notes » envoie le WAV avec vos notes en marqueurs, à retrouver dans Reaper ou Logic Pro, et un fichier texte des notes. Sur une idée ou dans Chop : le fichier audio."))
        }
        .padding(.top, 24)
        .overlay(alignment: .top) { Rectangle().fill(Color.acLine).frame(height: 1) }
    }

    private func gesture(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.system(size: 20))
                .foregroundStyle(Color.acMint)
                .frame(width: 48, height: 48)
                .background(Color.acChip, in: Circle())
                .overlay(Circle().strokeBorder(Color.acLine))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                MonoLabel(text: title, size: 12).foregroundStyle(Color.acInk)
                Text(text).font(.text(16)).foregroundStyle(Color.acInk.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 4)
        }
        .accessibilityElement(children: .combine)
    }

    /// Studio Buddy Pro: what it unlocks, and a way to the Pro screen (buy or restore).
    private var proSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                MonoLabel(text: "Studio Buddy Pro", size: 12).foregroundStyle(Color.acMuted)
                if pro.isPro {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.acMint)
                }
            }
            Text(pro.isPro
                 ? (pro.isGift ? L("Pro est offert aux utilisateurs de la première version. Toutes les fonctions sont débloquées.")
                               : L("Pro est activé. Toutes les fonctions sont débloquées."))
                 : L("Les fonctions marquées « PRO » se débloquent avec un achat unique : « Écouter sur » et la normalisation, les projets illimités, le clic, le décompte, le widget et Siri dans Rec, Arranger et l’export dans Chop."))
                .font(.text(17)).foregroundStyle(Color.acInk.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
            if !pro.isPro {
                ActionPill(title: L("Voir Studio Buddy Pro"), primary: true) {
                    _ = pro.require(.general, closing: { dismiss() })
                }
            }
        }
    }

    /// `pro`: the lines about Pro features, highlighted (until Pro is unlocked).
    private func section(logo: AnyView, title: String, lines: [String], pro proLines: [String] = []) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                logo
                Text(title.uppercased()).font(.display(20, .medium))
            }
            ForEach(lines, id: \.self) { line in
                if proLines.contains(line) && !pro.isPro { proBullet(line) } else { bullet(line) }
            }
        }
        .padding(.top, 24)
        .overlay(alignment: .top) { Rectangle().fill(Color.acLine).frame(height: 1) }
    }

    /// A Pro feature: "PRO" badge and a mint-edged band, so it stands out.
    private func proBullet(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ProBadge()
            Text(text).font(.text(17)).foregroundStyle(Color.acInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.acMint.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.acMint.opacity(0.35)))
        .onTapGesture { _ = pro.require(.general, closing: { dismiss() }) }
        .accessibilityAddTraits(.isButton)
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Circle().fill(Color.acMint).frame(width: 6, height: 6).alignmentGuide(.firstTextBaseline) { $0[.bottom] }
            Text(text).font(.text(17)).foregroundStyle(Color.acInk.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
