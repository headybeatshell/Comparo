import SwiftUI
import UniformTypeIdentifiers

/// Chop: import a jam, cut it into blocks (Découper), put the blocks in order (Arranger), export.
struct ChopView: View {
    @EnvironmentObject private var model: ChopModel
    @EnvironmentObject private var pro: ProStore
    @State private var settings = false

    var body: some View {
        ScrollView {
            VStack(spacing: 44) {   // same as Notes: the second row of pills sits at the same height
                AppHeader()
                if let s = model.current {
                    VStack(alignment: .leading, spacing: 32) {
                        HStack(spacing: 8) {
                            PillButton(title: L("Découper"), selected: model.mode == .cut) {
                                withAnimation(.easeOut(duration: 0.15)) { model.mode = .cut }
                            }
                            PillButton(title: L("Arranger"), selected: model.mode == .arrange) {
                                guard pro.require(.chop) else { return }
                                withAnimation(.easeOut(duration: 0.15)) { model.mode = .arrange }
                            }
                            .overlay(alignment: .topTrailing) { ProBadge().offset(x: 10, y: -10) }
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
        .onChange(of: pro.isPro, initial: true) { _, on in if !on && model.mode == .arrange { model.mode = .cut } }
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
    @EnvironmentObject private var pro: ProStore
    let session: ChopSession
    @State private var swipedBlock: String?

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
                if let m = model.markStart {
                    HStack(spacing: 10) {
                        MonoLabel(text: L("Début mesure \(Int(m.rounded(.down)) + 1)"), size: 11, tracking: 0.12)
                            .foregroundStyle(Color.acMuted)
                        ActionPill(title: L("Annuler")) { model.cancelMark() }
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(L("Blocs")).padding(.bottom, 6)
                if s.blocks.isEmpty {
                    EmptyRow(text: L("Aucun bloc pour l’instant."))
                }
                ForEach(s.blocks.sorted { $0.start < $1.start }) { b in
                    SwipeToDelete(id: b.id, open: $swipedBlock) {
                        withAnimation(.easeOut(duration: 0.25)) { model.deleteBlock(b.id) }
                    } content: {
                        BlockRow(session: s, block: b).background(Color.black)
                    }
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }
                }
                if s.blocks.count >= 2 {
                    ProBanner(feature: .chop, title: L("Assemblez vos blocs"),
                              text: L("Avec Pro, placez vos blocs dans l’ordre et exportez le morceau en WAV."))
                        .padding(.top, 20)
                }
            }
        }
    }
}

/// Trim, with the finger: drag the two handles on a zoomed waveform. Free: never snapped to the grid.
/// Pinch to zoom, drag the waveform to move along the jam.
private struct TrimSheet: View {
    @EnvironmentObject private var model: ChopModel
    let blockId: String
    let done: () -> Void

    @State private var win: ClosedRange<Double>?
    @State private var detail: (t0: Double, t1: Double, peaks: [Double])?
    @State private var liveStart: Double?
    @State private var liveEnd: Double?
    @State private var originA: Double?
    @State private var originE: Double?
    @State private var panFrom: ClosedRange<Double>?
    @State private var zoomFrom: ClosedRange<Double>?

    var body: some View {
        if let s = model.current, let b = s.block(blockId) {
            let sp = s.span(b)
            let a = liveStart ?? sp.start, e = liveEnd ?? (sp.start + sp.len)
            let w = win ?? Self.fit(a, e, s.duration)
            let looping = model.loopBlock == b.id && model.playing
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 12) {
                    Text(b.id).font(.display(18, .medium)).foregroundStyle(Color.black)
                        .frame(width: 36, height: 36)
                        .background(ChopPalette.color(b.id), in: RoundedRectangle(cornerRadius: 9))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Trim")).font(.display(24)).tracking(-0.5)
                        MonoLabel(text: "\(b.name) · \(Self.clock(e - a))", size: 11, tracking: 0.12).foregroundStyle(Color.acMuted)
                    }
                    Spacer()
                    ActionPill(title: L("OK"), primary: true, action: done)
                }

                GeometryReader { geo in
                    let width = max(geo.size.width, 1), h = geo.size.height
                    let x = { (t: Double) in CGFloat((t - w.lowerBound) / (w.upperBound - w.lowerBound)) * width }
                    let time = { (px: CGFloat) in w.lowerBound + Double(px / width) * (w.upperBound - w.lowerBound) }
                    ZStack(alignment: .topLeading) {
                        wave(s, w: w, a: a, e: e, color: ChopPalette.color(b.id))
                            .contentShape(Rectangle())
                            .gesture(pan(w, s.duration, width))
                            .simultaneousGesture(zoom(w, s.duration))
                        handle(x: x(a), h: h)
                            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                                if originA == nil { originA = a }
                                liveStart = min(max(0, time(x(originA ?? a) + v.translation.width)), e - 0.05)
                            }.onEnded { _ in commit(a: liveStart ?? a, e: e) })
                            .accessibilityLabel(L("Début du bloc"))
                        handle(x: x(e), h: h)
                            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                                if originE == nil { originE = e }
                                liveEnd = max(min(s.duration, time(x(originE ?? e) + v.translation.width)), a + 0.05)
                            }.onEnded { _ in commit(a: a, e: liveEnd ?? e) })
                            .accessibilityLabel(L("Fin du bloc"))
                    }
                }
                .frame(height: 220)
                .clipped()

                HStack {
                    edgeLabel(L("Début"), a)
                    Spacer()
                    edgeLabel(L("Fin"), e)
                }
                HStack(spacing: 10) {
                    ActionPill(title: looping ? L("Arrêter") : L("Écouter en boucle")) { model.loop(b.id) }
                    ActionPill(title: L("Recadrer")) { withAnimation(.easeOut(duration: 0.2)) { win = Self.fit(a, e, s.duration) } }
                }
                MonoLabel(text: L("Glissez les poignées · pincez pour zoomer"), size: 11, tracking: 0.12)
                    .foregroundStyle(Color.acMuted)
            }
            .padding(.horizontal, 20).padding(.top, 28).padding(.bottom, 20)
            .foregroundStyle(Color.acInk)
            .task(id: "\(Int(w.lowerBound * 100))-\(Int(w.upperBound * 100))") { await loadDetail(s, w) }
            .onDisappear { liveStart = nil; liveEnd = nil }
        }
    }

    private func commit(a: Double, e: Double) {
        model.trim(blockId, startTime: a, endTime: e)
        liveStart = nil; liveEnd = nil; originA = nil; originE = nil
    }

    /// The block with a margin on each side.
    static func fit(_ a: Double, _ e: Double, _ dur: Double) -> ClosedRange<Double> {
        let pad = max(0.4, (e - a) * 0.15)
        let lo = max(0, a - pad), hi = min(dur, e + pad)
        return lo...max(hi, lo + 0.1)
    }

    private func pan(_ w: ClosedRange<Double>, _ dur: Double, _ width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8).onChanged { v in
            let from = panFrom ?? w
            if panFrom == nil { panFrom = w }
            let span = from.upperBound - from.lowerBound
            var lo = from.lowerBound - Double(v.translation.width / width) * span
            lo = min(max(0, lo), max(0, dur - span))
            win = lo...(lo + span)
        }.onEnded { _ in panFrom = nil }
    }

    private func zoom(_ w: ClosedRange<Double>, _ dur: Double) -> some Gesture {
        MagnifyGesture().onChanged { v in
            let from = zoomFrom ?? w
            if zoomFrom == nil { zoomFrom = w }
            let center = (from.lowerBound + from.upperBound) / 2
            let span = min(dur, max(0.2, (from.upperBound - from.lowerBound) / max(0.05, v.magnification)))
            let lo = min(max(0, center - span / 2), max(0, dur - span))
            win = lo...(lo + span)
        }.onEnded { _ in zoomFrom = nil }
    }

    /// Detailed peaks around the window (computed a moment after the window stops moving).
    private func loadDetail(_ s: ChopSession, _ w: ClosedRange<Double>) async {
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled, let url = model.audioURL(s) else { return }
        let span = w.upperBound - w.lowerBound
        let t0 = max(0, w.lowerBound - span), t1 = min(s.duration, w.upperBound + span)
        let p = await Task.detached(priority: .userInitiated) { ChopModel.peaks(url, from: t0, to: t1, bins: 1800) }.value
        guard !Task.isCancelled, !p.isEmpty else { return }
        detail = (t0, t1, p)
    }

    private func wave(_ s: ChopSession, w: ClosedRange<Double>, a: Double, e: Double, color: Color) -> some View {
        let pos = model.cutPos, det = detail
        return Canvas { ctx, size in
            let span = w.upperBound - w.lowerBound, dur = max(s.duration, 0.001)
            let x = { (t: Double) in CGFloat((t - w.lowerBound) / span) * size.width }
            ctx.fill(Path(CGRect(x: x(a), y: 0, width: x(e) - x(a), height: size.height)), with: .color(color.opacity(0.2)))
            let col: CGFloat = 2
            var px: CGFloat = 0
            while px < size.width {
                let t = w.lowerBound + Double((px + col / 2) / size.width) * span
                var p = 0.0
                if let d = det, t >= d.t0, t < d.t1, !d.peaks.isEmpty {
                    // max over the bins this column covers
                    let per = Double(d.peaks.count) / (d.t1 - d.t0)
                    let i0 = Int((t - d.t0 - span * Double(col / size.width) / 2) * per)
                    let i1 = Int((t - d.t0 + span * Double(col / size.width) / 2) * per)
                    for i in max(0, i0)...min(d.peaks.count - 1, max(i0, i1)) { p = max(p, d.peaks[i]) }
                } else if !s.peaks.isEmpty {
                    p = s.peaks[min(s.peaks.count - 1, max(0, Int(t / dur * Double(s.peaks.count))))]
                }
                let amp = CGFloat(max(0.02, p)) * (size.height / 2 - 6)
                let inside = t >= a && t < e
                ctx.fill(Path(CGRect(x: px, y: size.height / 2 - amp, width: col - 0.5, height: amp * 2)),
                         with: .color(inside ? color : Color(hex: 0x5c5955)))
                px += col
            }
            if pos >= w.lowerBound && pos <= w.upperBound {
                ctx.fill(Path(CGRect(x: x(pos) - 0.75, y: 0, width: 1.5, height: size.height)), with: .color(Color.acInk.opacity(0.8)))
            }
        }
        .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
    }

    /// White line with a knob at the top and the bottom; 44 pt wide to grab.
    private func handle(x: CGFloat, h: CGFloat) -> some View {
        ZStack {
            Rectangle().fill(Color.white).frame(width: 2, height: h)
            VStack {
                Capsule().fill(Color.white).frame(width: 14, height: 26)
                Spacer()
                Capsule().fill(Color.white).frame(width: 14, height: 26)
            }
        }
        .frame(width: 44, height: h)
        .contentShape(Rectangle())
        .offset(x: x - 22)
    }

    private func edgeLabel(_ title: String, _ t: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            MonoLabel(text: title, size: 11, tracking: 0.14).foregroundStyle(Color.acMuted)
            Text(Self.clock(t)).font(.display(22)).monospacedDigit()
        }
    }

    /// "1:42,35" (French) or "1:42.35"
    static func clock(_ t: Double) -> String {
        let m = Int(max(0, t)) / 60
        let sec = max(0, t) - Double(m * 60)
        let txt = String(format: "%d:%05.2f", m, sec)
        return Lang.isFrench ? txt.replacingOccurrences(of: ".", with: ",") : txt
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
    @EnvironmentObject private var pro: ProStore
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

            Button { if pro.require(.chop) { model.add(b.id) } } label: {
                Text("+").font(.system(size: 22, weight: .light))
                    .frame(width: 44, height: 44)
                    .overlay(Circle().strokeBorder(Color.acLine, lineWidth: 1.5))
                    .contentShape(Circle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("Ajouter \(b.id) à l’arrangement"))
        }
        .padding(.vertical, 14)
        .sheet(isPresented: $trimming) {
            TrimSheet(blockId: b.id) { trimming = false }
                .environmentObject(model)
                .presentationDetents([.large])
                .interactiveDismissDisabled()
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
    @State private var renaming: ChopBlock?
    @State private var newName = ""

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
                    EmptyRow(text: L("L’arrangement est vide."))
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
        .alert(L("Renommer le bloc"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(L("Nom du bloc"), text: $newName)
            Button(L("Annuler"), role: .cancel) { renaming = nil }
            Button(L("OK")) {
                if let b = renaming { model.renameBlock(b.id, newName) }
                renaming = nil
            }
        }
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
            // Playback: the played part darkens, a white line marks the playhead
            .overlay(alignment: .leading) {
                if let p = model.slotProgress(k) {
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Color.black.opacity(0.22)).frame(width: w * p)
                        Rectangle().fill(Color.white).frame(width: 2).offset(x: max(0, w * p - 1))
                    }
                    .frame(width: w, height: 64, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .allowsHitTesting(false)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white, lineWidth: sel ? 2 : 0).padding(-3))
            .opacity(dim ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { newName = b.name; renaming = b } label: { Label(L("Renommer"), systemImage: "pencil") }
        }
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
