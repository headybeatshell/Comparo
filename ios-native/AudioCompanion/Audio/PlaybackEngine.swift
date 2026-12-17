import AVFoundation
import AudioToolbox

/// Everything the real-time render callback reads. Written from the main thread, read on the audio thread.
/// Plain stored values only (word-sized writes), and track pointers are swapped only while the engine is paused.
final class RenderState {
    var aL: UnsafePointer<Float>?, aR: UnsafePointer<Float>?, aFrames = 0
    var bL: UnsafePointer<Float>?, bR: UnsafePointer<Float>?, bFrames = 0
    var length = 0

    var position = 0
    var playing = false
    var loop = false
    var ended = false

    // A/B switch: ~5 ms linear crossfade, then exactly 1 and 0
    var swA: Float = 1, swB: Float = 0
    var swTargetA: Float = 1, swTargetB: Float = 0
    var swStep: Float = 1

    // Streaming normalization gains (linear), 30 ms ramps
    var nA: Float = 1, nB: Float = 1
    var nTargetA: Float = 1, nTargetB: Float = 1
    var nStep: Float = 1

    // Short fade used while the simulator is rewired
    var master: Float = 1, masterTarget: Float = 1, masterStep: Float = 1

    var mono = false
}

@inline(__always) private func approach(_ v: inout Float, _ target: Float, _ step: Float) {
    if v == target { return }
    if v < target { v = min(target, v + step) } else { v = max(target, v - step) }
}

/// Two tracks played by one source node, sample by sample, so A and B can never drift apart.
/// source → trim → EQ → dynamics → room → main mixer → output.
/// With "Studio (original)" every effect is bypassed and every gain on the audible path is exactly 1.
final class PlaybackEngine {
    let state = RenderState()
    private(set) var engine = AVAudioEngine()
    private(set) var rate: Double = 0
    private var source: AVAudioSourceNode?
    private let trim = AVAudioMixerNode()
    private let eq = AVAudioUnitEQ(numberOfBands: 5)
    private let dynamics = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
        componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_DynamicsProcessor,
        componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
    private let room = AVAudioUnitReverb()

    /// Buffers kept alive while the render callback may read them.
    private var heldA: AVAudioPCMBuffer?, heldB: AVAudioPCMBuffer?
    private var stopWork: DispatchWorkItem?
    private var configObserver: NSObjectProtocol?

    /// Called on the main thread when an interruption, a route change or a configuration change stops playback.
    var onStop: (() -> Void)?

    init() {
        applySimulator(.off)
        let nc = NotificationCenter.default
        nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            guard let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
            self?.pause(); self?.onStop?()
        }
        nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] n in
            // Headphones unplugged: stop rather than blast the speaker
            guard let raw = n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
            self?.pause(); self?.onStop?()
        }
    }

    // MARK: - Session and graph

    /// The output really used by iOS (it may differ from the files' rate).
    var outputRate: Double { AVAudioSession.sharedInstance().sampleRate }

    /// Builds the graph at the files' own sample rate (no conversion inside the app).
    func configure(rate newRate: Double) {
        guard newRate > 0, newRate != rate else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setPreferredSampleRate(newRate)
        try? session.setActive(true)

        engine.stop()
        if let old = source { engine.detach(old) }
        for node in [trim, eq, dynamics, room] as [AVAudioNode] where node.engine != nil { engine.detach(node) }
        if let o = configObserver { NotificationCenter.default.removeObserver(o) }
        engine = AVAudioEngine()

        rate = newRate
        state.swStep = Float(1 / (0.005 * newRate))
        state.nStep = Float(1 / (0.03 * newRate))
        state.masterStep = Float(1 / (0.015 * newRate))

        let format = AVAudioFormat(standardFormatWithSampleRate: newRate, channels: 2)!
        let src = AVAudioSourceNode(format: format, renderBlock: makeRenderBlock())
        source = src
        for node in [src, trim, eq, dynamics, room] as [AVAudioNode] { engine.attach(node) }
        engine.connect(src, to: trim, format: format)
        engine.connect(trim, to: eq, format: format)
        engine.connect(eq, to: dynamics, format: format)
        engine.connect(dynamics, to: room, format: format)
        engine.connect(room, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 1
        engine.prepare()

        // Output changed (AirPods, CarPlay…): the engine stops by itself, restart it if we were playing
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            guard let self, self.state.playing else { return }
            do { try self.engine.start() } catch { self.pause(); self.onStop?() }
        }
    }

    // MARK: - Tracks

    /// Swaps the buffers while the engine is paused, so the render thread never reads a freed buffer.
    func setTracks(a: AVAudioPCMBuffer?, b: AVAudioPCMBuffer?) {
        let wasRunning = engine.isRunning
        if wasRunning { engine.pause() }
        func ptrs(_ buf: AVAudioPCMBuffer?) -> (UnsafePointer<Float>?, UnsafePointer<Float>?, Int) {
            guard let buf, let d = buf.floatChannelData else { return (nil, nil, 0) }
            let l = UnsafePointer(d[0])
            let r = buf.format.channelCount > 1 ? UnsafePointer(d[1]) : l
            return (l, r, Int(buf.frameLength))
        }
        (state.aL, state.aR, state.aFrames) = ptrs(a)
        (state.bL, state.bR, state.bFrames) = ptrs(b)
        heldA = a; heldB = b
        state.length = max(state.aFrames, state.bFrames)
        if state.position > state.length { state.position = 0 }
        if wasRunning { try? engine.start() }
    }

    // MARK: - Transport

    var duration: Double { rate > 0 ? Double(state.length) / rate : 0 }
    var position: Double { rate > 0 ? Double(min(state.position, state.length)) / rate : 0 }

    func play() {
        guard state.length > 0 else { return }
        stopWork?.cancel()
        if state.position >= state.length { state.position = 0 }
        state.ended = false
        try? AVAudioSession.sharedInstance().setActive(true)
        if !engine.isRunning {
            do { try engine.start() } catch { return }
        }
        state.playing = true
    }

    func pause() {
        state.playing = false
        // Let the last buffer drain, then stop the hardware to save battery
        stopWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.state.playing else { return }
            self.engine.pause()
        }
        stopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    func seek(to seconds: Double) {
        state.position = max(0, min(Int(seconds * rate), state.length))
        state.ended = false
    }

    func setActive(b: Bool) {
        state.swTargetA = b ? 0 : 1
        state.swTargetB = b ? 1 : 0
    }

    func setNormalization(dbA: Double, dbB: Double) {
        state.nTargetA = Float(pow(10, dbA / 20))
        state.nTargetB = Float(pow(10, dbB / 20))
    }

    var loop: Bool {
        get { state.loop }
        set { state.loop = newValue }
    }

    /// Ghost: play A and B together (or one alone).
    func setLevels(a: Float, b: Float) {
        state.swTargetA = a
        state.swTargetB = b
    }

    /// Ghost: isolate one frequency zone with a band-pass filter, or nil for the full signal.
    func setBandpass(center: Double, octaves: Double) {
        applySimulator(.off)
        eq.bypass = false
        let band = eq.bands[0]
        band.filterType = .bandPass
        band.frequency = Float(min(center, rate * 0.45))
        band.bandwidth = Float(min(5, max(0.1, octaves)))
        band.gain = 0
        band.bypass = false
    }

    func clearBandpass() { applySimulator(.off) }

    // MARK: - Translation simulator

    func setSimulator(_ mode: SimMode, animated: Bool) {
        guard animated, state.playing else { applySimulator(mode); return }
        state.masterTarget = 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) { [weak self] in
            self?.applySimulator(mode)
            self?.state.masterTarget = 1
        }
    }

    private func applySimulator(_ mode: SimMode) {
        guard let p = mode.preset else {
            state.mono = false
            trim.outputVolume = 1
            eq.bypass = true
            eq.globalGain = 0
            for band in eq.bands { band.bypass = true }
            dynamics.bypass = true
            room.bypass = true
            return
        }
        state.mono = p.mono
        trim.outputVolume = Float(pow(10, p.trimDb / 20))
        eq.bypass = false
        for (i, band) in eq.bands.enumerated() {
            guard i < p.filters.count else { band.bypass = true; continue }
            let f = p.filters[i]
            switch f.kind {
            case .highPass: band.filterType = .highPass
            case .lowPass: band.filterType = .lowPass
            case .peak: band.filterType = .parametric; band.bandwidth = Float(f.bandwidthOctaves)
            case .lowShelf: band.filterType = .lowShelf
            }
            band.frequency = Float(min(f.frequency, rate * 0.45))
            band.gain = Float(f.gain)
            band.bypass = false
        }
        dynamics.bypass = !p.compressor
        if p.compressor {
            let au = dynamics.audioUnit
            let g = kAudioUnitScope_Global
            AudioUnitSetParameter(au, AudioUnitParameterID(kDynamicsProcessorParam_Threshold), g, 0, -20, 0)
            AudioUnitSetParameter(au, AudioUnitParameterID(kDynamicsProcessorParam_HeadRoom), g, 0, 5, 0)
            AudioUnitSetParameter(au, AudioUnitParameterID(kDynamicsProcessorParam_AttackTime), g, 0, 0.005, 0)
            AudioUnitSetParameter(au, AudioUnitParameterID(kDynamicsProcessorParam_ReleaseTime), g, 0, 0.15, 0)
        }
        if let r = p.room {
            room.loadFactoryPreset(r.size == .small ? .smallRoom : .mediumRoom)
            room.wetDryMix = Float(r.wet)
            room.bypass = false
        } else {
            room.bypass = true
        }
    }

    // MARK: - Render

    private func makeRenderBlock() -> AVAudioSourceNodeRenderBlock {
        let s = state
        return { isSilence, _, frameCount, ablPointer in
            let abl = UnsafeMutableAudioBufferListPointer(ablPointer)
            guard abl.count >= 2,
                  let outL = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let outR = abl[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let n = Int(frameCount)
            if !s.playing || s.length == 0 {
                for i in 0..<n { outL[i] = 0; outR[i] = 0 }
                isSilence.pointee = true
                return noErr
            }
            var pos = s.position
            for i in 0..<n {
                if pos >= s.length {
                    if s.loop { pos = 0 } else {
                        for j in i..<n { outL[j] = 0; outR[j] = 0 }
                        s.playing = false; s.ended = true
                        break
                    }
                }
                approach(&s.swA, s.swTargetA, s.swStep)
                approach(&s.swB, s.swTargetB, s.swStep)
                approach(&s.nA, s.nTargetA, s.nStep)
                approach(&s.nB, s.nTargetB, s.nStep)
                approach(&s.master, s.masterTarget, s.masterStep)
                var l: Float = 0, r: Float = 0
                if s.swA != 0, pos < s.aFrames, let al = s.aL, let ar = s.aR {
                    let g = s.swA * s.nA
                    l += al[pos] * g; r += ar[pos] * g
                }
                if s.swB != 0, pos < s.bFrames, let bl = s.bL, let br = s.bR {
                    let g = s.swB * s.nB
                    l += bl[pos] * g; r += br[pos] * g
                }
                if s.mono { let m = 0.5 * (l + r); l = m; r = m }
                if s.master != 1 { l *= s.master; r *= s.master }
                outL[i] = l; outR[i] = r
                pos += 1
            }
            s.position = pos
            return noErr
        }
    }
}
