import SwiftUI
import UniformTypeIdentifiers

/// Chop: import a jam, cut it into blocks (Découper), put the blocks in order (Arranger), export.
struct ChopView: View {
    @EnvironmentObject private var model: ChopModel
    @State private var settings = false

    var body: some View {
        ScrollView {
            VStack(spacing: 40) {
                AppHeader()
                if let s = model.current {
                    VStack(alignment: .leading, spacing: 32) {
                        HStack(spacing: 8) {
                            PillButton(title: L("Découper"), selected: model.mode == .cut) {
                                withAnimation(.easeOut(duration: 0.15)) { model.mode = .cut }
                            }
                            PillButton(title: L("Arranger"), selected: model.mode == .arrange) {
                                withAnimation(.easeOut(duration: 0.15)) { model.mode = .arrange }
                            }
                            Spacer(minLength: 0)
                            ChopSettingsButton { settings = true }
                        }
                        if !model.message.isEmpty {
                            Text(model.message).font(.text(15))
                                .foregroundStyle(model.busy ? Color.acMuted : Color.acWarn)
                        }
                        if model.mode == .cut { CutPanel(session: s) } else { ArrangePanel(session: s) }
                    }
                } else {
                    ChopImportPanel()
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 24).padding(.bottom, 48)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 0).background(Color.acBackground) }
        .background(Color.acBackground.ignoresSafeArea())
        .foregroundStyle(Color.acInk)
        .sheet(isPresented: $settings) {
            ChopSettingsSheet { settings = false }
                .environmentObject(model)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Color.acChip)
                .presentationCornerRadius(24)
        }
    }
}

/// "Mesure 12": the bar the playhead is in, counted from 1.
func barNumber(_ s: ChopSession, _ bar: Double) -> Int {
    min(s.barCount, max(1, Int(bar.rounded(.down)) + 1))
}

// MARK: - Import (first launch, or "Changer")

private struct ChopImportPanel: View {
    @EnvironmentObject private var model: ChopModel
    @EnvironmentObject private var notes: NotesStore
    @EnvironmentObject private var ideas: IdeasStore
    @State private var importing = false
    @State private var pickNotes = false
    @State private var pickIdea = false
    @State private var confirmDelete: String?

    private var projectsWithAudio: [Project] {
        notes.projects.filter { p in p.bounces.contains { notes.audioURL($0) != nil } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(L("Importer un jam")).padding(.bottom, 8)
            row(L("Depuis Fichiers"), "WAV · AIFF · M4A") { importing = true }
            row(L("Une version de Notes"), Count.projects(projectsWithAudio.count)) { pickNotes = true }
                .disabled(projectsWithAudio.isEmpty)
            row(L("Une idée de Rec"), Count.ideas(ideas.ideas.count)) { pickIdea = true }
                .disabled(ideas.ideas.isEmpty)
            if !model.message.isEmpty {
                Text(model.message).font(.text(15))
                    .foregroundStyle(model.busy ? Color.acMuted : Color.acWarn)
                    .padding(.top, 16)
            }

            if !model.sessions.isEmpty {
                SectionTitle(L("Jams")).padding(.top, 44).padding(.bottom, 8)
                ForEach(model.sessions.sorted { $0.updatedAt > $1.updatedAt }) { s in
                    jamRow(s)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: false) { r in
            guard case .success(let urls) = r, let u = urls.first else { return }
            Task { await model.importFile(u) }
        }
        .sheet(isPresented: $pickNotes) {
            ChopPickSheet(title: L("Une version de Notes"), done: { pickNotes = false }) {
                ForEach(projectsWithAudio) { p in
                    MonoLabel(text: p.name.isEmpty ? L("Sans titre") : p.name, size: 11.5, tracking: 0.14)
                        .foregroundStyle(Color.acMuted).padding(.top, 20)
                    ForEach(p.bounces.reversed()) { b in
                        if let url = notes.audioURL(b) {
                            pickRow(b.label, "\(Format.time(b.duration)) · \(b.file)") {
                                pickNotes = false
                                let name = "\(p.name.isEmpty ? L("Sans titre") : p.name) – \(b.label)"
                                Task { await model.importFile(url, name: name, projectId: p.id) }
                            }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $pickIdea) {
            ChopPickSheet(title: L("Une idée de Rec"), done: { pickIdea = false }) {
                ForEach(ideas.ideas.sorted { $0.createdAt > $1.createdAt }) { i in
                    if let url = ideas.audioURL(i) {
                        pickRow(i.displayName, i.summary) {
                            pickIdea = false
                            Task { await model.importFile(url, name: i.displayName) }
                        }
                    }
                }
            }
        }
    }

    private func row(_ label: String, _ detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(label).font(.text(20)).frame(maxWidth: .infinity, alignment: .leading)
                MonoLabel(text: detail, size: 11, tracking: 0.14).foregroundStyle(Color.acMuted)
            }
            .padding(.vertical, 16)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }
        }
        .buttonStyle(.plain)
        .disabled(model.busy)
    }

    private func pickRow(_ label: String, _ detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(label).font(.text(20)).lineLimit(2)
                MonoLabel(text: detail, size: 11, tracking: 0.12).foregroundStyle(Color.acMuted).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }
        }
        .buttonStyle(.plain)
    }

    private func jamRow(_ s: ChopSession) -> some View {
        let armed = confirmDelete == s.id
        return HStack(spacing: 12) {
            Button { model.open(s.id) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.name).font(.display(24)).tracking(-0.5).lineLimit(2)
                    MonoLabel(text: "\(Format.time(s.duration)) · \(s.bpm) BPM · \(Count.blocks(s.blocks.count)) · \(NotesClock.ago(s.updatedAt))",
                              size: 11, tracking: 0.1)
                        .foregroundStyle(Color.acMuted).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            ActionPill(title: armed ? L("Confirmer") : L("Supprimer"), danger: true, armed: armed) {
                if armed { model.delete(s.id); confirmDelete = nil }
                else {
                    confirmDelete = s.id
                    DispatchQueue.main.asyncAfter(deadline: .now() + 4) { if confirmDelete == s.id { confirmDelete = nil } }
                }
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }
    }
}

/// A plain list in a sheet, to pick a version of Notes or an idea of Rec.
private struct ChopPickSheet<Content: View>: View {
    let title: String
    let done: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    MonoLabel(text: title, size: 12, tracking: 0.16).foregroundStyle(Color.acMuted)
                    Spacer()
                    ActionPill(title: L("Annuler"), action: done)
                }
                content()
            }
            .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 28)
        }
        .foregroundStyle(Color.acInk)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.acChip)
        .presentationCornerRadius(24)
    }
}

// MARK: - Découper

private struct CutPanel: View {
    @EnvironmentObject private var model: ChopModel
    let session: ChopSession

    var body: some View {
        let s = session
        VStack(alignment: .leading, spacing: 28) {
            HStack(alignment: .top, spacing: 12) {
                TextField(L("Nom du jam"), text: Binding(get: { s.name }, set: { model.rename($0) }))
                    .font(.display(28)).tracking(-1)
                    .submitLabel(.done)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ActionPill(title: L("Changer")) { model.close() }
            }

            VStack(spacing: 8) {
                JamWave(session: s, position: model.cutPos, markStart: model.markStart) { model.seek(fraction: $0) }
                    .frame(height: 120)
                BarRuler(session: s).frame(height: 14)
            }

            HStack(spacing: 16) {
                PlayDisc(playing: model.playing, enabled: !model.busy, size: 80) { model.togglePlay() }
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Mesure \(barNumber(s, model.cutBar))")).font(.display(30)).tracking(-1).monospacedDigit()
                    MonoLabel(text: "\(Format.time(model.cutPos)) / \(Format.time(s.duration))\(model.loopBlock.map { " · " + L("boucle \($0)") } ?? "")",
                              size: 11.5, tracking: 0.14)
                        .foregroundStyle(Color.acMuted).monospacedDigit()
                }
                Spacer(minLength: 0)
                RotateButton()
            }

            VStack(spacing: 14) {
                Button { model.mark() } label: {
                    Text(model.markStart == nil ? L("Marquer le début") : L("Marquer la fin"))
                        .font(.display(20, .regular))
                        .foregroundStyle(model.markStart == nil ? Color.black : Color.white)
                        .frame(maxWidth: .infinity).frame(height: 56)
                        .background(model.markStart == nil ? Color.acInk : Color.acCoral, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScale())
                .sensoryFeedback(.impact(weight: .medium), trigger: model.markStart)
                HStack(spacing: 10) {
                    MonoLabel(text: markHelp(s), size: 11, tracking: 0.12)
                        .foregroundStyle(Color.acMuted).multilineTextAlignment(.center)
                    if model.markStart != nil {
                        ActionPill(title: L("Annuler")) { model.cancelMark() }
                    }
                }
                .frame(maxWidth: .infinity)
            }

            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(L("Blocs")).padding(.bottom, 6)
                if s.blocks.isEmpty {
                    EmptyRow(text: L("Aucun bloc. Lancez la lecture, touchez « Marquer le début » au début d’un passage, puis « Marquer la fin »."))
                }
                ForEach(s.blocks.sorted { $0.start < $1.start }) { b in
                    BlockRow(session: s, block: b)
                }
                Text(L("Touchez la lettre pour écouter le bloc en boucle, « + » pour l’ajouter à l’arrangement. Appui long : Trim ou supprimer."))
                    .font(.text(14)).foregroundStyle(Color.acMuted)
                    .padding(.top, 16)
            }
        }
    }

    private func markHelp(_ s: ChopSession) -> String {
        guard let m = model.markStart else { return L("Pendant l’écoute, touchez au début d’un passage") }
        return L("Début mesure \(Int(m.rounded(.down)) + 1) · touchez à la fin du passage")
    }
}

/// Trim: move the start and the end of a block, bar by bar (beat by beat off the grid).
private struct TrimSheet: View {
    @EnvironmentObject private var model: ChopModel
    let blockId: String
    let done: () -> Void

    var body: some View {
        if let s = model.current, let b = s.block(blockId) {
            let step = model.trimStep(s)
            let looping = model.loopBlock == b.id && model.playing
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 12) {
                    Text(b.id).font(.display(18, .medium)).foregroundStyle(Color.black)
                        .frame(width: 36, height: 36)
                        .background(ChopPalette.color(b.id), in: RoundedRectangle(cornerRadius: 9))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Trim")).font(.display(24)).tracking(-0.5)
                        MonoLabel(text: "\(b.name) · \(Format.bars(b.len))", size: 11, tracking: 0.12).foregroundStyle(Color.acMuted)
                    }
                    Spacer()
                    ActionPill(title: L("OK"), primary: true, action: done)
                }
                TrimWave(session: s, block: b, position: model.cutPos)
                    .frame(height: 88)
                edgeRow(L("Début"), bar: b.start,
                        minus: { model.trim(b.id, start: b.start - step) },
                        plus: { model.trim(b.id, start: b.start + step) })
                edgeRow(L("Fin"), bar: b.start + b.len,
                        minus: { model.trim(b.id, end: b.start + b.len - step) },
                        plus: { model.trim(b.id, end: b.start + b.len + step) })
                ActionPill(title: looping ? L("Arrêter") : L("Écouter en boucle")) { model.loop(b.id) }
            }
            .padding(.horizontal, 20).padding(.top, 28).padding(.bottom, 20)
            .foregroundStyle(Color.acInk)
        }
    }

    private func edgeRow(_ title: String, bar: Double, minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            MonoLabel(text: title, size: 12, tracking: 0.14).foregroundStyle(Color.acMuted)
                .frame(width: 64, alignment: .leading)
            Text(L("Mesure \(Lang.decimal(bar + 1, abs(bar - bar.rounded()) < 0.005 ? 0 : 2))"))
                .font(.display(22)).monospacedDigit()
                .frame(maxWidth: .infinity, alignment: .leading)
            stepButton("minus", L("\(title) : plus tôt"), minus)
            stepButton("plus", L("\(title) : plus tard"), plus)
        }
    }

    private func stepButton(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
                .frame(width: 44, height: 44)
                .overlay(Circle().strokeBorder(Color.acLine, lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(label)
    }
}

/// The block and two bars around it, zoomed, with its edges.
private struct TrimWave: View {
    let session: ChopSession
    let block: ChopBlock
    let position: Double

    var body: some View {
        Canvas { ctx, size in
            let s = session, dur = max(s.duration, 0.001)
            let t0 = max(0, s.time(ofBar: block.start - 2)), t1 = min(dur, s.time(ofBar: block.start + block.len + 2))
            guard t1 > t0, !s.peaks.isEmpty else { return }
            let x = { (t: Double) in CGFloat((t - t0) / (t1 - t0)) * size.width }
            let sp = s.span(block)
            let color = ChopPalette.color(block.id)
            ctx.fill(Path(CGRect(x: x(sp.start), y: 0, width: x(sp.start + sp.len) - x(sp.start), height: size.height)),
                     with: .color(color.opacity(0.22)))
            let n = s.peaks.count
            let i0 = max(0, Int(t0 / dur * Double(n))), i1 = min(n, Int((t1 / dur * Double(n)).rounded(.up)))
            if i1 > i0 {
                let bw = size.width / CGFloat(i1 - i0)
                for i in i0..<i1 {
                    let t = (Double(i) + 0.5) / Double(n) * dur
                    let inside = t >= sp.start && t < sp.start + sp.len
                    let a = CGFloat(max(0.03, s.peaks[i])) * (size.height / 2 - 4)
                    ctx.fill(Path(CGRect(x: CGFloat(i - i0) * bw, y: size.height / 2 - a, width: max(0.8, bw - (bw > 3 ? 1 : 0)), height: a * 2)),
                             with: .color(inside ? color : Color(hex: 0x5c5955)))
                }
            }
            for edge in [sp.start, sp.start + sp.len] {
                ctx.fill(Path(CGRect(x: x(edge) - 1, y: 0, width: 2, height: size.height)), with: .color(.white))
            }
            if position >= t0 && position <= t1 {
                ctx.fill(Path(CGRect(x: x(position) - 0.75, y: 0, width: 1.5, height: size.height)), with: .color(Color.acInk.opacity(0.7)))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .accessibilityHidden(true)
    }
}

/// iPhone held sideways in "Découper": the waveform fills the screen, with play and the mark button.
struct ChopLandscape: View {
    @EnvironmentObject private var model: ChopModel

    var body: some View {
        if let s = model.current {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(L("Mesure \(barNumber(s, model.cutBar))")).font(.display(24, .regular)).tracking(-0.5).monospacedDigit()
                    MonoLabel(text: s.name, size: 12, tracking: 0.12).foregroundStyle(Color.acMuted).lineLimit(1)
                    Spacer(minLength: 0)
                    MonoLabel(text: "\(Format.time(model.cutPos)) / \(Format.time(s.duration))\(model.loopBlock.map { " · " + L("boucle \($0)") } ?? "")")
                        .foregroundStyle(Color.acMuted).monospacedDigit()
                    RotateButton(toLandscape: false)
                }
                VStack(spacing: 6) {
                    JamWave(session: s, position: model.cutPos, markStart: model.markStart) { model.seek(fraction: $0) }
                        .frame(maxHeight: .infinity)
                    BarRuler(session: s).frame(height: 14)
                }
                HStack(spacing: 16) {
                    PlayDisc(playing: model.playing, enabled: !model.busy, size: 72) { model.togglePlay() }
                    Button { model.mark() } label: {
                        Text(model.markStart == nil ? L("Marquer le début") : L("Marquer la fin"))
                            .font(.display(20, .regular))
                            .foregroundStyle(model.markStart == nil ? Color.black : Color.white)
                            .frame(maxWidth: .infinity).frame(height: 56)
                            .background(model.markStart == nil ? Color.acInk : Color.acCoral, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressScale())
                    .sensoryFeedback(.impact(weight: .medium), trigger: model.markStart)
                    if model.markStart != nil {
                        ActionPill(title: L("Annuler")) { model.cancelMark() }
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.acBackground.ignoresSafeArea())
            .foregroundStyle(Color.acInk)
        }
    }
}

private struct BlockRow: View {
    @EnvironmentObject private var model: ChopModel
    let session: ChopSession
    let block: ChopBlock
    @State private var trimming = false

    var body: some View {
        let b = block
        let looping = model.loopBlock == b.id && model.playing
        HStack(spacing: 14) {
            Button { model.loop(b.id) } label: {
                Text(b.id).font(.display(20, .medium)).foregroundStyle(Color.black)
                    .frame(width: 44, height: 44)
                    .background(ChopPalette.color(b.id), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white, lineWidth: looping ? 2 : 0).padding(-4))
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(looping ? L("Arrêter la boucle \(b.id)") : L("Écouter \(b.id) en boucle"))

            VStack(alignment: .leading, spacing: 3) {
                TextField(L("Nom du bloc"), text: Binding(get: { b.name }, set: { model.renameBlock(b.id, $0) }))
                    .font(.text(20)).submitLabel(.done)
                MonoLabel(text: L("\(Format.bars(b.len)) · m. \(Int(b.start.rounded(.down)) + 1)–\(Int((b.start + b.len).rounded()))"),
                          size: 11, tracking: 0.12)
                    .foregroundStyle(Color.acMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button { model.add(b.id) } label: {
                Text("+").font(.system(size: 22, weight: .light))
                    .frame(width: 44, height: 44)
                    .overlay(Circle().strokeBorder(Color.acLine, lineWidth: 1.5))
                    .contentShape(Circle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("Ajouter \(b.id) à l’arrangement"))
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }
        .sheet(isPresented: $trimming) {
            TrimSheet(blockId: b.id) { trimming = false }
                .environmentObject(model)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationBackground(Color.acChip)
                .presentationCornerRadius(24)
        }
        .contextMenu {
            Button { trimming = true } label: { Label(L("Trim"), systemImage: "scissors") }
            Button(role: .destructive) { model.deleteBlock(b.id) } label: { Label(L("Supprimer le bloc \(b.id)"), systemImage: "trash") }
        }
    }
}

/// The jam's waveform: blocks tinted in their colour, a line every 8 bars, the playhead in white.
private struct JamWave: View {
    let session: ChopSession
    let position: Double
    let markStart: Double?
    let onSeek: (Double) -> Void

    var body: some View {
        GeometryReader { geo in
            let s = session, w = geo.size.width, h = geo.size.height
            let dur = max(s.duration, 0.001)
            let spans = s.blocks.map { (b: $0, sp: s.span($0)) }
            ZStack(alignment: .topLeading) {
                Canvas { ctx, size in
                    let n = max(1, s.peaks.count), bw = size.width / CGFloat(n)
                    // Block backgrounds
                    for (b, sp) in spans where sp.len > 0 {
                        let x0 = CGFloat(sp.start / dur) * size.width, x1 = CGFloat((sp.start + sp.len) / dur) * size.width
                        ctx.fill(Path(CGRect(x: x0, y: 0, width: x1 - x0, height: size.height)),
                                 with: .color(ChopPalette.color(b.id).opacity(0.25)))
                    }
                    // Bar lines
                    let step = Self.lineStep(s.barCount)
                    var k = 0
                    while k <= s.barCount {
                        let x = CGFloat(s.time(ofBar: Double(k)) / dur) * size.width
                        if x >= 0 && x <= size.width {
                            ctx.fill(Path(CGRect(x: x, y: 0, width: 1, height: size.height)), with: .color(.acLine))
                        }
                        k += step
                    }
                    // Waveform
                    for (i, p) in s.peaks.enumerated() {
                        let t = (Double(i) + 0.5) / Double(n) * dur
                        let owner = spans.first { t >= $0.sp.start && t < $0.sp.start + $0.sp.len }
                        let color: Color = owner.map { ChopPalette.color($0.b.id) }
                            ?? (t < position ? .acInk : Color(hex: 0x5c5955))
                        let a = CGFloat(max(0.03, p)) * (size.height / 2 - 4)
                        ctx.fill(Path(CGRect(x: CGFloat(i) * bw, y: size.height / 2 - a, width: max(0.6, bw), height: a * 2)),
                                 with: .color(color))
                    }
                    // Start of the block being marked
                    if let m = markStart {
                        let x = CGFloat(s.time(ofBar: m) / dur) * size.width
                        var line = Path(); line.move(to: CGPoint(x: x, y: 0)); line.addLine(to: CGPoint(x: x, y: size.height))
                        ctx.stroke(line, with: .color(.white), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                    }
                }
                .contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { e in onSeek(Double(e.location.x / max(w, 1))) })

                Rectangle().fill(Color.white).frame(width: 2, height: h)
                    .offset(x: CGFloat(min(position, dur) / dur) * w - 1)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .accessibilityElement()
        .accessibilityLabel(L("Forme d’onde du jam"))
        .accessibilityValue(L("\(Format.time(position)) sur \(Format.time(session.duration))"))
        .accessibilityAdjustableAction { dir in
            let d = session.barDur * (dir == .increment ? 1 : -1)
            onSeek((position + d) / max(session.duration, 0.001))
        }
    }

    /// A line every 8 bars, fewer on a long jam
    static func lineStep(_ bars: Int) -> Int {
        var step = 8
        while bars / step > 40 { step *= 2 }
        return step
    }
}

/// "M. 1 … 17 … 33": bar numbers under the waveform.
private struct BarRuler: View {
    let session: ChopSession

    var body: some View {
        Canvas { ctx, size in
            let s = session, dur = max(s.duration, 0.001)
            var step = 1
            while s.barCount / step > 6 { step *= 2 }
            var k = 0
            while k < s.barCount {
                let x = CGFloat(s.time(ofBar: Double(k)) / dur) * size.width
                if x >= 0 && x <= size.width - 12 {
                    let text = Text(k == 0 ? "M. 1" : "\(k + 1)").font(.mono(10)).foregroundStyle(Color.acMuted)
                    ctx.draw(text, at: CGPoint(x: x, y: size.height / 2), anchor: .leading)
                }
                k += step
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Arranger

private struct ArrangePanel: View {
    @EnvironmentObject private var model: ChopModel
    @EnvironmentObject private var notes: NotesStore
    @EnvironmentObject private var comparo: ComparoModel
    let session: ChopSession
    @State private var width: CGFloat = 358
    @State private var share: ShareFile?

    var body: some View {
        let s = session
        let tot = s.arrBars
        let playingSlot = model.currentSlot
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    MonoLabel(text: "\(Format.bars(tot)) · \(Format.time(model.arrSeconds))", size: 11, tracking: 0.12)
                    Spacer()
                    MonoLabel(text: L("16 mesures par ligne"), size: 11, tracking: 0.12)
                }
                .foregroundStyle(Color.acMuted)
                if s.arr.isEmpty {
                    EmptyRow(text: L("L’arrangement est vide. Ajoutez des blocs avec les boutons ci-dessous, ou avec « + » dans Découper."))
                } else {
                    FlowLayout(spacing: 4) {
                        ForEach(Array(s.arr.enumerated()), id: \.element.key) { k, item in
                            if let b = s.block(item.block) {
                                chip(b, k, dim: playingSlot != nil && playingSlot != k)
                            }
                        }
                    }
                }
            }
            // The full width, for the 16-bar lines
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { width = g.size.width }
                    .onChange(of: g.size.width) { _, v in width = v }
            })

            if let i = model.selected, i < s.arr.count {
                FlowLayout {
                    ActionPill(title: "←") { model.move(-1) }.accessibilityLabel(L("Déplacer avant"))
                    ActionPill(title: "→") { model.move(1) }.accessibilityLabel(L("Déplacer après"))
                    ActionPill(title: "×2") { model.duplicate() }.accessibilityLabel(L("Dupliquer"))
                    ActionPill(title: L("Retirer"), danger: true, armed: true) { model.removeSelected() }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                MonoLabel(text: model.selected == nil ? L("Ajouter à la fin") : L("Ajouter après le bloc choisi"), size: 11, tracking: 0.14)
                    .foregroundStyle(Color.acMuted)
                if s.blocks.isEmpty {
                    Text(L("Marquez d’abord des blocs dans Découper.")).font(.text(15)).foregroundStyle(Color.acMuted)
                }
                FlowLayout {
                    ForEach(s.blocks) { b in
                        Button { model.add(b.id) } label: {
                            Text("+ \(b.id)").font(.system(size: 15, weight: .medium)).foregroundStyle(Color.black)
                                .padding(.horizontal, 14).frame(minWidth: 44).frame(height: 44)
                                .background(ChopPalette.color(b.id), in: Capsule())
                        }
                        .buttonStyle(PressScale())
                        .accessibilityLabel(L("Ajouter \(b.id), \(b.name)"))
                    }
                }
            }

            HStack(spacing: 16) {
                PlayDisc(playing: model.playing, enabled: !s.arr.isEmpty && !model.busy, size: 80) { model.togglePlay() }
                VStack(alignment: .leading, spacing: 2) {
                    let bar = s.barDur > 0 ? model.arrPos / s.barDur : 0
                    Text(L("Mesure \(min(Int(tot.rounded(.up)), Int(bar.rounded(.down)) + 1)) / \(Int(tot.rounded(.up)))"))
                        .font(.display(30)).tracking(-1).monospacedDigit()
                    MonoLabel(text: "\(Format.time(model.arrPos)) / \(Format.time(model.arrSeconds))\(s.loop ? " · " + L("en boucle") : "")",
                              size: 11.5, tracking: 0.14)
                        .foregroundStyle(Color.acMuted).monospacedDigit()
                }
                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(L("Exporter"))
                FlowLayout {
                    ActionPill(title: L("Nouvelle version dans Notes"), primary: true) {
                        Task { await model.exportToNotes(notes) }
                    }
                    ActionPill(title: L("Mettre en B dans Comparo")) {
                        Task { await model.exportToComparo(comparo) }
                    }
                    ActionPill(title: L("Partager le WAV")) {
                        Task { if let u = await model.renderArrangement() { share = ShareFile(url: u) } }
                    }
                }
                .disabled(s.arr.isEmpty || model.busy)
                .opacity(s.arr.isEmpty ? 0.4 : 1)
                if !model.notice.isEmpty {
                    Text(model.notice).font(.text(14)).foregroundStyle(Color.acMint)
                }
            }
        }
        .sheet(item: $share) { f in ShareSheet(items: [f.url]) }
    }

    /// One slot: as wide as its length on a 16-bar line.
    private func chip(_ b: ChopBlock, _ k: Int, dim: Bool) -> some View {
        let frac = min(1, max(b.len / 16, 0))
        let w = max(44, width * frac - 4 * (1 - frac))
        let sel = model.selected == k
        return Button { model.select(k) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(b.id).font(.system(size: 18, weight: .medium))
                Spacer(minLength: 0)
                MonoLabel(text: "\(b.name) · \(Format.bars(b.len))", size: 10, tracking: 0.1).lineLimit(1)
            }
            .foregroundStyle(Color.black)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .frame(width: w, height: 64, alignment: .leading)
            .background(ChopPalette.color(b.id), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white, lineWidth: sel ? 2 : 0).padding(-3))
            .opacity(dim ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(b.id), \(b.name), \(Format.bars(b.len))")
        .accessibilityAddTraits(sel ? .isSelected : [])
    }
}

// MARK: - Settings (the ⋯ button)

private struct ChopSettingsButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.acInk)
                .frame(width: 44, height: 44)
                .overlay(Circle().strokeBorder(Color.acLine, lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(L("Réglages de Chop"))
    }
}

private struct ChopSettingsSheet: View {
    @EnvironmentObject private var model: ChopModel
    let done: () -> Void

    var body: some View {
        ScrollView {
            if let s = model.current {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        MonoLabel(text: L("Réglages de Chop"), size: 12, tracking: 0.16).foregroundStyle(Color.acMuted)
                        Spacer()
                        ActionPill(title: "OK", action: done)
                    }
                    .padding(.bottom, 4)

                    HStack(spacing: 10) {
                        Text("Tempo").font(.text(20)).frame(maxWidth: .infinity, alignment: .leading)
                        round("−", L("Ralentir")) { model.setBpm(s.bpm - 1) }
                        Text("\(s.bpm)").font(.display(24)).monospacedDigit().frame(minWidth: 44)
                        round("+", L("Accélérer")) { model.setBpm(s.bpm + 1) }
                        ActionPill(title: "Tap") { model.tap() }.accessibilityLabel(L("Taper le tempo"))
                    }
                    .padding(.vertical, 14)
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }

                    HStack(spacing: 10) {
                        Text(L("Premier temps")).font(.text(20)).frame(maxWidth: .infinity, alignment: .leading)
                        round("‹", L("Plus tôt")) { model.nudgeOffset(-0.01) }
                        MonoLabel(text: Lang.decimal(s.offset, 2) + " s", size: 13, tracking: 0.1)
                            .frame(minWidth: 64)
                        round("›", L("Plus tard")) { model.nudgeOffset(0.01) }
                        ActionPill(title: L("Ici")) { model.offsetHere() }
                            .accessibilityLabel(L("Le premier temps est à la tête de lecture"))
                    }
                    .padding(.vertical, 14)
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }

                    OptionRow(label: L("Caler sur les mesures"), selected: s.grid, action: { model.setGrid(!s.grid) }) { OnOff(on: s.grid) }
                    OptionRow(label: L("Clic"), selected: s.click, action: { model.setClick(!s.click) }) { OnOff(on: s.click) }
                    OptionRow(label: L("Lecture en boucle"), selected: s.loop, action: { model.setLoop(!s.loop) }) { OnOff(on: s.loop) }

                    Text(L("Le premier temps décale la grille pour qu’elle tombe sur le 1 du jam : « Ici » le place à la tête de lecture. Sans « Caler sur les mesures », les coupes se font là où vous touchez. La boucle vaut pour l’arrangement."))
                        .font(.text(14)).foregroundStyle(Color.acMuted)
                        .padding(.top, 14)
                }
                .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 28)
            }
        }
        .foregroundStyle(Color.acInk)
    }

    private func round(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(symbol).font(.system(size: 20, weight: .light))
                .frame(width: 40, height: 40)
                .overlay(Circle().strokeBorder(Color.acLine, lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(PressScale())
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }
}

/// Cream square with two black bars of different heights (Chop: a jam cut into blocks).
struct ChopLogo: View {
    var body: some View {
        ZStack {
            Rectangle().fill(Color.acInk)
            HStack(spacing: 3) {
                Rectangle().fill(Color.acBackground).frame(width: 7, height: 16)
                Rectangle().fill(Color.acBackground).frame(width: 7, height: 10)
            }
        }
        .frame(width: 30, height: 30)
        .accessibilityHidden(true)
    }
}
