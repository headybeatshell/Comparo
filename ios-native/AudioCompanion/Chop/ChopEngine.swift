import AVFoundation
import os

// MARK: - The plan: which passages of the file, in which order

/// Reads frames of the jam (an AVAudioFile on the device; a fake one in tests).
protocol ChopSource: AnyObject {
    var length: Int64 { get }
    /// Reads up to `count` frames at `from` into two channels (mono is copied to both). Returns the frames read.
    func read(from: Int64, count: Int, l: UnsafeMutablePointer<Float>, r: UnsafeMutablePointer<Float>) -> Int
}

/// Plays a list of passages one after the other, optionally in a loop, reading the file piece by piece:
/// a 20-minute jam never has to fit in memory. A short fade (2 ms) smooths each cut where two passages
/// are not contiguous in the file. Used by the player (on its reader thread) and by the export.
final class ChopProducer {
    struct Segment: Equatable {
        var src: Int64
        var len: Int64
        var end: Int64 { src + len }
    }

    let source: ChopSource
    let segments: [Segment]
    let loop: Bool
    let fade: Int64

    private var idx = 0
    private var pos: Int64 = 0
    private var out: Int64 = 0
    private var wrapped = false
    /// Playback starting mid-passage: a fade-in at that point too
    private var startAt: Int64 = -1

    /// `skip`: frames of the plan to jump over (to start from the playhead).
    init(source: ChopSource, segments: [Segment], loop: Bool, skip: Int64 = 0, fade: Int64 = 96) {
        self.source = source
        let total = source.length
        self.segments = segments.compactMap { s in
            let a = min(max(0, s.src), total), b = min(max(a, s.end), total)
            return b > a ? Segment(src: a, len: b - a) : nil
        }
        self.loop = loop
        self.fade = fade
        var rest = max(0, skip)
        while idx < self.segments.count && rest >= self.segments[idx].len {
            rest -= self.segments[idx].len
            out += self.segments[idx].len
            idx += 1
        }
        if idx < self.segments.count && rest > 0 { pos = rest; out += rest; startAt = rest }
    }

    /// Fills up to `max` frames, never across two passages. `src` is the file frame of the first one,
    /// `out` its place in the plan (back to 0 at each loop). Nil when the plan is over.
    func next(max: Int, l: UnsafeMutablePointer<Float>, r: UnsafeMutablePointer<Float>) -> (src: Int64, out: Int64, frames: Int)? {
        guard !segments.isEmpty else { return nil }
        if idx >= segments.count {
            guard loop else { return nil }
            idx = 0; pos = 0; out = 0; wrapped = true
        }
        let seg = segments[idx]
        let want = Int(min(Int64(max), seg.len - pos))
        let got = want > 0 ? source.read(from: seg.src + pos, count: want, l: l, r: r) : 0
        if got <= 0 {
            // Shorter file than expected: skip to the next passage
            out += seg.len - pos
            idx += 1; pos = 0
            return next(max: max, l: l, r: r)
        }

        // Fades at the cuts
        // (none where the next passage continues exactly where this one ends, nor at the very start or end of the file)
        let prevEnd: Int64? = idx > 0 ? segments[idx - 1].end : (wrapped ? segments[segments.count - 1].end : nil)
        let fadeIn = prevEnd.map { $0 != seg.src } ?? (seg.src > 0)
        let nextSrc: Int64? = idx + 1 < segments.count ? segments[idx + 1].src : (loop ? segments[0].src : nil)
        let fadeOut = nextSrc.map { $0 != seg.end } ?? (seg.end < source.length)
        let f = Float(fade)
        for j in 0..<got {
            let p = pos + Int64(j)
            var g: Float = 1
            if fadeIn && p < fade { g *= Float(p) / f }
            if startAt >= 0 && p >= startAt && p < startAt + fade { g *= Float(p - startAt) / f }
            let left = seg.len - p
            if fadeOut && left <= fade { g *= Float(left - 1) / f }
            if g < 1 { l[j] *= g; r[j] *= g }
        }

        let result = (seg.src + pos, out, got)
        if startAt >= 0 && pos + Int64(got) >= startAt + fade { startAt = -1 }
        pos += Int64(got)
        out += Int64(got)
        if pos >= seg.len { idx += 1; pos = 0 }
        return result
    }
}

/// The jam on disk, read with AVAudioFile (WAV, AIFF, M4A, MP3…).
final class ChopFileSource: ChopSource {
    let file: AVAudioFile
    let length: Int64
    let rate: Double
    private let buf: AVAudioPCMBuffer

    init(url: URL, capacity: Int) throws {
        file = try AVAudioFile(forReading: url)
        length = file.length
        rate = file.processingFormat.sampleRate
        guard length > 0 else { throw AudioLoadError.empty }
        guard let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(capacity)) else {
            throw AudioLoadError.unreadable
        }
        buf = b
    }

    func read(from: Int64, count: Int, l: UnsafeMutablePointer<Float>, r: UnsafeMutablePointer<Float>) -> Int {
        let n = min(count, Int(buf.frameCapacity))
        file.framePosition = from
        do { try file.read(into: buf, frameCount: AVAudioFrameCount(n)) } catch { return 0 }
        let got = Int(buf.frameLength)
        guard got > 0, let data = buf.floatChannelData else { return 0 }
        let ch = Int(buf.format.channelCount)
        l.update(from: data[0], count: got)
        r.update(from: data[ch > 1 ? 1 : 0], count: got)
        return got
    }
}

// MARK: - Player

/// What the render thread and the reader thread share: a ring of chunks, plus the click settings.
/// The "full" flags are switched under a lock; the samples themselves are written before the flag
/// and read after it, so the lock also orders them. Raw memory only (no Swift arrays), so the audio
/// thread never allocates or copies.
final class ChopRing {
    static let slots = 8
    static let capacity = 8192

    let lock: UnsafeMutablePointer<os_unfair_lock>
    private let leftBuf: UnsafeMutablePointer<Float>
    private let rightBuf: UnsafeMutablePointer<Float>
    @inline(__always) func left(_ slot: Int) -> UnsafeMutablePointer<Float> { leftBuf + slot * Self.capacity }
    @inline(__always) func right(_ slot: Int) -> UnsafeMutablePointer<Float> { rightBuf + slot * Self.capacity }
    let frames: UnsafeMutablePointer<Int>
    let src: UnsafeMutablePointer<Int64>
    let out: UnsafeMutablePointer<Int64>
    let full: UnsafeMutablePointer<Bool>
    var readerDone = false

    // Render side
    var readSlot = 0
    var readPos = 0
    var ended = false
    var curSrc: Int64 = 0
    var curOut: Int64 = 0

    // Click: a short decaying sine on each beat of the file's grid, higher on the 1
    var clickOn = false
    var rate: Double = 48_000
    var framesPerBeat: Double = 24_000
    var offsetFrames: Double = 0

    // Reader side
    var cancelled = false

    init() {
        lock = .allocate(capacity: 1)
        lock.initialize(to: os_unfair_lock())
        frames = .allocate(capacity: Self.slots); frames.initialize(repeating: 0, count: Self.slots)
        src = .allocate(capacity: Self.slots); src.initialize(repeating: 0, count: Self.slots)
        out = .allocate(capacity: Self.slots); out.initialize(repeating: 0, count: Self.slots)
        full = .allocate(capacity: Self.slots); full.initialize(repeating: false, count: Self.slots)
        let n = Self.slots * Self.capacity
        leftBuf = .allocate(capacity: n); leftBuf.initialize(repeating: 0, count: n)
        rightBuf = .allocate(capacity: n); rightBuf.initialize(repeating: 0, count: n)
    }

    deinit {
        leftBuf.deallocate(); rightBuf.deallocate()
        frames.deallocate(); src.deallocate(); out.deallocate(); full.deallocate()
        lock.deallocate()
    }

    func withLock<T>(_ body: () -> T) -> T {
        os_unfair_lock_lock(lock); defer { os_unfair_lock_unlock(lock) }
        return body()
    }

    /// Reader thread: fills free slots, in order, until the plan is over or the ring is dropped.
    func fill(from producer: ChopProducer, startingAt first: Int, until stop: () -> Bool) {
        var w = first % Self.slots
        while !stop() {
            let free = withLock { !full[w] }
            guard free else { usleep(4_000); continue }
            guard let r = producer.next(max: Self.capacity, l: left(w), r: right(w)) else {
                withLock { readerDone = true }
                return
            }
            frames[w] = r.frames; src[w] = r.src; out[w] = r.out
            withLock { full[w] = true }
            w = (w + 1) % Self.slots
        }
    }

    /// Fills the first slots before the first render, so playback starts at once. Returns how many.
    func prefill(from producer: ChopProducer, count: Int) -> Int {
        for w in 0..<min(count, Self.slots) {
            guard let r = producer.next(max: Self.capacity, l: left(w), r: right(w)) else { readerDone = true; return w }
            frames[w] = r.frames; src[w] = r.src; out[w] = r.out; full[w] = true
        }
        return min(count, Self.slots)
    }
}

/// Plays the plan through one source node: no gap at the cuts, the click locked to the file's grid.
/// The current position is read back by the model 30 times a second.
final class ChopPlayer {
    private let engine = AVAudioEngine()
    private var node: AVAudioSourceNode?
    private var ring: ChopRing?
    private var reader: Thread?
    private(set) var rate: Double = 48_000

    /// The engine stopped by itself (headphones unplugged, another app took the audio…)
    var onInterrupted: (() -> Void)?
    private var observer: NSObjectProtocol?

    init() {
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            guard let self, self.ring != nil, !self.engine.isRunning else { return }
            self.stop()
            self.onInterrupted?()
        }
    }

    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    var isPlaying: Bool { ring != nil }

    func play(url: URL, segments: [ChopProducer.Segment], loop: Bool, skip: Int64, click: Bool, bpm: Int, offset: Double) throws {
        stop()
        let source = try ChopFileSource(url: url, capacity: ChopRing.capacity)
        let producer = ChopProducer(source: source, segments: segments, loop: loop, skip: skip)
        rate = source.rate

        let ring = ChopRing()
        ring.rate = source.rate
        ring.clickOn = click
        ring.framesPerBeat = 60 / Double(max(bpm, 1)) * source.rate
        ring.offsetFrames = offset * source.rate
        ring.curSrc = segments.first?.src ?? 0
        ring.curOut = skip
        let filled = ring.prefill(from: producer, count: 2)

        guard let format = AVAudioFormat(standardFormatWithSampleRate: source.rate, channels: 2) else {
            throw AudioLoadError.unreadable
        }
        let node = AVAudioSourceNode(format: format, renderBlock: Self.renderBlock(ring))
        if let old = self.node { engine.detach(old) }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        self.node = node
        self.ring = ring

        let thread = Thread {
            if !ring.readerDone { ring.fill(from: producer, startingAt: filled) { ring.withLock { ring.cancelled } } }
        }
        thread.qualityOfService = .userInitiated
        thread.name = "Chop reader"
        thread.start()
        reader = thread

        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
        try? AVAudioSession.sharedInstance().setActive(true)
        engine.prepare()
        do { try engine.start() } catch { stop(); throw error }
    }

    func stop() {
        if let ring { ring.withLock { ring.cancelled = true } }
        engine.stop()
        if let node { engine.detach(node); self.node = nil }
        ring = nil
        reader = nil
    }

    func setClick(_ on: Bool) { ring?.clickOn = on }

    /// Where the sound is now: file frame, place in the plan, and whether the plan is over.
    var state: (src: Int64, out: Int64, ended: Bool)? {
        guard let ring else { return nil }
        return ring.withLock { (src: ring.curSrc, out: ring.curOut, ended: ring.ended) }
    }

    private static func renderBlock(_ ring: ChopRing) -> AVAudioSourceNodeRenderBlock {
        return { _, _, frameCount, abl -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(abl)
            guard buffers.count >= 2,
                  let outL = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let outR = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let n = Int(frameCount)
            let fpb = ring.framesPerBeat, off = ring.offsetFrames, rate = Float(ring.rate)
            let clickLen = ring.rate * 0.05
            var i = 0
            while i < n {
                let s = ring.readSlot
                os_unfair_lock_lock(ring.lock)
                let isFull = ring.full[s], done = ring.readerDone
                os_unfair_lock_unlock(ring.lock)
                guard isFull else {
                    // Nothing ready: the plan is over, or the reader is late (silence rather than a glitch)
                    for j in i..<n { outL[j] = 0; outR[j] = 0 }
                    if done {
                        os_unfair_lock_lock(ring.lock); ring.ended = true; os_unfair_lock_unlock(ring.lock)
                    }
                    break
                }
                let k = min(ring.frames[s] - ring.readPos, n - i)
                let base = ring.readPos
                (outL + i).update(from: ring.left(s) + base, count: k)
                (outR + i).update(from: ring.right(s) + base, count: k)
                if ring.clickOn && fpb > 1 {
                    let src0 = Double(ring.src[s]) + Double(base)
                    for j in 0..<k {
                        let rel = src0 + Double(j) - off
                        let beat = (rel / fpb).rounded(.down)
                        let o = rel - beat * fpb
                        if o >= 0 && o < clickLen {
                            let t = Float(o) / rate
                            let bi = Int(beat) % 4
                            let freq: Float = (bi == 0) ? 1_600 : 1_100
                            let v = 0.35 * sinf(2 * .pi * freq * t) * expf(-t / 0.012)
                            outL[i + j] += v; outR[i + j] += v
                        }
                    }
                }
                ring.readPos += k
                i += k
                let curSrc = ring.src[s] + Int64(ring.readPos), curOut = ring.out[s] + Int64(ring.readPos)
                let finished = ring.readPos >= ring.frames[s]
                os_unfair_lock_lock(ring.lock)
                ring.curSrc = curSrc; ring.curOut = curOut
                if finished { ring.full[s] = false }
                os_unfair_lock_unlock(ring.lock)
                if finished { ring.readSlot = (s + 1) % ChopRing.slots; ring.readPos = 0 }
            }
            return noErr
        }
    }
}

// MARK: - Export

enum ChopExport {
    /// Writes the plan as a 24-bit WAV at the file's rate, reading the jam piece by piece.
    static func render(jam: URL, segments: [ChopProducer.Segment], to dest: URL) throws {
        let source = try ChopFileSource(url: jam, capacity: ChopRing.capacity)
        let producer = ChopProducer(source: source, segments: segments, loop: false)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: source.rate,
            AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 24,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        try? FileManager.default.removeItem(at: dest)
        let out = try AVAudioFile(forWriting: dest, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: source.rate, channels: 2),
              let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(ChopRing.capacity)),
              let data = buf.floatChannelData else { throw AudioLoadError.unreadable }
        while let r = producer.next(max: ChopRing.capacity, l: data[0], r: data[1]) {
            buf.frameLength = AVAudioFrameCount(r.frames)
            try out.write(from: buf)
        }
    }
}
