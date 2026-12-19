import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit

enum Side: String, CaseIterable, Identifiable {
    case A, B
    var id: String { rawValue }
    var other: Side { self == .A ? .B : .A }
}

struct TrackSlot {
    var name: String?
    var audio: LoadedAudio?
    var meter: LoudnessResult?
    var loading = false
    var measuring = false
    var error: String?
    var loaded: Bool { audio != nil }
}

@MainActor
final class ComparoModel: ObservableObject {
    @Published private(set) var slots: [Side: TrackSlot] = [.A: TrackSlot(), .B: TrackSlot()]
    @Published private(set) var active: Side = .A
    @Published private(set) var playing = false
    @Published private(set) var position: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var sim: SimMode = .off
    @Published private(set) var norm: NormMode = .off
    @Published private(set) var warning = ""
    @Published var loop = false { didSet { engine.loop = loop } }
    @Published var scrubbing = false

    private let engine = PlaybackEngine()
    private var timer: Timer?
    private var loadToken: [Side: UUID] = [:]
    private let haptic = UIImpactFeedbackGenerator(style: .light)

    init() {
        engine.onStop = { [weak self] in MainActor.assumeIsolated { self?.stoppedFromOutside() } }
        setupRemoteCommands()
    }

    func slot(_ s: Side) -> TrackSlot { slots[s] ?? TrackSlot() }
    var anyLoaded: Bool { slot(.A).loaded || slot(.B).loaded }

    // MARK: - Loading

    /// "Ouvrir dans…" or several files picked at once: fill A, then B, then the track you are not hearing.
    func loadNext(_ url: URL) {
        let side: Side = !slot(.A).loaded && !slot(.A).loading ? .A : !slot(.B).loaded && !slot(.B).loading ? .B : active.other
        load(side, url)
    }

    func load(_ side: Side, _ url: URL) {
        let wasPlaying = playing
        if playing { pause() }
        let token = UUID()
        loadToken[side] = token
        update(side) { $0.name = url.lastPathComponent; $0.loading = true; $0.error = nil }
        Task.detached(priority: .userInitiated) {
            let result = Result { try AudioFileLoader.load(url) }
            await MainActor.run {
                guard self.loadToken[side] == token else { return }
                switch result {
                case .success(let audio):
                    self.update(side) { $0.audio = audio; $0.meter = nil; $0.loading = false; $0.measuring = true }
                    self.rebuildPlayback(thenPlay: wasPlaying)
                    self.measure(side, audio, token)
                case .failure(let e):
                    self.update(side) {
                        $0.audio = nil; $0.meter = nil; $0.loading = false
                        $0.error = (e as? LocalizedError)?.errorDescription ?? L("Fichier illisible")
                    }
                    self.rebuildPlayback(thenPlay: wasPlaying)
                }
            }
        }
    }

    private func measure(_ side: Side, _ audio: LoadedAudio, _ token: UUID) {
        Task.detached(priority: .utility) {
            let m = Loudness.measure(channels: audio.channelPointers, frames: audio.frames, sampleRate: audio.sampleRate)
            await MainActor.run {
                guard self.loadToken[side] == token else { return }
                self.update(side) { $0.meter = m; $0.measuring = false }
                self.applyNormalization()
            }
        }
    }

    private func update(_ side: Side, _ change: (inout TrackSlot) -> Void) {
        var s = slot(side); change(&s); slots[side] = s
    }

    /// The engine runs at A's sample rate (or B's when there is no A). B is converted only if it differs.
    private func rebuildPlayback(thenPlay: Bool) {
        let a = slot(.A).audio, b = slot(.B).audio
        guard let rate = a?.sampleRate ?? b?.sampleRate else {
            engine.setTracks(a: nil, b: nil)
            duration = 0; position = 0
            updateWarning()
            return
        }
        engine.configure(rate: rate)
        engine.setSimulator(sim, animated: false)
        engine.setActive(b: active == .B)
        engine.loop = loop
        applyNormalization()

        let needsConversion = b.map { $0.sampleRate != rate } ?? false
        if needsConversion, let b {
            engine.setTracks(a: a?.buffer, b: nil)
            Task.detached(priority: .userInitiated) {
                let converted = AudioFileLoader.resample(b.buffer, to: rate)
                await MainActor.run {
                    guard self.slot(.B).audio === b, self.engine.rate == rate else { return }
                    self.engine.setTracks(a: a?.buffer, b: converted)
                    self.finishRebuild(thenPlay: thenPlay)
                }
            }
        } else {
            engine.setTracks(a: a?.buffer, b: b?.buffer)
            finishRebuild(thenPlay: thenPlay)
        }
    }

    private func finishRebuild(thenPlay: Bool) {
        duration = engine.duration
        position = engine.position
        if !slot(active).loaded, slot(active.other).loaded { setActive(active.other, feedback: false) }
        updateWarning()
        if thenPlay { play() }
    }

    // MARK: - Transport

    func togglePlay() { playing ? pause() : play() }

    func play() {
        guard anyLoaded else { return }
        engine.play()
        playing = engine.state.playing
        guard playing else { return }
        updateWarning()
        startTimer()
        updateNowPlaying()
    }

    func pause() {
        engine.pause()
        playing = false
        position = engine.position
        timer?.invalidate(); timer = nil
        updateNowPlaying()
    }

    private func stoppedFromOutside() {
        playing = false
        position = engine.position
        timer?.invalidate(); timer = nil
        updateNowPlaying()
    }

    func seek(to seconds: Double) {
        engine.seek(to: seconds)
        position = engine.position
        updateNowPlaying()
    }

    func setActive(_ side: Side, feedback: Bool = true) {
        guard slot(side).loaded, side != active || feedback == false else { return }
        active = side
        engine.setActive(b: side == .B)
        if feedback { haptic.impactOccurred() }
        updateNowPlaying()
    }

    func toggleActive() { setActive(active.other) }

    private func startTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        if engine.state.ended {
            // Reached the end without loop: back to the start, like the web version
            engine.state.ended = false
            engine.pause()
            engine.seek(to: 0)
            playing = false
            position = 0
            timer?.invalidate(); timer = nil
            updateNowPlaying()
            return
        }
        if !scrubbing { position = engine.position }
    }

    // MARK: - Options

    func setSim(_ mode: SimMode) {
        sim = mode
        engine.setSimulator(mode, animated: true)
    }

    func setNorm(_ mode: NormMode) {
        norm = mode
        applyNormalization()
    }

    func normGain(_ side: Side) -> Double { norm.gainDb(for: slot(side).meter) }

    private func applyNormalization() {
        engine.setNormalization(dbA: normGain(.A), dbB: normGain(.B))
    }

    // MARK: - Texts

    var bannerText: String {
        let n = Side.allCases.filter { slot($0).loaded }.count
        switch n {
        case 0: return L("Choisissez deux fichiers · A et B")
        case 1: return L("Ajoutez la piste \(slot(.A).loaded ? "B" : "A") pour comparer")
        default: return playing ? L("Lecture · vous écoutez \(active.rawValue)") : L("Prêt · appuyez sur Lecture")
        }
    }

    /// "Après normalisation : A −14,0 LUFS, B −14,0 LUFS. **A** est 1,2 dB plus fort." (Markdown)
    var comparisonText: String {
        var parts: [String] = []
        if !norm.note.isEmpty { parts.append(norm.note) }
        if let ma = slot(.A).meter, let mb = slot(.B).meter, ma.lufs.isFinite, mb.lufs.isFinite {
            let la = ma.lufs + normGain(.A), lb = mb.lufs + normGain(.B)
            let d = la - lb
            let who = abs(d) < 0.05 ? L("A et B sont au même niveau")
                : L("**\(d > 0 ? "A" : "B")** est \(Format.db(abs(d))) dB plus fort")
            parts.append(norm == .off ? L("Sans normalisation : \(who).")
                         : L("Après normalisation : A \(Format.db(la)) LUFS, B \(Format.db(lb)) LUFS. \(who)."))
        }
        return parts.joined(separator: "\n")
    }

    private func updateWarning() {
        var msgs: [String] = []
        let a = slot(.A).audio, b = slot(.B).audio
        if let a, let b, a.sampleRate != b.sampleRate {
            msgs.append(L("Fréquences différentes (\(Int(a.sampleRate)) / \(Int(b.sampleRate)) Hz) : B est rééchantillonné."))
        }
        let out = engine.outputRate
        if engine.rate > 0, out > 0, abs(out - engine.rate) > 1 {
            msgs.append(L("La sortie audio tourne à \(Format.khz(out)) : iOS convertit le son des fichiers en \(Format.khz(engine.rate))."))
        }
        warning = msgs.joined(separator: " ")
    }

    // MARK: - Lock screen and Control Center

    private func setupRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        // Remote commands are delivered on the main thread
        c.playCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.play() }; return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.pause() }; return .success
        }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.togglePlay() }; return .success
        }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            guard let e = e as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let t = e.positionTime
            MainActor.assumeIsolated { self?.seek(to: t) }; return .success
        }
    }

    private func updateNowPlaying() {
        guard anyLoaded else { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil; return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: "Comparo · \(active.rawValue)",
            MPMediaItemPropertyArtist: slot(active).name ?? "",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
        ]
    }
}
