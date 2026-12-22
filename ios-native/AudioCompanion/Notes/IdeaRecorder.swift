import Accelerate
import AVFoundation
import UIKit

/// Records ideas from the microphone, or from a plugged-in audio interface, as a 24-bit WAV at the
/// hardware rate. The session uses the "measurement" mode: iOS applies no voice processing
/// (no automatic gain, no noise reduction, no EQ), which would spoil a guitar or a piano.
/// Optional click in the headphones and a one-bar count-in.
@MainActor
final class IdeaRecorder: ObservableObject {
    enum Phase: Equatable { case idle, countIn(Int), recording }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var elapsed: Double = 0
    /// Input peak, 0…1 on a 60 dB scale
    @Published private(set) var level: Double = 0
    @Published private(set) var clipped = false
    @Published private(set) var inputName = ""
    /// The click goes out of the speaker: it will be heard in the recording
    @Published private(set) var clickBleeds = false
    @Published var message = ""

    @Published var clickOn: Bool {
        didSet { UserDefaults.standard.set(clickOn, forKey: Keys.click); core?.click.audible = clickOn && proUnlocked }
    }
    @Published var countIn: Bool {
        didSet { UserDefaults.standard.set(countIn, forKey: Keys.countIn) }
    }
    /// The "measurement" mode gives a low raw level (no automatic gain): once the take is
    /// finished, its peak is brought up to −1 dBFS with a plain gain (no compression).
    @Published var normalize: Bool {
        didSet { UserDefaults.standard.set(normalize, forKey: Keys.normalize) }
    }
    @Published var bpm: Int {
        didSet {
            // (Setting the value again inside didSet does not call didSet a second time.)
            let v = min(Self.bpmRange.upperBound, max(Self.bpmRange.lowerBound, bpm))
            if v != bpm { bpm = v }
            UserDefaults.standard.set(v, forKey: Keys.bpm)
        }
    }
    static let bpmRange = 40...240

    /// Click and count-in are Pro features: without Pro, the saved settings are ignored.
    var proUnlocked = true {
        didSet { core?.click.audible = clickOn && proUnlocked }
    }

    /// Called with each finished take (set by the root view, which hands it to the notebook).
    var onFinish: ((RecordedTake) -> Void)?

    var isActive: Bool { phase != .idle }
    /// Between the tap on "Enregistrer" and the engine running (permission, session): ignores a second tap.
    private var starting = false

    private enum Keys {
        static let click = "ideas.click", countIn = "ideas.countIn", bpm = "ideas.bpm"
        static let normalize = "ideas.normalize"
    }

    private var core: RecorderCore?
    private var take: (id: String, url: URL, bpm: Int?)?
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var engineObserver: NSObjectProtocol?
    private var taps: [Double] = []

    init() {
        let d = UserDefaults.standard
        clickOn = d.object(forKey: Keys.click) as? Bool ?? false
        countIn = d.object(forKey: Keys.countIn) as? Bool ?? false
        normalize = d.object(forKey: Keys.normalize) as? Bool ?? true
        let saved = d.integer(forKey: Keys.bpm)
        bpm = Self.bpmRange.contains(saved) ? saved : 100
        refreshRoute()

        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            guard let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
            MainActor.assumeIsolated {
                guard let self, self.isActive else { return }
                self.stop(note: L("Enregistrement arrêté par un appel ou une autre app. Ce qui a été joué est gardé."))
            }
        })
        observers.append(nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshRoute() }
        })
    }

    // MARK: - Tempo

    /// Tap tempo: the average of the last taps, reset after a 2-second pause.
    func tap() {
        let now = Date().timeIntervalSince1970
        if let last = taps.last, now - last > 2 { taps.removeAll() }
        taps.append(now)
        if taps.count > 6 { taps.removeFirst() }
        guard taps.count >= 2 else { return }
        let avg = (taps.last! - taps.first!) / Double(taps.count - 1)
        if avg > 0 { bpm = Int((60 / avg).rounded()) }
    }

    // MARK: - Recording

    /// Starts a new idea in the notebook.
    func record(into store: IdeasStore) {
        guard !isActive, !starting else { return }
        let id = NotesClock.uid()
        guard let url = store.newRecordingURL(id) else {
            message = L("Impossible de créer le fichier d’enregistrement.")
            return
        }
        Task { await start(id: id, url: url) }
    }

    private func start(id: String, url: URL) async {
        guard !isActive, !starting else { return }
        starting = true
        defer { starting = false }
        message = ""
        guard await micAllowed() else {
            message = L("Studio Buddy n’a pas accès au micro. Autorisez-le dans Réglages › Studio Buddy.")
            return
        }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothA2DP])
            try? session.setPreferredSampleRate(48_000)
            try? session.setPreferredIOBufferDuration(0.005)
            try session.setActive(true)
        } catch {
            message = L("Le micro n’est pas disponible pour l’instant.")
            restoreSession()
            return
        }
        refreshRoute()

        let clickOn = self.clickOn && proUnlocked, countIn = self.countIn && proUnlocked
        let useClock = clickOn || countIn
        let core = RecorderCore()
        do {
            try core.start(url: url, bpm: bpm, clickAudible: clickOn, countInBeats: countIn ? 4 : 0)
        } catch {
            message = L("L’enregistrement n’a pas pu démarrer.")
            try? FileManager.default.removeItem(at: url)
            restoreSession()
            return
        }
        self.core = core
        take = (id, url, useClock ? bpm : nil)
        clipped = false
        level = 0
        elapsed = 0
        phase = countIn ? .countIn(4) : .recording
        UIApplication.shared.isIdleTimerDisabled = true

        // A headset plugged in or out mid-take stops the engine: keep what was played.
        engineObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange,
                                                                object: core.engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isActive, let engine = self.core?.engine, !engine.isRunning else { return }
                self.stop(note: L("Enregistrement arrêté : l’entrée ou la sortie audio a changé. Ce qui a été joué est gardé."))
            }
        }

        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Stops and keeps the take (a stop during the count-in keeps nothing).
    func stop(note: String = "") {
        guard let core, let take else { return }
        let (frames, failed) = core.stop()
        let rate = core.fileRate
        self.core = nil
        self.take = nil
        timer?.invalidate(); timer = nil
        if let o = engineObserver { NotificationCenter.default.removeObserver(o); engineObserver = nil }
        UIApplication.shared.isIdleTimerDisabled = false
        restoreSession()
        phase = .idle
        level = 0

        let duration = rate > 0 ? Double(frames) / rate : 0
        if failed {
            message = L("L’enregistrement a été interrompu (espace de stockage plein ?).")
        } else if !note.isEmpty {
            message = note
        }
        guard duration >= 0.3 else {
            try? FileManager.default.removeItem(at: take.url)
            return
        }
        onFinish?(RecordedTake(id: take.id, url: take.url, duration: duration, bpm: take.bpm, normalize: normalize))
    }

    private func tick() {
        guard let core else { return }
        let peak = Double(core.sink.takePeak())
        let db = peak > 0 ? 20 * log10(peak) : -120
        level = max(max(0, min(1, (db + 60) / 60)), level - 0.03)   // rises at once, falls slowly
        if peak >= 0.999 { clipped = true }
        if core.sink.armed {
            phase = .recording
            elapsed = Double(core.sink.frameCount) / max(core.fileRate, 1)
        } else {
            let beat = core.click.frame / max(core.click.samplesPerBeat, 1)
            phase = .countIn(max(1, 4 - beat))
        }
    }

    // MARK: - Session

    private func micAllowed() async -> Bool {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return true
        case .denied: return false
        default: return await AVAudioApplication.requestRecordPermission()
        }
    }

    /// Back to plain playback for the rest of the app.
    private func restoreSession() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
        refreshRoute()
    }

    func refreshRoute() {
        let route = AVAudioSession.sharedInstance().currentRoute
        clickBleeds = route.outputs.contains { $0.portType == .builtInSpeaker || $0.portType == .builtInReceiver }
        if let input = route.inputs.first { inputName = input.portName }
    }
}

// MARK: - Audio side (not tied to the main thread)

/// Writes the input to the file, from the tap's thread. Also keeps the input peak for the meter.
final class RecordSink {
    private let lock = NSLock()
    private var file: AVAudioFile?
    private var frames: Int64 = 0
    private var peak: Float = 0
    private var failed = false
    /// Set by the click's render thread when the count-in is over (a plain word-sized flag, like PlaybackEngine's state).
    var armed = false

    var frameCount: Int64 { lock.lock(); defer { lock.unlock() }; return frames }

    func open(_ f: AVAudioFile, armed: Bool) {
        lock.lock(); file = f; frames = 0; peak = 0; failed = false; self.armed = armed; lock.unlock()
    }

    func receive(_ buf: AVAudioPCMBuffer) {
        let n = vDSP_Length(buf.frameLength)
        var m: Float = 0
        if let data = buf.floatChannelData, n > 0 {
            for c in 0..<Int(buf.format.channelCount) {
                var x: Float = 0
                vDSP_maxmgv(data[c], 1, &x, n)
                m = max(m, x)
            }
        }
        lock.lock(); defer { lock.unlock() }
        peak = max(peak, m)
        guard armed, let file else { return }
        do {
            try file.write(from: buf)
            frames += Int64(buf.frameLength)
        } catch {
            failed = true
            self.file = nil
        }
    }

    func takePeak() -> Float { lock.lock(); defer { lock.unlock() }; let p = peak; peak = 0; return p }

    /// Closes the file (it is finalized when released) and returns what was written.
    func close() -> (Int64, Bool) {
        lock.lock(); defer { lock.unlock() }
        file = nil
        armed = false
        return (frames, failed)
    }
}

/// The click, rendered sample by sample: a short decaying sine, higher on the first beat of each bar.
/// The count-in bar is always heard, even with the click off. Also arms the recording when it is over.
final class ClickState {
    var rate: Float = 48_000
    var samplesPerBeat = 24_000
    var clickLength = 2_400
    var frame = 0
    var countInFrames = 0
    var audible = false
    var armedSent = false
    let sink: RecordSink
    init(sink: RecordSink) { self.sink = sink }
}

final class RecorderCore {
    let engine = AVAudioEngine()
    let sink: RecordSink
    let click: ClickState
    private(set) var fileRate: Double = 0

    init() {
        let s = RecordSink()
        sink = s
        click = ClickState(sink: s)
    }

    func start(url: URL, bpm: Int, clickAudible: Bool, countInBeats: Int) throws {
        let input = engine.inputNode
        let inFormat = input.outputFormat(forBus: 0)
        guard inFormat.sampleRate > 0, inFormat.channelCount > 0 else { throw AudioLoadError.unreadable }
        fileRate = inFormat.sampleRate

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: inFormat.sampleRate,
            AVNumberOfChannelsKey: inFormat.channelCount,
            AVLinearPCMBitDepthKey: 24,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)

        // Click source, at the output's rate
        let outRate = engine.outputNode.inputFormat(forBus: 0).sampleRate
        let rate = outRate > 0 ? outRate : inFormat.sampleRate
        guard let clickFormat = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else {
            throw AudioLoadError.unreadable
        }
        click.rate = Float(rate)
        click.samplesPerBeat = max(1, Int((60.0 / Double(bpm) * rate).rounded()))
        click.clickLength = Int(rate * 0.05)
        click.frame = 0
        click.countInFrames = click.samplesPerBeat * countInBeats
        click.audible = clickAudible
        click.armedSent = countInBeats == 0

        sink.open(file, armed: countInBeats == 0)
        let source = AVAudioSourceNode(format: clickFormat, renderBlock: Self.clickBlock(click))
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: clickFormat)

        input.installTap(onBus: 0, bufferSize: 4096, format: inFormat, block: Self.tapBlock(sink))
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            _ = sink.close()
            throw error
        }
    }

    func stop() -> (Int64, Bool) {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        return sink.close()
    }

    // The blocks are built here, outside the main actor, because they run on audio threads.

    private static func tapBlock(_ sink: RecordSink) -> AVAudioNodeTapBlock {
        return { buffer, _ in sink.receive(buffer) }
    }

    private static func clickBlock(_ c: ClickState) -> AVAudioSourceNodeRenderBlock {
        return { _, _, frameCount, abl -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(abl)
            let n = Int(frameCount)
            let spb = c.samplesPerBeat
            let amp: Float = 0.5
            let countIn = c.countInFrames
            var f = c.frame
            for b in buffers {
                guard let out = b.mData?.assumingMemoryBound(to: Float.self) else { continue }
                f = c.frame
                for i in 0..<n {
                    var s: Float = 0
                    // The count-in is always heard; after it, the click only when it is on
                    if c.audible || f < countIn {
                        let beat = f / spb
                        let o = f - beat * spb
                        if o < c.clickLength {
                            let t = Float(o) / c.rate
                            let freq: Float = beat % 4 == 0 ? 1_600 : 1_100
                            s = amp * sinf(2 * .pi * freq * t) * expf(-t / 0.012)
                        }
                    }
                    out[i] = s
                    f += 1
                }
            }
            c.frame = f
            if !c.armedSent && f >= c.countInFrames {
                c.armedSent = true
                c.sink.armed = true
            }
            return noErr
        }
    }
}
