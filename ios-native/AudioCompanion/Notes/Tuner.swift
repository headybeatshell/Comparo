import Accelerate
import AVFoundation
import SwiftUI

// MARK: - Engine

/// Chromatic tuner: listens to the microphone and finds the pitch (YIN), entirely on the device.
@MainActor
final class TunerEngine: ObservableObject {
    struct Reading: Equatable {
        var frequency: Double
        var midi: Int          // nearest note, 69 = A4
        var cents: Double      // −50…+50 from that note
    }

    @Published private(set) var reading: Reading?
    @Published private(set) var running = false
    @Published private(set) var message = ""
    @Published var reference: Double = 440 {
        didSet { UserDefaults.standard.set(reference, forKey: "tuner.reference") }
    }

    private let engine = AVAudioEngine()
    private let queue = DispatchQueue(label: "tuner.analysis", qos: .userInitiated)
    private var analyzer: PitchAnalyzer?
    private var lastHeard = Date.distantPast
    private var smoothedCents: Double?

    init() {
        let r = UserDefaults.standard.double(forKey: "tuner.reference")
        if (415...466).contains(r) { reference = r }
    }

    func start() {
        guard !running else { return }
        Task {
            guard await micAllowed() else {
                message = L("Studio Buddy n’a pas accès au micro. Autorisez-le dans Réglages › Studio Buddy.")
                return
            }
            let session = AVAudioSession.sharedInstance()
            do {
                try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothA2DP])
                try session.setActive(true)
            } catch {
                message = L("Le micro n’est pas disponible pour l’instant.")
                return
            }
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0 else {
                message = L("Le micro n’est pas disponible pour l’instant.")
                restore()
                return
            }
            let analyzer = PitchAnalyzer(sampleRate: format.sampleRate)
            self.analyzer = analyzer
            let deliver: @Sendable (Double?) -> Void = { [weak self] f in
                Task { @MainActor in self?.update(f) }
            }
            input.installTap(onBus: 0, bufferSize: 2048, format: format,
                             block: PitchAnalyzer.tap(analyzer, queue: queue, deliver: deliver))
            do {
                try engine.start()
                running = true
                message = ""
            } catch {
                input.removeTap(onBus: 0)
                message = L("Le micro n’est pas disponible pour l’instant.")
                restore()
            }
        }
    }

    func stop() {
        guard running else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        running = false
        reading = nil
        smoothedCents = nil
        restore()
    }

    /// nil = silence or no clear pitch: the last note stays on screen for a moment, then fades.
    private func update(_ frequency: Double?) {
        guard running else { return }
        guard let f = frequency, f > 0 else {
            if Date().timeIntervalSince(lastHeard) > 1.2 { reading = nil; smoothedCents = nil }
            return
        }
        lastHeard = Date()
        let exact = 69 + 12 * log2(f / reference)
        let midi = Int(exact.rounded())
        let cents = (exact - Double(midi)) * 100
        // Smooth the needle, but jump straight to a new note
        if let r = reading, r.midi == midi, let s = smoothedCents {
            smoothedCents = s + (cents - s) * 0.35
        } else {
            smoothedCents = cents
        }
        reading = Reading(frequency: f, midi: midi, cents: smoothedCents ?? cents)
    }

    private func micAllowed() async -> Bool {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return true
        case .denied: return false
        default: return await AVAudioApplication.requestRecordPermission()
        }
    }

    private func restore() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
    }
}

/// YIN pitch detection on a sliding window. Runs on the analysis queue only.
final class PitchAnalyzer: @unchecked Sendable {
    private let sampleRate: Double
    private let window: Int
    private let minTau: Int
    private let maxTau: Int
    private var buffer: [Float] = []
    private var fresh = 0
    private var diff: [Float]
    private var scratch: [Float]

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        minTau = max(2, Int(sampleRate / 1500))     // highest note: ~1500 Hz
        maxTau = Int(sampleRate / 27)               // lowest: ~27 Hz (low A of a 5-string bass)
        window = maxTau * 3                         // long enough for steady low notes
        diff = [Float](repeating: 0, count: maxTau + 1)
        scratch = [Float](repeating: 0, count: maxTau * 2)
    }

    /// The microphone tap: runs on the audio thread, so it is built outside the main actor.
    static func tap(_ analyzer: PitchAnalyzer, queue: DispatchQueue,
                    deliver: @escaping @Sendable (Double?) -> Void) -> AVAudioNodeTapBlock {
        return { buffer, _ in
            guard let ch = buffer.floatChannelData?[0] else { return }
            let samples = Array(UnsafeBufferPointer(start: ch, count: Int(buffer.frameLength)))
            queue.async {
                let f = analyzer.push(samples)
                if f != PitchAnalyzer.skip { deliver(f) }
            }
        }
    }

    /// Returned when no analysis ran this time (the screen keeps what it shows).
    static let skip: Double? = -1

    /// Adds samples; returns a frequency when the window holds a clear pitch.
    func push(_ samples: [Float]) -> Double? {
        buffer.append(contentsOf: samples)
        if buffer.count > window { buffer.removeFirst(buffer.count - window) }
        fresh += samples.count
        // About 20 analyses per second is plenty, and spares the battery
        guard buffer.count == window, Double(fresh) >= sampleRate / 20 else { return Self.skip }
        fresh = 0

        // Too quiet: nothing to tune
        var rms: Float = 0
        vDSP_rmsqv(buffer, 1, &rms, vDSP_Length(window))
        // The microphone in measurement mode has no automatic gain: real notes can sit near −50 dBFS
        guard rms > 0.0012 else { return nil }

        let w = window - maxTau
        return buffer.withUnsafeBufferPointer { x -> Double? in
            guard let base = x.baseAddress else { return nil }
            // Difference function d(τ) = Σ (x[j] − x[j+τ])²
            diff[0] = 0
            scratch.withUnsafeMutableBufferPointer { tmp in
                for tau in 1...maxTau {
                    vDSP_vsub(base + tau, 1, base, 1, tmp.baseAddress!, 1, vDSP_Length(w))
                    var s: Float = 0
                    vDSP_svesq(tmp.baseAddress!, 1, &s, vDSP_Length(w))
                    diff[tau] = s
                }
            }
            // Cumulative mean normalised difference
            var running: Float = 0
            var cmnd = [Float](repeating: 1, count: maxTau + 1)
            for tau in 1...maxTau {
                running += diff[tau]
                cmnd[tau] = running > 0 ? diff[tau] * Float(tau) / running : 1
            }
            // First dip under the threshold, then its local minimum
            var tau = minTau
            var found = -1
            while tau < maxTau {
                if cmnd[tau] < 0.12 {
                    while tau + 1 < maxTau && cmnd[tau + 1] < cmnd[tau] { tau += 1 }
                    found = tau
                    break
                }
                tau += 1
            }
            // No dip under the threshold (noisy room, soft note): take the deepest one if it is clear enough
            if found < 0 {
                var best = minTau
                for k in minTau..<maxTau where cmnd[k] < cmnd[best] { best = k }
                if cmnd[best] < 0.35 { found = best }
            }
            guard found > 0 else { return nil }
            // Parabolic interpolation for sub-sample precision
            let t = found
            var better = Double(t)
            if t > 1 && t < maxTau {
                let a = Double(cmnd[t - 1]), b = Double(cmnd[t]), c = Double(cmnd[t + 1])
                let den = a - 2 * b + c
                if abs(den) > 1e-9 { better += 0.5 * (a - c) / den }
            }
            return sampleRate / better
        }
    }
}

// MARK: - View

/// Clean chromatic tuner: the note, a needle from −50 to +50 cents, mint when in tune.
struct TunerPanel: View {
    @StateObject private var tuner = TunerEngine()
    @EnvironmentObject private var recorder: IdeaRecorder
    @Environment(\.scenePhase) private var scenePhase

    private static let letters = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
    private static let solfege = ["Do", "Do♯", "Ré", "Ré♯", "Mi", "Fa", "Fa♯", "Sol", "Sol♯", "La", "La♯", "Si"]

    private var inTune: Bool { (tuner.reading.map { abs($0.cents) < 5 }) ?? false }

    var body: some View {
        VStack(spacing: 34) {
            note
            needle
            reference
            if !tuner.message.isEmpty {
                Text(tuner.message).font(.text(14)).foregroundStyle(Color.acWarn)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.top, 12)
        .frame(maxWidth: .infinity)
        .onAppear { if !recorder.isActive { tuner.start() } }
        .onDisappear { tuner.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { if !recorder.isActive { tuner.start() } } else { tuner.stop() }
        }
        .animation(.easeOut(duration: 0.12), value: tuner.reading)
    }

    private var note: some View {
        let r = tuner.reading
        let i = r.map { (($0.midi % 12) + 12) % 12 }
        let octave = r.map { $0.midi / 12 - 1 }
        return VStack(spacing: 10) {
            Text(i.map { Self.letters[$0] } ?? "–")
                .font(.display(140, .light)).tracking(-4)
                .foregroundStyle(inTune ? Color.acMint : (r == nil ? Color.acMuted : Color.acInk))
                .frame(height: 150)
                .contentTransition(.numericText())
            MonoLabel(text: r.map { reading in
                let name = Locale.current.language.languageCode?.identifier == "fr"
                    ? Self.solfege[i!] : Self.letters[i!]
                return "\(name)\(octave!) · \(reading.frequency.formatted(.number.precision(.fractionLength(1)))) Hz"
            } ?? L("Jouez une note"), size: 12, tracking: 0.16)
                .foregroundStyle(Color.acMuted)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    /// Scale from −50 to +50 cents; the dot moves, the centre line lights up in tune.
    private var needle: some View {
        let cents = tuner.reading?.cents ?? 0
        return VStack(spacing: 10) {
            GeometryReader { g in
                let w = g.size.width
                ZStack {
                    ForEach(-10...10, id: \.self) { k in
                        Rectangle()
                            .fill(k == 0 ? (inTune ? Color.acMint : Color.acInk) : Color.acLine)
                            .frame(width: k == 0 ? 2 : 1, height: k == 0 ? 44 : (k % 5 == 0 ? 26 : 14))
                            .position(x: w / 2 + CGFloat(k) / 10 * (w / 2 - 12), y: 30)
                    }
                    Circle()
                        .fill(inTune ? Color.acMint : Color.acCoral)
                        .frame(width: 18, height: 18)
                        .shadow(color: (inTune ? Color.acMint : Color.acCoral).opacity(0.5), radius: 8)
                        .position(x: w / 2 + CGFloat(max(-50, min(50, cents))) / 50 * (w / 2 - 12), y: 30)
                        .opacity(tuner.reading == nil ? 0 : 1)
                }
            }
            .frame(height: 60)
            HStack {
                MonoLabel(text: "−50", size: 11).foregroundStyle(Color.acMuted)
                Spacer()
                MonoLabel(text: tuner.reading.map { String(format: "%+.0f ct", $0.cents) } ?? " ", size: 12)
                    .foregroundStyle(inTune ? Color.acMint : Color.acInk)
                    .monospacedDigit()
                Spacer()
                MonoLabel(text: "+50", size: 11).foregroundStyle(Color.acMuted)
            }
        }
        .accessibilityHidden(true)
    }

    /// A4 reference, 415 to 466 Hz.
    private var reference: some View {
        HStack(spacing: 14) {
            step("−") { tuner.reference = max(415, tuner.reference - 1) }
            MonoLabel(text: L("La4 = \(Int(tuner.reference)) Hz"), size: 12, tracking: 0.14)
                .foregroundStyle(Color.acMuted)
                .monospacedDigit()
            step("+") { tuner.reference = min(466, tuner.reference + 1) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Diapason : \(Int(tuner.reference)) Hz"))
        .accessibilityAdjustableAction { dir in
            if dir == .increment { tuner.reference = min(466, tuner.reference + 1) }
            else { tuner.reference = max(415, tuner.reference - 1) }
        }
    }

    private func step(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(symbol).font(.system(size: 18, weight: .light)).foregroundStyle(Color.acInk)
                .frame(width: 36, height: 36)
                .overlay(Circle().strokeBorder(Color.acLine, lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(PressScale())
    }
}
