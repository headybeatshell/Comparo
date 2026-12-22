import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Rec, inside Notes: a big record button, then the ideas. The recording settings are in the
/// sheet opened by the ⋯ button (RecordSettingsButton, next to the Projets / Rec pills).
struct IdeasPanel: View {
    @EnvironmentObject private var ideas: IdeasStore
    @EnvironmentObject private var pro: ProStore
    @EnvironmentObject private var player: NotesPlayer
    @EnvironmentObject private var notes: NotesStore
    @EnvironmentObject private var recorder: IdeaRecorder
    @EnvironmentObject private var app: AppState
    @State private var importing = false
    @State private var favOnly = false
    @State private var swipedId: String?

    private var list: [Idea] {
        ideas.ideas
            .filter { !favOnly || $0.fav }
            .sorted { $0.createdAt > $1.createdAt }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 44) {
            RecordPanel()

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 8) {
                    SectionTitle(L("Idées"))
                    Spacer()
                    HeartFilter(on: favOnly) {
                        withAnimation(.easeOut(duration: 0.15)) { favOnly.toggle(); ideas.openId = nil }
                    }
                    ActionPill(title: L("Importer")) { importing = true }
                        .disabled(ideas.busy)
                }
                if !ideas.message.isEmpty {
                    Text(ideas.message).font(.text(14))
                        .foregroundStyle(ideas.busy ? Color.acMuted : Color.acWarn)
                        .padding(.top, 12)
                }
                if list.isEmpty {
                    EmptyRow(text: ideas.ideas.isEmpty
                             ? L("Aucune idée pour l’instant.")
                             : L("Aucune idée en favori."))
                }
                ForEach(list) { i in
                    SwipeToDelete(id: i.id, open: $swipedId) {
                        if player.loadedId == i.id { player.stop() }
                        withAnimation(.easeOut(duration: 0.25)) { ideas.delete(i.id) }
                    } content: {
                        row(i).background(Color.black)
                    }
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }
                }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: true) { r in
            guard case .success(let urls) = r else { return }
            Task { for u in urls { await ideas.importFile(u) } }
        }
        // One idea, full screen
        .fullScreenCover(isPresented: Binding(
            get: { ideas.idea(ideas.openId) != nil },
            set: { if !$0 { ideas.openId = nil } })) {
            if let i = ideas.idea(ideas.openId) {
                IdeaDetail(idea: i)
                    .environmentObject(ideas).environmentObject(notes).environmentObject(player)
                    .environmentObject(recorder).environmentObject(app).environmentObject(pro)
            }
        }
    }

    /// Name and summary (tap: open or close), then the favourite heart.
    private func row(_ i: Idea) -> some View {
        // "il y a 2 h" never splits across two lines
        let ago = NotesClock.ago(i.createdAt).replacingOccurrences(of: " ", with: "\u{00A0}")
        return HStack(spacing: 14) {
            QuickPlayButton(id: i.id, url: ideas.audioURL(i), duration: i.duration, name: i.displayName)
            VStack(alignment: .leading, spacing: 4) {
                    Text(i.displayName).font(.display(24, .light)).tracking(-0.5).lineLimit(2)
                    MonoLabel(text: "\(i.summary) · \(ago)", size: 11.5, tracking: 0.1)
                        .foregroundStyle(Color.acMuted)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 18)
                .contentShape(Rectangle())
                // A tap (not a Button) so a sideways drag on the row can open "Supprimer"
                .onTapGesture {
                    if swipedId != nil { withAnimation { swipedId = nil }; return }
                    ideas.openId = i.id
                }
                .accessibilityAddTraits(.isButton)

            HeartButton(on: i.fav) { ideas.update(i.id) { $0.fav.toggle() } }
        }
    }
}

// MARK: - Recording

private struct RecordPanel: View {
    @EnvironmentObject private var ideas: IdeasStore
    @EnvironmentObject private var recorder: IdeaRecorder
    @EnvironmentObject private var player: NotesPlayer
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        VStack(spacing: 32) {
            VStack(spacing: 20) {
                RecordDisc(phase: recorder.phase, size: sizeClass == .compact ? 168 : 200) {
                    if recorder.isActive { recorder.stop() } else { player.pause(); recorder.record(into: ideas) }
                }
                Text(Format.time(recorder.elapsed))
                    .font(.display(44)).tracking(-1).monospacedDigit()
                    .foregroundStyle(recorder.phase == .recording ? Color.acInk : Color.acMuted)
                LevelMeter(level: recorder.level, clipped: recorder.clipped)
                    .frame(height: 6)
                    .opacity(recorder.isActive ? 1 : 0.3)
                MonoLabel(text: statusLine, size: 11.5, tracking: 0.12)
                    .foregroundStyle(recorder.clipped ? Color.acCoralHi : Color.acMuted)
                    .multilineTextAlignment(.center)
                if !recorder.message.isEmpty {
                    Text(recorder.message).font(.text(15)).foregroundStyle(Color.acWarn).multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .sensoryFeedback(.impact(weight: .medium), trigger: recorder.phase)
        }
    }

    private var statusLine: String {
        if recorder.clipped { return L("Saturation : baissez le niveau ou éloignez le micro") }
        switch recorder.phase {
        case .idle:
            // The settings live behind ⋯: recall the ones that are on
            var parts: [String] = []
            if recorder.clickOn { parts.append(L("Clic")) }
            if recorder.countIn { parts.append(L("Décompte")) }
            if !parts.isEmpty { parts.append("\(recorder.bpm) BPM") }
            return parts.isEmpty ? L("Touchez pour enregistrer") : parts.joined(separator: " · ")
        case .countIn: return L("Décompte… jouez sur le 1")
        case .recording: return recorder.inputName.isEmpty ? L("Enregistrement") : L("Enregistrement · \(recorder.inputName)")
        }
    }
}

// MARK: - Settings (the ⋯ button)

/// The round ⋯ button next to the Projets / Rec pills. A mint dot shows when the click or the count-in is on.
struct RecordSettingsButton: View {
    @EnvironmentObject private var recorder: IdeaRecorder
    @EnvironmentObject private var pro: ProStore
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.acInk)
                .frame(width: 44, height: 44)
                .overlay(Circle().strokeBorder(Color.acLine, lineWidth: 1.5))
                .overlay(alignment: .topTrailing) {
                    if pro.isPro && (recorder.clickOn || recorder.countIn) {
                        Circle().fill(Color.acMint).frame(width: 9, height: 9)
                            .overlay(Circle().strokeBorder(Color.black, lineWidth: 2))
                            .offset(x: -3, y: 3)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(L("Réglages d’enregistrement"))
        .sheet(isPresented: $open) {
            RecordSettingsSheet { open = false }
                .environmentObject(recorder)
                .environmentObject(pro)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Color.acChip)
                .presentationCornerRadius(24)
        }
    }
}

/// Input, click, count-in and tempo.
private struct RecordSettingsSheet: View {
    @EnvironmentObject private var recorder: IdeaRecorder
    @EnvironmentObject private var pro: ProStore
    let done: () -> Void

    private var clickOn: Bool { pro.isPro && recorder.clickOn }
    private var countIn: Bool { pro.isPro && recorder.countIn }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    MonoLabel(text: L("Réglages d’enregistrement"), size: 12, tracking: 0.16).foregroundStyle(Color.acMuted)
                    Spacer()
                    ActionPill(title: "OK", action: done)
                }
                .padding(.bottom, 4)
                HStack(spacing: 16) {
                    Text(L("Entrée")).font(.text(20)).foregroundStyle(Color.acInk)
                    Spacer()
                    MonoLabel(text: recorder.inputName.isEmpty ? L("Micro de l’iPhone") : recorder.inputName, size: 11.5, tracking: 0.12)
                        .foregroundStyle(Color.acMuted).lineLimit(1)
                }
                .padding(.vertical, 18)
                .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }
                OptionRow(label: L("Clic au casque"), selected: clickOn, action: {
                    if pro.require(.rec, closing: done) { recorder.clickOn.toggle() }
                }) {
                    HStack(spacing: 10) { ProBadge(); OnOff(on: clickOn) }
                }
                OptionRow(label: L("Décompte d’une mesure"), selected: countIn, action: {
                    if pro.require(.rec, closing: done) { recorder.countIn.toggle() }
                }) {
                    HStack(spacing: 10) { ProBadge(); OnOff(on: countIn) }
                }
                .disabled(recorder.isActive)
                if clickOn || countIn {
                    TempoRow().disabled(recorder.isActive)
                }
                OptionRow(label: L("Remonter le niveau"), selected: recorder.normalize, action: { recorder.normalize.toggle() }) {
                    OnOff(on: recorder.normalize)
                }
                if clickOn {
                    Text(L("Sans casque, le clic s’entendra dans l’enregistrement. Un casque filaire de préférence : en Bluetooth, le clic arrive en retard."))
                        .font(.text(14)).foregroundStyle(Color.acMuted)
                        .padding(.top, 14)
                }
            }
            .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 28)
        }
        .onAppear { recorder.refreshRoute() }
    }
}

/// Big round record button: coral to record, count-in digits, then a cream disc with a stop square.
struct RecordDisc: View {
    let phase: IdeaRecorder.Phase
    let size: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                switch phase {
                case .idle:
                    Circle().fill(Color.acCoral)
                    Text(L("Enregistrer")).font(.display(size * 0.12, .regular)).foregroundStyle(.white)
                case .countIn(let n):
                    Circle().strokeBorder(Color.acCoral, lineWidth: 3)
                    Text("\(n)").font(.display(size * 0.42)).foregroundStyle(Color.acInk).monospacedDigit()
                case .recording:
                    Circle().fill(Color.acInk)
                    RoundedRectangle(cornerRadius: size * 0.03).fill(Color.acCoral)
                        .frame(width: size * 0.2, height: size * 0.2)
                }
            }
            .frame(width: size, height: size)
            .shadow(color: Color.acCoral.opacity(phase == .idle ? 0.35 : 0), radius: size * 0.16)
            .contentShape(Circle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(phase == .idle ? L("Enregistrer une idée") : L("Arrêter l’enregistrement"))
    }
}

/// Input level: mint, yellow above −3 dBFS, coral once the signal has clipped.
private struct LevelMeter: View {
    let level: Double
    let clipped: Bool
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.acLine)
                Capsule()
                    .fill(clipped ? Color.acCoral : level > 0.95 ? Color.acWarn : Color.acMint)
                    .frame(width: g.size.width * CGFloat(max(0, min(1, level))))
            }
        }
        .accessibilityHidden(true)
    }
}

struct OnOff: View {
    let on: Bool
    var body: some View {
        HStack(spacing: 10) {
            MonoLabel(text: on ? L("Oui") : L("Non"), size: 12).foregroundStyle(on ? Color.acInk : Color.acMuted)
            Circle().fill(on ? Color.acMint : .clear).frame(width: 8, height: 8)
        }
    }
}

private struct TempoRow: View {
    @EnvironmentObject private var recorder: IdeaRecorder

    var body: some View {
        HStack(spacing: 10) {
            Text("Tempo").font(.text(20)).foregroundStyle(Color.acInk)
                .frame(maxWidth: .infinity, alignment: .leading)
            step("−", L("Ralentir")) { recorder.bpm -= 1 }
            VStack(spacing: 0) {
                Text("\(recorder.bpm)").font(.display(26)).monospacedDigit()
                MonoLabel(text: "BPM", size: 10).foregroundStyle(Color.acMuted)
            }
            .frame(minWidth: 52)
            .accessibilityElement(children: .combine)
            step("+", L("Accélérer")) { recorder.bpm += 1 }
            ActionPill(title: "Tap") { recorder.tap() }
                .accessibilityLabel(L("Taper le tempo"))
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }
    }

    private func step(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(symbol).font(.system(size: 22, weight: .light)).foregroundStyle(Color.acInk)
                .frame(width: 40, height: 40)
                .overlay(Circle().strokeBorder(Color.acLine, lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(label)
    }
}

// MARK: - One idea

private struct IdeaDetail: View {
    @EnvironmentObject private var ideas: IdeasStore
    @EnvironmentObject private var pro: ProStore
    @EnvironmentObject private var notes: NotesStore
    @EnvironmentObject private var player: NotesPlayer
    @EnvironmentObject private var recorder: IdeaRecorder
    @EnvironmentObject private var app: AppState
    let idea: Idea

    @State private var confirmDelete = false
    @State private var share: ShareFile?
    @State private var details = false

    private var isLoaded: Bool { player.loadedId == idea.id }
    private var position: Double { isLoaded ? player.position : 0 }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.acBackground.ignoresSafeArea()
            ScrollView {
                content
                    .padding(.horizontal, 24)
                    .padding(.top, 72).padding(.bottom, 40)
                    .frame(maxWidth: 640, alignment: .leading)
                    .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .foregroundStyle(Color.acInk)

            Button { close() } label: {
                Text("×").font(.system(size: 26, weight: .light)).foregroundStyle(Color.acInk)
                    .frame(width: 44, height: 44)
                    .overlay(Circle().strokeBorder(Color.acLine, lineWidth: 1.5))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 16).padding(.top, 8)
            .accessibilityLabel(L("Fermer"))
        }
        .preferredColorScheme(.dark)
        .onAppear { player.load(idea.id, url: ideas.audioURL(idea)) }
        .sheet(item: $share) { f in ShareSheet(items: f.urls) }
    }

    private func close() {
        if isLoaded { player.pause() }
        ideas.openId = nil
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 18) {
            TextField(L("Nom de l’idée"), text: Binding(
                get: { idea.name },
                set: { v in ideas.update(idea.id) { $0.name = String(v.prefix(120)) } }))
                .font(.display(30)).tracking(-1)
                .submitLabel(.done)

            PeaksBar(peaks: idea.peaks, progress: position / max(idea.duration, 0.001)) { frac in
                player.seek(frac * idea.duration)
            }
            .frame(height: 96)

            HStack(spacing: 16) {
                MiniPlay(playing: player.playing && isLoaded, enabled: player.canPlay && isLoaded && !recorder.isActive) {
                    player.toggle()
                }
                MonoLabel(text: "\(Format.time(position)) / \(Format.time(idea.duration))")
                    .foregroundStyle(Color.acMuted).monospacedDigit()
                Spacer(minLength: 0)
            }

            Button { withAnimation(.easeOut(duration: 0.15)) { details.toggle() } } label: {
                HStack(spacing: 8) {
                    MonoLabel(text: details ? L("Masquer les détails") : L("Ajouter des détails"), size: 12, tracking: 0.14)
                    Image(systemName: details ? "minus" : "plus").font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(Color.acMuted)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(details ? .isSelected : [])

            if details {
                FlowLayout {
                    ForEach(IdeaTags.all, id: \.self) { t in
                        PillButton(title: IdeaTags.label(t), selected: idea.tag == t) {
                            ideas.update(idea.id) { $0.tag = $0.tag == t ? "" : t }
                        }
                    }
                }

                HStack(spacing: 12) {
                    field(L("Tempo (BPM)"), text: Binding(
                        get: { idea.bpm.map { String($0) } ?? "" },
                        set: { v in
                            let digits = String(v.filter(\.isNumber).prefix(3))
                            ideas.update(idea.id) { $0.bpm = Int(digits).flatMap { $0 > 0 ? $0 : nil } }
                        }))
                        .keyboardType(.numberPad)
                        .frame(maxWidth: 150)
                    field(L("Tonalité (ex : La mineur)"), text: Binding(
                        get: { idea.key },
                        set: { v in ideas.update(idea.id) { $0.key = String(v.prefix(40)) } }))
                }

                TextField(L("Ce que c’est, où ça pourrait aller…"), text: Binding(
                    get: { idea.text },
                    set: { v in ideas.update(idea.id) { $0.text = String(v.prefix(2000)) } }), axis: .vertical)
                    .lineLimit(2...8)
                    .font(.text(16))
                    .padding(.horizontal, 16).padding(.vertical, 14)
                    .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.acLine))
            }

            FlowLayout {
                ActionPill(title: L("Créer un projet"), primary: true) {
                    guard pro.canCreateProject(count: notes.projects.count)
                            || pro.require(.projects, closing: close) else { return }
                    player.stop()
                    if ideas.makeProject(idea.id, in: notes) != nil { app.notesSection = .projects }
                }
                if !notes.projects.isEmpty {
                    Menu {
                        ForEach(notes.projects.sorted { $0.updatedAt > $1.updatedAt }) { p in
                            Button(p.name) {
                                player.stop()
                                if ideas.addToProject(idea.id, project: p.id, in: notes) { app.notesSection = .projects }
                            }
                        }
                    } label: {
                        MonoLabel(text: L("Ajouter à un projet"), size: 12, tracking: 0.14)
                            .lineLimit(1)
                            .foregroundStyle(Color.acInk)
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .overlay(Capsule().strokeBorder(Color.acLine, lineWidth: 1))
                            .contentShape(Capsule())
                    }
                    .menuOrder(.fixed)
                }
            }

            // Trash (two taps) at the bottom left, share at the bottom right
            HStack {
                IconCircle(symbol: "trash", tint: confirmDelete ? Color.acCoral : Color.acMuted,
                           ring: confirmDelete ? Color.acCoral : Color.acLine,
                           label: confirmDelete ? L("Confirmer : supprimer l’idée") : L("Supprimer l’idée")) {
                    if confirmDelete { player.stop(); ideas.delete(idea.id) } else { arm($confirmDelete) }
                }
                if confirmDelete {
                    MonoLabel(text: L("Toucher encore pour supprimer"), size: 11, tracking: 0.12)
                        .foregroundStyle(Color.acCoralHi)
                }
                Spacer()
                IconCircle(symbol: "square.and.arrow.up", tint: Color.acInk, ring: Color.acLine,
                           label: L("Partager le fichier")) {
                    if let url = ideas.shareURL(idea) { share = ShareFile(url: url) }
                }
            }
            .padding(.top, 18)
        }
    }

    private func field(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .font(.text(16))
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.acLine))
    }
}

/// Peaks as bars (played part in ink) with a white playhead. Tap to move.
private struct PeaksBar: View {
    let peaks: [Double]
    let progress: Double
    let onSeek: (Double) -> Void

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let frac = min(1, max(0, progress))
            ZStack(alignment: .topLeading) {
                Canvas { ctx, size in
                    ctx.fill(Path(CGRect(x: 0, y: size.height / 2 - 0.5, width: size.width, height: 1)), with: .color(.acLine))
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
                .gesture(SpatialTapGesture().onEnded { e in onSeek(Double(e.location.x / max(w, 1))) })

                Rectangle().fill(Color.white).frame(width: 1.5, height: h)
                    .offset(x: CGFloat(frac) * w)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Sharing

struct ShareFile: Identifiable {
    let urls: [URL]
    init(url: URL) { urls = [url] }
    init(urls: [URL]) { self.urls = urls }
    var id: String { urls.map(\.path).joined(separator: "|") }
}

/// The system share sheet (AirDrop to a Mac, Mail, Fichiers…).
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// Round outlined button with a pictogram (trash, share…).
struct IconCircle: View {
    let symbol: String
    let tint: Color
    let ring: Color
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundStyle(tint)
                .frame(width: 48, height: 48)
                .overlay(Circle().strokeBorder(ring, lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(label)
    }
}
