import AVFoundation
import SwiftUI

enum GhostSolo: String, CaseIterable, Identifiable {
    case both, a, b
    var id: String { rawValue }
    var label: String { self == .both ? "A + B" : self == .a ? L("A seul") : L("B seul") }
}

@MainActor
final class GhostModel: ObservableObject {
    @Published private(set) var slots: [Side: TrackSlot] = [.A: TrackSlot(), .B: TrackSlot()]
    @Published private(set) var result: GhostResult?
    @Published private(set) var heatmap: CGImage?
    @Published private(set) var progress: Double?
    @Published private(set) var failed = false
    @Published private(set) var solo: GhostSolo = .both
    @Published private(set) var zone: GhostZone?
    @Published private(set) var playing = false
    @Published private(set) var position: Double = 0
    @Published private(set) var duration: Double = 0

    private let engine = PlaybackEngine()
    private var playbackB: AVAudioPCMBuffer?
    private var timer: Timer?
    private var loadToken: [Side: UUID] = [:]
    private var job = UUID()

    init() {
        engine.onStop = { [weak self] in MainActor.assumeIsolated { self?.stopped() } }
    }

    func slot(_ s: Side) -> TrackSlot { slots[s] ?? TrackSlot() }
    var anyLoaded: Bool { slot(.A).loaded || slot(.B).loaded }

    /// "1 zone de masquage · la plus marquée vers 56 Hz"
    var bannerText: String {
        let a = slot(.A).loaded, b = slot(.B).loaded
        if !a && !b { return L("Chargez deux stems · A et B") }
        if !(a && b) { return L("Ajoutez le stem \(a ? "B" : "A")") }
        if failed { return L("L’analyse a échoué. Essayez avec des fichiers WAV.") }
        if let p = progress { return L("Analyse des fréquences… \(GhostAnalysis.percent(p))") }
        guard let r = result else { return L("Analyse des fréquences…") }
        if let z = r.zones.first {
            let zones = L("\(r.zones.count) zones de masquage")
            return L("\(zones) · la plus marquée vers \(GhostAnalysis.freq(z.center))")
        }
        return L("Aucun masquage marqué entre A et B")
    }

    var hint: String {
        if let a = slot(.A).audio, let b = slot(.B).audio, abs(a.info.duration - b.info.duration) > 1 {
            return L("Les deux stems n’ont pas la même durée (écart de \(Format.time(abs(a.info.duration - b.info.duration)))). Vérifiez qu’ils démarrent au même moment, sinon les zones détectées seront fausses.")
        }
        return L("Les deux stems doivent démarrer au même moment, comme des pistes exportées de la même session.")
    }

    // MARK: - Loading

    func loadNext(_ url: URL) {
        load(!slot(.A).loaded ? .A : .B, url)
    }

    func load(_ side: Side, _ url: URL) {
        let was = playing
        if playing { pause() }
        let token = UUID()
        loadToken[side] = token
        var s = slot(side); s.name = url.lastPathComponent; s.loading = true; s.error = nil; slots[side] = s
        Task.detached(priority: .userInitiated) {
            let r = Result { try AudioFileLoader.load(url) }
            await MainActor.run {
                guard self.loadToken[side] == token else { return }
                var s = self.slot(side)
                s.loading = false
                switch r {
                case .success(let audio): s.audio = audio
                case .failure(let e): s.audio = nil; s.error = (e as? LocalizedError)?.errorDescription ?? L("Fichier illisible")
                }
                self.slots[side] = s
                self.result = nil; self.heatmap = nil; self.zone = nil; self.failed = false
                self.rebuild(thenPlay: was)
            }
        }
    }

    /// Playback at A's rate; B converted if needed. Analysis once both are there.
    private func rebuild(thenPlay: Bool) {
        let a = slot(.A).audio, b = slot(.B).audio
        guard let rate = a?.sampleRate ?? b?.sampleRate else {
            engine.setTracks(a: nil, b: nil); duration = 0; position = 0; return
        }
        engine.configure(rate: rate)
        applyLevels()
        applyZone()
        let id = UUID()
        job = id
        if a != nil && b != nil { progress = 0 }
        Task.detached(priority: .userInitiated) {
            var bBuf = b?.buffer
            if let b, b.sampleRate != rate { bBuf = AudioFileLoader.resample(b.buffer, to: rate) }
            await MainActor.run {
                guard self.job == id else { return }
                self.engine.setTracks(a: a?.buffer, b: bBuf)
                self.duration = self.engine.duration
                self.position = self.engine.position
                if thenPlay { self.play() }
            }
            guard let a, let bBuf else { return }
            let monoA = GhostModel.mono(a.buffer), monoB = GhostModel.mono(bBuf)
            var last = 0.0
            let r = GhostAnalysis.run(a: monoA, b: monoB, sampleRate: rate) { p in
                guard p - last >= 0.02 || p >= 1 else { return }
                last = p
                Task { @MainActor in if self.job == id { self.progress = p } }
            }
            let img = GhostModel.heatImage(r)
            await MainActor.run {
                guard self.job == id else { return }
                self.result = r
                self.heatmap = img
                self.progress = nil
            }
        }
    }

    nonisolated private static func mono(_ buf: AVAudioPCMBuffer) -> [Float] {
        let n = Int(buf.frameLength), ch = Int(buf.format.channelCount)
        guard let d = buf.floatChannelData, ch > 0 else { return [] }
        var out = [Float](repeating: 0, count: n)
        let g = 1 / Float(ch)
        for c in 0..<ch {
            let src = d[c]
            out.withUnsafeMutableBufferPointer { o in for i in 0..<n { o[i] += src[i] * g } }
        }
        return out
    }

    /// Conflict over time as a picture: one column per moment, one row per band (low at the bottom), coral.
    nonisolated private static func heatImage(_ r: GhostResult) -> CGImage? {
        let w = r.frames, h = r.bands
        guard w > 0, h > 0 else { return nil }
        var px = [UInt8](repeating: 0, count: w * h * 4)
        for t in 0..<w {
            for k in 0..<h {
                let v = min(1, Double(r.conflict[t * h + k]) * 1.4)
                let p = ((h - 1 - k) * w + t) * 4
                // premultiplied coral #e0604f
                px[p] = UInt8(224 * v); px[p + 1] = UInt8(96 * v); px[p + 2] = UInt8(79 * v); px[p + 3] = UInt8(255 * v)
            }
        }
        let data = Data(px) as CFData
        guard let provider = CGDataProvider(data: data) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    // MARK: - Listening

    func setSolo(_ s: GhostSolo) {
        solo = s
        applyLevels()
    }

    private func applyLevels() {
        engine.setLevels(a: solo == .b ? 0 : 1, b: solo == .a ? 0 : 1)
    }

    /// "Écouter": isolate a zone (and start playing), or nil to hear everything.
    func listen(_ z: GhostZone?) {
        zone = z
        applyZone()
        if z != nil && !playing { play() }
    }

    private func applyZone() {
        guard let z = zone else { engine.clearBandpass(); return }
        let c = (z.lo * z.hi).squareRoot()
        let q = min(8, max(0.8, c / (z.hi - z.lo)))
        engine.setBandpass(center: c, octaves: SimPreset.Filter(.peak, c, q: q).bandwidthOctaves)
    }

    func togglePlay() { playing ? pause() : play() }

    func play() {
        guard anyLoaded else { return }
        engine.play()
        playing = engine.state.playing
        guard playing else { return }
        timer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func pause() {
        engine.pause()
        stopped()
    }

    private func stopped() {
        playing = false
        position = engine.position
        timer?.invalidate(); timer = nil
    }

    func seek(to t: Double) {
        engine.seek(to: t)
        position = engine.position
    }

    private func tick() {
        if engine.state.ended {
            engine.state.ended = false
            engine.pause(); engine.seek(to: 0)
            position = 0
            stopped()
            return
        }
        position = engine.position
    }
}
