import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct NotesView: View {
    @EnvironmentObject private var store: NotesStore
    @EnvironmentObject private var pro: ProStore
    @EnvironmentObject private var ideas: IdeasStore
    @EnvironmentObject private var recorder: IdeaRecorder
    @EnvironmentObject private var player: NotesPlayer
    @EnvironmentObject private var app: AppState
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var backDrag: CGFloat = 0
    @State private var pageWidth: CGFloat = 400
    private var compact: Bool { sizeClass == .compact }

    /// One step back: version → project → project list.
    private func goBack() {
        if store.currentBounce != nil { store.bounceId = nil } else { store.open(nil) }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 44) {
                    AppHeader().id("top")
                    // Only the page moves with the back swipe; the header stays put
                    if let p = store.current, let b = store.currentBounce {
                        VersionScreen(project: p, bounce: b).offset(x: backDrag)
                    } else if let p = store.current {
                        ProjectDetail(project: p, compact: compact).offset(x: backDrag)
                    } else {
                        VStack(alignment: .leading, spacing: 28) {
                            HStack(spacing: 8) {
                                PillButton(title: L("Projets"), selected: app.notesSection == .projects) {
                                    withAnimation(.easeOut(duration: 0.15)) { app.notesSection = .projects }
                                }
                                PillButton(title: "Rec", selected: app.notesSection == .ideas) {
                                    withAnimation(.easeOut(duration: 0.15)) { app.notesSection = .ideas }
                                }
                                PillButton(title: L("Accordeur"), selected: app.notesSection == .tuner) {
                                    withAnimation(.easeOut(duration: 0.15)) { app.notesSection = .tuner }
                                }
                                .disabled(recorder.isActive)
                                Spacer(minLength: 0)
                                // Always laid out (hidden outside Rec) so the pills never move
                                RecordSettingsButton()
                                    .opacity(app.notesSection == .ideas ? 1 : 0)
                                    .allowsHitTesting(app.notesSection == .ideas)
                                    .accessibilityHidden(app.notesSection != .ideas)
                            }
                            switch app.notesSection {
                            case .ideas: IdeasPanel()
                            case .tuner: TunerPanel()
                            case .projects: ProjectList()
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 24).padding(.bottom, 48)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: store.openId) { _, _ in proxy.scrollTo("top", anchor: .top) }
            .onChange(of: store.bounceId) { _, _ in proxy.scrollTo("top", anchor: .top) }
            .onChange(of: app.notesSection) { _, _ in player.pause() }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
        // Swipe from the left edge, as in Apple's apps: the page follows the finger, then slides out
        // and the previous screen takes its place without any other animation.
        .modifier(EdgeBack(enabled: store.current != nil,
            changed: { dx in
                var t = Transaction(); t.disablesAnimations = true
                withTransaction(t) { backDrag = max(0, dx) }
            },
            ended: { dx, vx in
                let back = (dx > pageWidth * 0.3 || vx > 600) && vx > -200
                if back {
                    withAnimation(.easeOut(duration: 0.16)) { backDrag = pageWidth } completion: {
                        var t = Transaction(); t.disablesAnimations = true
                        withTransaction(t) { goBack(); backDrag = 0 }
                    }
                } else {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { backDrag = 0 }
                }
            }))
        .onAppear(perform: quickRecord)
        .onChange(of: app.quickRecord) { _, on in if on { quickRecord() } }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 0).background(Color.acBackground) }
        .background(Color.acBackground.ignoresSafeArea())
        .foregroundStyle(Color.acInk)
    }

    /// "Enregistrer une idée" from Siri, Shortcuts or the Action button: straight to Rec, recording.
    private func quickRecord() {
        guard app.quickRecord else { return }
        app.quickRecord = false
        store.open(nil)
        ideas.openId = nil
        app.notesSection = .ideas
        guard !recorder.isActive else { return }
        player.pause()
        Task {
            try? await Task.sleep(for: .milliseconds(400))   // let the app finish coming to the front
            // The widget and the Siri shortcut are Pro (StoreKit may not have answered yet at launch)
            if !pro.isPro { await pro.refresh() }
            guard pro.require(.rec) else { return }
            recorder.record(into: ideas)
        }
    }
}

// MARK: - Project list

private struct ProjectList: View {
    @EnvironmentObject private var store: NotesStore
    @EnvironmentObject private var pro: ProStore
    @State private var filter = "open"
    @State private var favOnly = false

    private var list: [Project] {
        store.projects
            .filter { filter == "all" || (filter == "done" ? $0.isDone : !$0.isDone) }
            .filter { !favOnly || $0.fav }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                SectionTitle(L("Projets"))
                Spacer()
                HeartFilter(on: favOnly) { withAnimation(.easeOut(duration: 0.15)) { favOnly.toggle() } }
                PlusButton(label: L("Nouveau projet")) {
                    if pro.canCreateProject(count: store.projects.count) { store.newProject() } else { pro.offer = .projects }
                }
            }
            FlowLayout {
                PillButton(title: L("En cours"), selected: filter == "open") { filter = "open" }
                PillButton(title: L("Terminés"), selected: filter == "done") { filter = "done" }
                PillButton(title: L("Tous"), selected: filter == "all") { filter = "all" }
            }
            .padding(.top, 18).padding(.bottom, 6)

            if !pro.canCreateProject(count: store.projects.count) {
                ProBanner(feature: .projects,
                          title: L("\(store.projects.count) projets sur 3"),
                          text: L("Passez à Pro pour créer autant de projets que vous voulez."))
                    .padding(.vertical, 12)
            }

            if list.isEmpty {
                EmptyRow(text: favOnly && !store.projects.isEmpty ? L("Aucun projet en favori.")
                         : filter == "done" ? L("Aucun projet terminé pour l’instant.")
                         : store.projects.isEmpty ? L("Aucun projet. Touchez « + » pour en créer un.")
                         : L("Aucun projet en cours : tout est terminé."))
            }
            ForEach(list) { p in
                HStack(spacing: 4) {
                    Button { store.open(p.id) } label: { row(p) }.buttonStyle(.plain)
                    HeartButton(on: p.fav) { store.update(p.id, touch: false) { $0.fav.toggle() } }
                        .padding(.trailing, -10)
                }
                .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }
            }
        }
    }

    private func row(_ p: Project) -> some View {
        let last = p.bounces.last?.label ?? L("Aucune version")
        let ago = p.isStale ? L("en pause, \(NotesClock.ago(p.updatedAt))") : NotesClock.ago(p.updatedAt)
        let sub = "\(last) · \(Count.notes(p.noteCount)) · \(ago)"
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(p.name.isEmpty ? L("Sans titre") : p.name).font(.display(24)).tracking(-0.5)
                MonoLabel(text: sub, size: 11.5, tracking: 0.1)
                    .foregroundStyle(p.isStale ? Color.acCoralHi : Color.acMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            StatusChip(text: NotesClock.statusLabel(p.status), done: p.isDone)
        }
        .padding(.vertical, 18)
        .contentShape(Rectangle())
    }
}

private struct StatusChip: View {
    let text: String
    let done: Bool
    var body: some View {
        MonoLabel(text: text, size: 12, tracking: 0.14)
            .foregroundStyle(done ? Color.acMintInk : Color.acMuted)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(done ? Color.acMint : Color.acChip, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(done ? Color.acMint : Color.acLine))
    }
}

/// "Étape": shows only the current stage; touch it to pick another.
private struct StageMenu: View {
    let status: String
    let set: (String) -> Void
    var body: some View {
        Menu {
            Picker(L("Étape"), selection: Binding(get: { status }, set: set)) {
                ForEach(NotesClock.statuses, id: \.self) { s in
                    Text(NotesClock.statusLabel(s)).tag(s)
                }
            }
        } label: {
            HStack(spacing: 10) {
                MonoLabel(text: L("Étape :"), size: 12, tracking: 0.14).foregroundStyle(Color.acMuted)
                HStack(spacing: 8) {
                    MonoLabel(text: NotesClock.statusLabel(status), size: 12, tracking: 0.14)
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(Color.black)
                .padding(.leading, 14).padding(.trailing, 12).padding(.vertical, 8)
                .background(Color.white, in: Capsule())
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(L("Étape : \(NotesClock.statusLabel(status))"))
    }
}

struct EmptyRow: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.text(17)).foregroundStyle(Color.acMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 22)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }
    }
}

// MARK: - Project detail

private struct ProjectDetail: View {
    @EnvironmentObject private var store: NotesStore
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var comparo: ComparoModel
    @EnvironmentObject private var player: NotesPlayer
    let project: Project
    let compact: Bool
    @State private var adding = false
    @State private var swipedId: String?
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 44) {
            VStack(alignment: .leading, spacing: 14) {
                Button { store.open(nil) } label: { MonoLabel(text: L("← Projets")).foregroundStyle(Color.acMuted) }
                    .buttonStyle(.plain)
                TextField(L("Nom du projet"), text: Binding(
                    get: { project.name },
                    set: { v in store.update(project.id) { $0.name = String(v.prefix(120)) } }))
                    .font(.display(compact ? 40 : 64))
                    .tracking(-1.5)
                    .submitLabel(.done)
                MonoLabel(text: L("Créé le \(NotesClock.day(project.createdAt)) · modifié \(NotesClock.ago(project.updatedAt))"),
                          size: 12, tracking: 0.14)
                    .foregroundStyle(Color.acMuted)
                StageMenu(status: project.status) { s in
                    if project.status != s { store.update(project.id) { $0.status = s } }
                }
                TextField(L("Notes du projet : ce qu’il reste à faire, idées, références…"), text: Binding(
                    get: { project.notes },
                    set: { v in store.update(project.id) { $0.notes = v } }), axis: .vertical)
                    .lineLimit(4...12)
                    .font(.text(16))
                    .padding(.horizontal, 16).padding(.vertical, 14)
                    .background(Color.acChip, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.acLine))
            }

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    SectionTitle(L("Versions"))
                    Spacer()
                    PlusButton(label: L("Ajouter un bounce")) { adding = true }
                        .disabled(store.busy)
                }
                if store.busy || !store.message.isEmpty {
                    Text(store.message).font(.text(14)).foregroundStyle(store.busy ? Color.acMuted : Color.acWarn)
                }
                VStack(spacing: 0) {
                    if project.bounces.isEmpty {
                        EmptyRow(text: L("Aucune version. Touchez « + » pour ajouter un bounce."))
                    }
                    ForEach(project.bounces.reversed()) { b in
                        SwipeToDelete(id: b.id, open: $swipedId) {
                            if player.loadedId == b.id { player.stop() }
                            withAnimation(.easeOut(duration: 0.25)) { store.deleteBounce(project.id, b.id) }
                        } content: {
                            HStack(spacing: 14) {
                                QuickPlay(bounce: b)
                                // A tap (not a Button) so a sideways drag on the row is not taken as a tap
                                bounceRow(b)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        if swipedId != nil { withAnimation { swipedId = nil } } else { store.bounceId = b.id }
                                    }
                                    .accessibilityAddTraits(.isButton)
                            }
                            .background(Color.black)
                        }
                        .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }
                    }
                }
            }


            HStack {
                Spacer()
                ActionPill(title: confirmDelete ? L("Confirmer : supprimer le projet entier") : L("Supprimer le projet"),
                           danger: true, armed: confirmDelete) {
                    if confirmDelete { store.deleteProject(project.id) } else { arm($confirmDelete) }
                }
                Spacer()
            }
        }
        // Back to the project list: the quick play stops (opening a version keeps it)
        .onDisappear { if store.current == nil { player.pause() } }
        .fileImporter(isPresented: $adding, allowedContentTypes: [.audio], allowsMultipleSelection: true) { r in
            guard case .success(let urls) = r else { return }
            let pid = project.id
            Task { for u in urls { await store.addBounce(to: pid, from: u) } }
        }
    }

    private func bounceRow(_ b: Bounce) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(b.label + (b.comment.isEmpty ? "" : " · " + b.comment))
                    .font(.display(24, .regular)).tracking(-0.5)
                    .lineLimit(2)
                MonoLabel(text: "\(b.file) · \(Format.time(b.duration)) · \(NotesClock.day(b.createdAt))", size: 11.5, tracking: 0.1)
                    .foregroundStyle(Color.acMuted)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            MonoLabel(text: Count.notes(b.notes.count), size: 12, tracking: 0.1).foregroundStyle(Color.acMuted)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.acMuted)
        }
        .padding(.vertical, 18)
        .contentShape(Rectangle())
    }
}

/// Small round play button on a version row: listen without opening the version.
/// Green to play, coral while playing, with a ring that fills as it plays.
private struct QuickPlay: View {
    @EnvironmentObject private var store: NotesStore
    let bounce: Bounce
    var body: some View {
        QuickPlayButton(id: bounce.id, url: store.audioURL(bounce), duration: bounce.duration, name: bounce.label)
    }
}

/// Small green play disc (coral while playing) with a progress ring: plays a version or an idea in place.
struct QuickPlayButton: View {
    @EnvironmentObject private var player: NotesPlayer
    let id: String
    let url: URL?
    let duration: Double
    let name: String

    private var mine: Bool { player.loadedId == id }
    private var playing: Bool { mine && player.playing }

    var body: some View {
        Button {
            player.load(id, url: url)
            player.toggle()
        } label: {
            ZStack {
                Circle().fill(playing ? Color.acCoral : Color.acGreen)
                if mine && duration > 0 {
                    Circle().trim(from: 0, to: min(1, player.position / duration))
                        .stroke(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(2)
                }
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .offset(x: playing ? 0 : 1)
            }
            .frame(width: 40, height: 40)
            .contentShape(Circle())
        }
        .buttonStyle(PressScale())
        .disabled(url == nil)
        .opacity(url == nil ? 0.3 : 1)
        .accessibilityLabel(playing ? L("Pause") : L("Écouter \(name)"))
    }
}

/// Two-tap delete: the first tap arms the button for 4 seconds.
@MainActor func arm(_ flag: Binding<Bool>) {
    flag.wrappedValue = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 4) { flag.wrappedValue = false }
}

// MARK: - One version, full screen

private struct VersionScreen: View {
    @EnvironmentObject private var store: NotesStore
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var comparo: ComparoModel
    let project: Project
    let bounce: Bounce

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button { store.bounceId = nil } label: {
                MonoLabel(text: "← " + (project.name.isEmpty ? L("Sans titre") : project.name))
                    .foregroundStyle(Color.acMuted).lineLimit(1)
            }
            .buttonStyle(.plain)
            Timeline(project: project, bounce: bounce) { side in
                guard let url = store.audioURL(bounce) else { return }
                comparo.load(side, url)
                app.tool = .comparo
            }
            .id(bounce.id)
        }
    }
}

// MARK: - Timeline of one version

private struct Timeline: View {
    @EnvironmentObject private var store: NotesStore
    @EnvironmentObject private var player: NotesPlayer
    let project: Project
    let bounce: Bounce
    let sendToComparo: (Side) -> Void

    @State private var attaching = false
    @State private var confirmDelete = false
    @State private var flashId: String?
    @State private var share: ShareFile?
    @State private var shareChoice = false

    private var hasAudio: Bool { store.audioURL(bounce) != nil }
    private var sortedNotes: [NoteItem] { bounce.notes.sorted { $0.t < $1.t } }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(bounce.label).font(.display(52, .regular)).tracking(-1.5)
                Spacer()
                RotateButton()
            }
            TextField(L("Ce qui change dans cette version (ex : voix +1 dB, nouveau limiteur)"), text: Binding(
                get: { bounce.comment },
                set: { v in store.updateBounce(project.id, bounce.id) { $0.comment = String(v.prefix(300)) } }))
                .font(.text(16))
                .padding(.horizontal, 16).padding(.vertical, 14)
                .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.acLine))

            Waveform(bounce: bounce, position: player.position) { t in
                player.seek(t, play: false)
            } onMarker: { n in
                player.seek(n.t, play: true)
                flash(n.id)
            }
            .frame(height: 128)

            HStack(spacing: 16) {
                MiniPlay(playing: player.playing, enabled: player.canPlay) { player.toggle() }
                MonoLabel(text: "\(Format.time(player.position)) / \(Format.time(bounce.duration))")
                    .foregroundStyle(Color.acMuted).monospacedDigit()
                Spacer(minLength: 0)
            }
            FlowLayout {
                if hasAudio {
                    ActionPill(title: L("Mettre en A")) { sendToComparo(.A) }
                    ActionPill(title: L("Mettre en B")) { sendToComparo(.B) }
                } else {
                    ActionPill(title: L("Associer le fichier audio")) { attaching = true }
                }
            }

            NoteComposer(project: project, bounce: bounce)

            VStack(spacing: 0) {
                if sortedNotes.isEmpty {
                    EmptyRow(text: L("Pas encore de note."))
                }
                ForEach(sortedNotes) { n in noteRow(n) }
            }

            // Trash (two taps) at the bottom left, share at the bottom right, as for an idea
            HStack {
                IconCircle(symbol: "trash", tint: confirmDelete ? Color.acCoral : Color.acMuted,
                           ring: confirmDelete ? Color.acCoral : Color.acLine,
                           label: confirmDelete ? L("Confirmer : supprimer la version et ses notes") : L("Supprimer cette version")) {
                    if confirmDelete { player.stop(); store.deleteBounce(project.id, bounce.id) } else { arm($confirmDelete) }
                }
                if confirmDelete {
                    MonoLabel(text: L("Toucher encore pour supprimer"), size: 11, tracking: 0.12)
                        .foregroundStyle(Color.acCoralHi)
                }
                Spacer()
                if hasAudio {
                    IconCircle(symbol: "square.and.arrow.up", tint: Color.acInk, ring: Color.acLine,
                               label: L("Partager le fichier")) {
                        if bounce.notes.isEmpty {
                            if let url = store.shareURL(project, bounce) { share = ShareFile(url: url) }
                        } else {
                            shareChoice = true
                        }
                    }
                    .confirmationDialog(L("Partager \(bounce.label)"), isPresented: $shareChoice, titleVisibility: .visible) {
                        Button(L("Fichier audio")) {
                            if let url = store.shareURL(project, bounce) { share = ShareFile(url: url) }
                        }
                        Button(L("Audio + notes")) {
                            let urls = store.shareWithNotes(project, bounce)
                            if !urls.isEmpty { share = ShareFile(urls: urls) }
                        }
                        Button(L("Annuler"), role: .cancel) {}
                    } message: {
                        Text(L("« Audio + notes » ajoute vos notes en marqueurs dans le WAV (lus par Reaper ou Logic Pro) et les joint en fichier texte."))
                    }
                }
            }
            .padding(.top, 18)
        }
        .sheet(item: $share) { f in ShareSheet(items: f.urls) }
        .onAppear { player.load(bounce.id, url: store.audioURL(bounce)) }
        .onChange(of: bounce.stored) { _, _ in player.load(bounce.id, url: store.audioURL(bounce)) }
        .fileImporter(isPresented: $attaching, allowedContentTypes: [.audio]) { r in
            guard case .success(let url) = r else { return }
            let pid = project.id, bid = bounce.id
            Task { await store.attachAudio(pid, bid, from: url) }
        }
    }

    private func flash(_ id: String) {
        withAnimation { flashId = id }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { withAnimation { if flashId == id { flashId = nil } } }
    }

    private func noteRow(_ n: NoteItem) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Button { player.seek(n.t, play: true) } label: {
                Text(Format.time(n.t)).font(.mono(13)).monospacedDigit().foregroundStyle(Color.acMint)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Aller à \(Format.time(n.t))"))
            Text(n.text).font(.text(17)).frame(maxWidth: .infinity, alignment: .leading)
            Button { store.deleteNote(project.id, bounce.id, n.id) } label: {
                Text("×").font(.system(size: 22, weight: .light)).foregroundStyle(Color.acMuted).padding(.horizontal, 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Supprimer la note"))
        }
        .padding(.vertical, 12)
        .background(flashId == n.id ? Color.acMint.opacity(0.1) : .clear)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }
    }
}

/// Note field: the note's time is taken when you start typing.
private struct NoteComposer: View {
    @EnvironmentObject private var store: NotesStore
    @EnvironmentObject private var player: NotesPlayer
    let project: Project
    let bounce: Bounce
    @State private var noteText = ""
    @State private var pendingT: Double?

    var body: some View {
        HStack(spacing: 12) {
            MonoLabel(text: Format.time(pendingT ?? player.position), size: 12, tracking: 0.1)
                .monospacedDigit()
                .foregroundStyle(Color.acMintInk)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(Color.acMint, in: RoundedRectangle(cornerRadius: 10))
            TextField(L("Ajouter une note à cet instant…"), text: $noteText)
                .font(.text(18))
                .submitLabel(.send)
                .onSubmit(addNote)
                .padding(.vertical, 8)
                .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }
            ActionPill(title: L("Ajouter")) { addNote() }
                .disabled(noteText.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .onChange(of: noteText) { old, new in
            if old.isEmpty && !new.isEmpty && pendingT == nil { pendingT = player.position }
            if new.isEmpty { pendingT = nil }
        }
    }

    private func addNote() {
        let text = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        store.addNote(project.id, bounce.id, at: pendingT ?? player.position, text: String(text.prefix(500)))
        noteText = ""
        pendingT = nil
    }
}

/// iPhone held sideways on a version: the waveform fills the screen, with play and the note field.
struct NotesLandscape: View {
    @EnvironmentObject private var store: NotesStore
    @EnvironmentObject private var player: NotesPlayer

    var body: some View {
        if let p = store.current, let b = store.currentBounce {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(b.label).font(.display(24, .regular)).tracking(-0.5)
                    MonoLabel(text: p.name.isEmpty ? L("Sans titre") : p.name, size: 12, tracking: 0.12)
                        .foregroundStyle(Color.acMuted).lineLimit(1)
                    Spacer(minLength: 0)
                    MonoLabel(text: "\(Format.time(player.position)) / \(Format.time(b.duration))")
                        .foregroundStyle(Color.acMuted).monospacedDigit()
                    RotateButton(toLandscape: false)
                }
                Waveform(bounce: b, position: player.position) { t in
                    player.seek(t, play: false)
                } onMarker: { n in
                    player.seek(n.t, play: true)
                }
                .frame(maxHeight: .infinity)
                currentNote(b)
                HStack(spacing: 16) {
                    MiniPlay(playing: player.playing, enabled: player.canPlay) { player.toggle() }
                    NoteComposer(project: p, bounce: b)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.acBackground.ignoresSafeArea())
            .foregroundStyle(Color.acInk)
            .onAppear { player.load(b.id, url: store.audioURL(b)) }
        }
    }

    /// The note just played (up to 5 seconds after its time).
    @ViewBuilder private func currentNote(_ b: Bounce) -> some View {
        let pos = player.position
        let n = b.notes.filter { $0.t <= pos + 0.05 && pos - $0.t < 5 }.max { $0.t < $1.t }
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if let n {
                Text(Format.time(n.t)).font(.mono(13)).monospacedDigit().foregroundStyle(Color.acMint)
                Text(n.text).font(.text(17)).lineLimit(1)
            } else {
                Text(" ").font(.text(17))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeOut(duration: 0.15), value: n?.id)
    }
}

struct MiniPlay: View {
    let playing: Bool
    let enabled: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(playing ? L("Pause") : L("Lecture"))
                .font(.display(15, .regular))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background {
                    if playing { Circle().fill(Color.acCoral) }
                    else {
                        Circle().fill(RadialGradient(colors: [.acGreen, .acGreen, .acGreenHi], center: .center, startRadius: 0, endRadius: 36))
                    }
                }
                .shadow(color: Color.acGreen.opacity(enabled && !playing ? 0.3 : 0), radius: 18)
        }
        .buttonStyle(PressScale())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
    }
}

/// Peaks as bars (played part in ink), white playhead, a mint marker per note. Tap to move.
private struct Waveform: View {
    let bounce: Bounce
    let position: Double
    let onSeek: (Double) -> Void
    let onMarker: (NoteItem) -> Void

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let d = max(bounce.duration, 0.001)
            let frac = min(1, position / d)
            ZStack(alignment: .topLeading) {
                Canvas { ctx, size in
                    ctx.fill(Path(CGRect(x: 0, y: size.height / 2 - 0.5, width: size.width, height: 1)), with: .color(.acLine))
                    let peaks = bounce.peaks
                    guard !peaks.isEmpty else { return }
                    let n = peaks.count, bw = size.width / CGFloat(n), gap: CGFloat = bw > 3 ? 1 : 0
                    for (i, p) in peaks.enumerated() {
                        let a = CGFloat(max(0.02, p)) * (size.height / 2 - 4)
                        let played = (Double(i) + 0.5) / Double(n) <= frac
                        let r = CGRect(x: CGFloat(i) * bw, y: size.height / 2 - a, width: max(1, bw - gap), height: a * 2)
                        ctx.fill(Path(r), with: .color(played ? .acInk : Color.acMuted.opacity(0.55)))
                    }
                }
                .contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { e in onSeek(Double(e.location.x / max(w, 1)) * d) })

                if bounce.peaks.isEmpty {
                    Text(L("Fichier audio absent"))
                        .font(.text(14)).foregroundStyle(Color.acMuted).multilineTextAlignment(.center).padding(12)
                        .frame(width: w, height: h)
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.acLine, style: StrokeStyle(lineWidth: 1, dash: [4])))
                        .allowsHitTesting(false)
                }

                Rectangle().fill(Color.white).frame(width: 1.5, height: h)
                    .offset(x: CGFloat(frac) * w)
                    .allowsHitTesting(false)

                ForEach(bounce.notes) { n in
                    Button { onMarker(n) } label: {
                        VStack(spacing: 0) {
                            Circle().fill(Color.acMint).frame(width: 10, height: 10)
                            Rectangle().fill(Color.acMint.opacity(0.7)).frame(width: 1.5)
                        }
                        .frame(width: 24, height: h)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: CGFloat(min(1, n.t / d)) * w - 12)
                    .accessibilityLabel("\(Format.time(n.t)) · \(n.text)")
                }
            }
        }
    }
}

/// Row that slides left to reveal a red "Supprimer" block; one row open at a time.
struct SwipeToDelete<Content: View>: View {
    let id: String
    @Binding var open: String?
    var title = L("Supprimer")
    var corner: CGFloat = 0
    var enabled = true
    let onDelete: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var drag: CGFloat = 0
    private let reveal: CGFloat = 112
    private let gap: CGFloat = 14     // black space between the row and the red block

    private var offset: CGFloat {
        let base: CGFloat = open == id ? -reveal : 0
        return min(0, max(-reveal * 1.4, base + drag))
    }

    var body: some View {
        content()
            .offset(x: offset)
            .modifier(SidewaysPan(enabled: enabled,
                changed: { dx in
                    if open != nil && open != id { withAnimation { open = nil } }
                    drag = dx
                },
                ended: { dx, vx in
                    let end = (open == id ? -reveal : 0) + dx
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        open = (end < -reveal / 2 || vx < -500) && vx < 300 ? id : (open == id ? nil : open)
                        drag = 0
                    }
                }))
            // The red block sits behind the row, as tall as it, and shows as the row slides left
            .background(alignment: .trailing) {
                Button(action: onDelete) {
                    Text(title)
                        .font(.text(16)).foregroundStyle(.white)
                        .frame(width: max(reveal, -offset) - gap)
                        .frame(maxHeight: .infinity)
                        .background(Color.acCoral, in: RoundedRectangle(cornerRadius: corner))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(offset < 0 ? 1 : 0)
                .accessibilityHidden(true)
            }
        .clipped()
        .accessibilityAction(named: Text(title)) { if enabled { onDelete() } }
        .onChange(of: enabled) { _, on in if !on && open == id { open = nil } }
    }
}

/// Sideways drag that coexists with the vertical ScrollView and cancels the row's tap.
/// iOS 18+: a UIKit pan that only starts when the finger moves more sideways than up/down.
struct SidewaysPan: ViewModifier {
    let enabled: Bool
    let changed: (CGFloat) -> Void
    let ended: (CGFloat, CGFloat) -> Void

    func body(content: Content) -> some View {
        if !enabled {
            content
        } else if #available(iOS 18.0, *) {
            content.gesture(HorizontalPan(changed: changed, ended: ended))
        } else {
            content.simultaneousGesture(
                DragGesture(minimumDistance: 18)
                    .onChanged { v in
                        if abs(v.translation.width) > abs(v.translation.height) { changed(v.translation.width) }
                    }
                    .onEnded { v in
                        ended(abs(v.translation.width) > abs(v.translation.height) ? v.translation.width : 0, 0)
                    })
        }
    }
}

@available(iOS 18.0, *)
struct HorizontalPan: UIGestureRecognizerRepresentable {
    let changed: (CGFloat) -> Void
    let ended: (CGFloat, CGFloat) -> Void

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let g = UIPanGestureRecognizer()
        g.delegate = context.coordinator
        return g
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) {
        let dx = g.translation(in: g.view).x
        switch g.state {
        case .began, .changed: changed(dx)
        case .ended: ended(dx, g.velocity(in: g.view).x)
        case .cancelled, .failed: ended(0, 0)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return false }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y) * 1.2
        }
    }
}

/// Pan from the screen's left edge (iOS 18+: the system edge gesture); earlier iOS: a drag that starts near the edge.
private struct EdgeBack: ViewModifier {
    let enabled: Bool
    let changed: (CGFloat) -> Void
    let ended: (CGFloat, CGFloat) -> Void

    func body(content: Content) -> some View {
        if !enabled {
            content
        } else if #available(iOS 18.0, *) {
            content.gesture(LeftEdgePan(changed: changed, ended: ended))
        } else {
            content.simultaneousGesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { v in if v.startLocation.x < 24 { changed(v.translation.width) } }
                    .onEnded { v in ended(v.startLocation.x < 24 ? v.translation.width : 0, 0) })
        }
    }
}

@available(iOS 18.0, *)
private struct LeftEdgePan: UIGestureRecognizerRepresentable {
    let changed: (CGFloat) -> Void
    let ended: (CGFloat, CGFloat) -> Void

    func makeUIGestureRecognizer(context: Context) -> UIScreenEdgePanGestureRecognizer {
        let g = UIScreenEdgePanGestureRecognizer()
        g.edges = .left
        return g
    }

    func handleUIGestureRecognizerAction(_ g: UIScreenEdgePanGestureRecognizer, context: Context) {
        let dx = g.translation(in: g.view).x
        switch g.state {
        case .began, .changed: changed(dx)
        case .ended: ended(dx, g.velocity(in: g.view).x)
        case .cancelled, .failed: ended(0, 0)
        default: break
        }
    }
}
