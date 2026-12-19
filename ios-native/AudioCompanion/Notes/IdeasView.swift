import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Rec, inside Notes: a big record button, then the ideas. The recording settings are in the
/// sheet opened by the ⋯ button (RecordSettingsButton, next to the Projets / Rec pills).
struct IdeasPanel: View {
    @EnvironmentObject private var ideas: IdeasStore
    @State private var importing = false
    @State private var favOnly = false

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
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { favOnly.toggle(); ideas.openId = nil }
                    } label: {
                        Image(systemName: favOnly ? "heart.fill" : "heart")
                            .font(.system(size: 17, weight: .regular))
                            .foregroundStyle(favOnly ? Color.black : Color.acInk)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(favOnly ? Color.white : .clear))
                            .overlay(Circle().strokeBorder(favOnly ? Color.white : Color.acLine, lineWidth: 1.5))
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressScale())
                    .accessibilityLabel(L("Afficher seulement les favoris"))
                    .accessibilityAddTraits(favOnly ? .isSelected : [])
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
                             ? L("Aucune idée pour l’instant. Touchez « Enregistrer » et jouez : mélodie, riff, accords… Vous pouvez aussi importer un mémo du Dictaphone.")
                             : L("Aucune idée en favori. Touchez le cœur d’une idée pour la retrouver ici."))
                }
                ForEach(list) { i in
                    row(i)
                    if ideas.openId == i.id {
                        IdeaDetail(idea: i).padding(.vertical, 16).id(i.id)
                    }
                }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: true) { r in
            guard case .success(let urls) = r else { return }
            Task { for u in urls { await ideas.importFile(u) } }
        }
    }

    /// Name and summary (tap: open or close), then the favourite heart.
    private func row(_ i: Idea) -> some View {
        let on = ideas.openId == i.id
        // "il y a 2 h" never splits across two lines
        let ago = NotesClock.ago(i.createdAt).replacingOccurrences(of: " ", with: "\u{00A0}")
        return HStack(spacing: 8) {
            Button {
                withAnimation(.easeOut(duration: 0.15)) { ideas.openId = on ? nil : i.id }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(i.displayName).font(.display(24, on ? .regular : .light)).tracking(-0.5).lineLimit(2)
                    MonoLabel(text: "\(i.summary) · \(ago)", size: 11.5, tracking: 0.1)
                        .foregroundStyle(Color.acMuted)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 18)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])

            Button {
                ideas.update(i.id) { $0.fav.toggle() }
            } label: {
                Image(systemName: i.fav ? "heart.fill" : "heart")
                    .font(.system(size: 19))
                    .foregroundStyle(i.fav ? Color.acCoral : Color.acMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(i.fav ? L("Retirer des favoris") : L("Ajouter aux favoris"))
        }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }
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
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.acInk)
                .frame(width: 44, height: 44)
                .overlay(Circle().strokeBorder(Color.acLine, lineWidth: 1.5))
                .overlay(alignment: .topTrailing) {
                    if recorder.clickOn || recorder.countIn {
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
    let done: () -> Void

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
                OptionRow(label: L("Clic au casque"), selected: recorder.clickOn, action: { recorder.clickOn.toggle() }) {
                    OnOff(on: recorder.clickOn)
                }
                OptionRow(label: L("Décompte d’une mesure"), selected: recorder.countIn, action: { recorder.countIn.toggle() }) {
                    OnOff(on: recorder.countIn)
                }
                .disabled(recorder.isActive)
                if recorder.clickOn || recorder.countIn {
                    TempoRow().disabled(recorder.isActive)
                }
                if recorder.clickOn {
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
                    VStack(spacing: size * 0.06) {
                        RoundedRectangle(cornerRadius: size * 0.03).fill(Color.acCoral)
                            .frame(width: size * 0.2, height: size * 0.2)
                        MonoLabel(text: "Stop", size: 12, tracking: 0.16).foregroundStyle(Color.acCardInk)
                    }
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
        VStack(alignment: .leading, spacing: 18) {
            TextField(L("Nom de l’idée"), text: Binding(
                get: { idea.name },
                set: { v in ideas.update(idea.id) { $0.name = String(v.prefix(120)) } }))
                .font(.display(30)).tracking(-1)
                .submitLabel(.done)
            MonoLabel(text: L("Enregistrée le \(NotesClock.day(idea.createdAt)) · \(Format.time(idea.duration))"), size: 12, tracking: 0.12)
                .foregroundStyle(Color.acMuted)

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
                    MonoLabel(text: L("Détails"), size: 12, tracking: 0.14)
                    Image(systemName: details ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .semibold))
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
                    player.stop()
                    if ideas.makeProject(idea.id, in: notes) != nil { app.notesSection = .projects }
                }
                ActionPill(title: L("Partager le fichier")) {
                    if let url = ideas.shareURL(idea) { share = ShareFile(url: url) }
                }
            }
            Text(L("« Créer un projet » ouvre un projet à l’étape Idée, avec cet enregistrement en V1."))
                .font(.text(14)).foregroundStyle(Color.acMuted)

            HStack {
                Spacer()
                ActionPill(title: confirmDelete ? L("Confirmer : supprimer l’idée") : L("Supprimer l’idée"),
                           danger: true, armed: confirmDelete) {
                    if confirmDelete { player.stop(); ideas.delete(idea.id) } else { arm($confirmDelete) }
                }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 22)
        .background(Color.acChip, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.acLine))
        .onAppear { player.load(idea.id, url: ideas.audioURL(idea)) }
        .sheet(item: $share) { f in ShareSheet(items: [f.url]) }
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
    let url: URL
    var id: String { url.path }
}

/// The system share sheet (AirDrop to a Mac, Mail, Fichiers…).
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
