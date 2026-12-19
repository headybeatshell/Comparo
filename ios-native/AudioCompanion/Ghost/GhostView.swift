import SwiftUI
import UniformTypeIdentifiers

struct GhostView: View {
    @EnvironmentObject private var model: GhostModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var picking: Side?
    @State private var showPicker = false
    private var compact: Bool { sizeClass == .compact }

    var body: some View {
        ScrollView {
            VStack(spacing: 44) {
                AppHeader()
                Banner(text: model.bannerText)
                slots
                player
                if let r = model.result {
                    spectrumCard(r)
                    heatCard(r)
                    zones(r)
                }
                Text(L("L’analyse se fait sur l’appareil. Rien n’est envoyé sur Internet."))
                    .font(.text(15)).foregroundStyle(Color.acMuted).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16)
            .padding(.top, 24).padding(.bottom, 48)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 0).background(Color.acBackground) }
        .background(Color.acBackground.ignoresSafeArea())
        .foregroundStyle(Color.acInk)
        .fileImporter(isPresented: $showPicker, allowedContentTypes: [.audio], allowsMultipleSelection: true) { r in
            guard case .success(let urls) = r, !urls.isEmpty else { return }
            if urls.count >= 2 { model.load(.A, urls[0]); model.load(.B, urls[1]) }
            else if let s = picking { model.load(s, urls[0]) }
            else { model.loadNext(urls[0]) }
        }
    }

    // MARK: - Sections

    @ViewBuilder private var slots: some View {
        let layout = compact ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        layout {
            ForEach(Side.allCases) { side in
                let s = model.slot(side)
                let audible = s.loaded && (model.solo == .both || (model.solo == .a) == (side == .A))
                StemCard(side: side, slot: s, audible: audible, example: side == .A ? L("ex : kick, voix") : L("ex : basse, guitare")) {
                    picking = side; showPicker = true
                }
            }
        }
    }

    private var player: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                MiniDisc(playing: model.playing, enabled: model.anyLoaded) { model.togglePlay() }
                    .keyboardShortcut(.space, modifiers: [])
                MonoLabel(text: "\(Format.time(model.position)) / \(Format.time(model.duration))")
                    .foregroundStyle(Color.acMuted).monospacedDigit()
            }
            FlowLayout {
                ForEach(GhostSolo.allCases) { s in
                    PillButton(title: s.label, selected: model.solo == s) { model.setSolo(s) }
                        .disabled(s == .a && !model.slot(.A).loaded || s == .b && !model.slot(.B).loaded)
                }
                if let z = model.zone {
                    ActionPill(title: L("Zone \(GhostAnalysis.range(z.lo, z.hi)) ×")) { model.listen(nil) }
                }
            }
            Text(model.hint).font(.text(14)).foregroundStyle(Color.acMuted)
        }
        .padding(.horizontal, 20).padding(.vertical, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.acChip, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.acLine))
    }

    private func card<Content: View>(_ title: String, legend: some View, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.display(26, .regular)).tracking(-0.5)
            legend
            content().padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20).padding(.vertical, 22)
        .background(Color.acChip, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.acLine))
    }

    private func spectrumCard(_ r: GhostResult) -> some View {
        card(L("Spectre moyen"), legend: FlowLayout(spacing: 12) {
            LegendItem(color: .acInk, text: label(.A))
            LegendItem(color: .acMint, text: label(.B))
            LegendItem(color: .acCoral, text: L("Masquage"), square: true)
        }) {
            SpectrumChart(result: r, selected: model.zone?.id).frame(height: 240)
        }
    }

    private func heatCard(_ r: GhostResult) -> some View {
        card(L("Dans le temps"), legend: MonoLabel(text: L("Touchez pour vous placer"), size: 11, tracking: 0.1).foregroundStyle(Color.acMuted)) {
            HeatChart(result: r, image: model.heatmap, duration: model.duration, position: model.position) { t in
                model.seek(to: t)
            }
            .frame(height: 220)
        }
    }

    private func zones(_ r: GhostResult) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(L("Zones de conflit")).padding(.bottom, 8)
            if r.zones.isEmpty {
                Text(L("Les deux stems occupent des zones de fréquences différentes, ou l’un est nettement plus fort que l’autre partout où ils se croisent."))
                    .font(.text(17)).foregroundStyle(Color.acMuted).padding(.vertical, 22)
            }
            let top = r.zones.first?.score ?? 1
            ForEach(r.zones) { z in
                let on = model.zone?.id == z.id
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            (Text(GhostAnalysis.range(z.lo, z.hi)).fontWeight(.regular) + Text(" · \(GhostAnalysis.regionLabel(z.center))"))
                                .font(.display(24)).tracking(-0.5)
                                .foregroundStyle(on ? Color.acMint : Color.acInk)
                            MonoLabel(text: GhostAnalysis.stats(z), size: 11.5, tracking: 0.1).foregroundStyle(Color.acMuted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        PillButton(title: on ? L("Arrêter") : L("Écouter"), selected: on) { model.listen(on ? nil : z) }
                    }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.acLine)
                            Capsule().fill(Color.acCoral).frame(width: max(4, g.size.width * z.score / top))
                        }
                    }
                    .frame(height: 4)
                    Text(GhostAnalysis.advice(z)).font(.text(15)).foregroundStyle(Color.acMuted)
                }
                .padding(.vertical, 18)
                .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }
            }
        }
    }

    private func label(_ s: Side) -> String {
        guard let n = model.slot(s).name, model.slot(s).loaded else { return s.rawValue }
        let short = (n as NSString).deletingPathExtension
        return "\(s.rawValue) (\(short.prefix(24)))"
    }
}

private struct LegendItem: View {
    let color: Color
    let text: String
    var square = false
    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(color).opacity(square ? 0.8 : 1)
                .frame(width: square ? 10 : 14, height: square ? 10 : 3)
            MonoLabel(text: text, size: 11, tracking: 0.1).foregroundStyle(Color.acMuted).lineLimit(1)
        }
    }
}

private struct StemCard: View {
    let side: Side
    let slot: TrackSlot
    let audible: Bool
    let example: String
    let pick: () -> Void

    var body: some View {
        Button(action: pick) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    MonoLabel(text: "Stem \(side.rawValue)").foregroundStyle(audible ? Color.acCardMuted : Color.acMuted)
                    Spacer()
                    if slot.loaded {
                        MonoLabel(text: L("Changer"), size: 11, tracking: 0.14)
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .overlay(Capsule().strokeBorder(lineWidth: 1)).opacity(0.7)
                    }
                }
                Text(slot.name ?? L("Choisir un stem"))
                    .font(.display(24, .regular))
                    .foregroundStyle(slot.loaded || slot.loading ? (audible ? Color.acCardInk : Color.acInk) : Color.acMuted)
                    .lineLimit(3)
                MonoLabel(text: meta, size: 11.5, tracking: 0.12).foregroundStyle(audible ? Color.acCardMuted : Color.acMuted)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 22)
            .foregroundStyle(audible ? Color.acCardInk : Color.acInk)
            .background(audible ? Color.acCard : Color.acChip, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(audible ? Color.acCard : Color.acLine))
            .contentShape(RoundedRectangle(cornerRadius: 24))
            .animation(.easeOut(duration: 0.2), value: audible)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(L("Stem \(side.rawValue), \(slot.name ?? L("vide"))"))
    }

    private var meta: String {
        if slot.loading { return L("Chargement…") }
        if let e = slot.error { return e }
        if let a = slot.audio {
            return "\(Format.khz(a.info.sampleRate)) · \(a.info.channels == 1 ? "mono" : L("stéréo")) · \(Format.time(a.info.duration))"
        }
        return example
    }
}

/// Small round play button (green, flat coral while playing).
private struct MiniDisc: View {
    let playing: Bool
    let enabled: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(playing ? L("Pause") : L("Lecture"))
                .font(.display(15, .regular)).foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background {
                    if playing { Circle().fill(Color.acCoral) }
                    else { Circle().fill(RadialGradient(colors: [.acGreen, .acGreen, .acGreenHi], center: .center, startRadius: 0, endRadius: 36)) }
                }
                .shadow(color: Color.acGreen.opacity(enabled && !playing ? 0.3 : 0), radius: 18)
        }
        .buttonStyle(PressScale())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
    }
}

// MARK: - Charts

private let fMin = 25.0, fMax = 18000.0
private func xOf(_ f: Double, _ w: CGFloat) -> CGFloat { CGFloat(log(f / fMin) / log(fMax / fMin)) * w }

/// Average spectrum of A (cream) and B (mint), conflict zones in coral.
private struct SpectrumChart: View {
    let result: GhostResult
    let selected: Int?

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height - 22
            let top = max(result.avgA.max() ?? 0, result.avgB.max() ?? 0) + 3, range = 60.0
            func yOf(_ db: Double) -> CGFloat { CGFloat(min(1, max(0, (top - db) / range))) * h }
            for f in [50.0, 100, 200, 500, 1000, 2000, 5000, 10000] {
                let x = xOf(f, w)
                ctx.fill(Path(CGRect(x: x, y: 0, width: 1, height: h)), with: .color(.acLine))
                let t = Text(f >= 1000 ? "\(Int(f / 1000))k" : "\(Int(f))").font(.mono(10)).foregroundColor(.acMuted)
                ctx.draw(t, at: CGPoint(x: x, y: h + 12))
            }
            let topS = result.zones.first?.score ?? 1
            for z in result.zones {
                let x0 = xOf(z.lo, w), x1 = xOf(z.hi, w)
                let r = CGRect(x: x0, y: 0, width: x1 - x0, height: h)
                ctx.fill(Path(r), with: .color(Color.acCoral.opacity(0.18 + 0.4 * z.score / topS)))
                if z.id == selected { ctx.stroke(Path(r.insetBy(dx: 0.75, dy: 0.75)), with: .color(.acCoralHi), lineWidth: 1.5) }
            }
            func curve(_ arr: [Double], _ color: Color) {
                var p = Path()
                for (k, f) in result.centers.enumerated() {
                    let pt = CGPoint(x: xOf(f, w), y: yOf(arr[k]))
                    if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            }
            curve(result.avgA, .acInk)
            curve(result.avgB, .acMint)
        }
        .accessibilityLabel(L("Spectre moyen de A et B, avec les zones de masquage"))
    }
}

/// Where and when the stems mask each other (time across, frequency up). Tap to move the playhead.
private struct HeatChart: View {
    let result: GhostResult
    let image: CGImage?
    let duration: Double
    let position: Double
    let onSeek: (Double) -> Void

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height - 22
            let d = max(duration, 0.001)
            let span = min(1, Double(result.frames * result.hop + result.n) / result.sampleRate / d)
            ZStack(alignment: .topLeading) {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .interpolation(.medium)
                        .frame(width: w * CGFloat(span), height: h)
                }
                Canvas { ctx, size in
                    let c0 = result.centers.first ?? 31.5, c1 = result.centers.last ?? 16000
                    for f in [100.0, 1000, 10000] {
                        let y = h - CGFloat(log(f / c0) / log(c1 / c0)) * h
                        guard y >= 0 && y <= h else { continue }
                        ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.acLine))
                        ctx.draw(Text(f >= 1000 ? "\(Int(f / 1000)) kHz" : "\(Int(f)) Hz").font(.mono(10)).foregroundColor(.acMuted),
                                 at: CGPoint(x: 4, y: y - 4), anchor: .bottomLeading)
                    }
                    for p in [0.0, 0.25, 0.5, 0.75, 1] {
                        let anchor: UnitPoint = p == 0 ? .leading : p == 1 ? .trailing : .center
                        ctx.draw(Text(Format.time(d * p)).font(.mono(10)).foregroundColor(.acMuted),
                                 at: CGPoint(x: size.width * p, y: h + 12), anchor: anchor)
                    }
                }
                .allowsHitTesting(false)
                Rectangle().fill(Color.white).frame(width: 1.5, height: h)
                    .offset(x: CGFloat(min(1, position / d)) * w)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { e in onSeek(Double(e.location.x / max(w, 1)) * d) })
        }
        .accessibilityLabel(L("Masquage dans le temps. Touchez pour vous placer."))
    }
}
